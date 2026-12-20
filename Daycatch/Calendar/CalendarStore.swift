import EventKit

enum CalendarError: NoticeError, Equatable {
    case denied(ItemKind), noList(ItemKind), saveFailed(String)
    /// 预览里的提醒已经来不及了，还没有写入
    case alertsChanged

    var notice: Notice {
        switch self {
        case .denied(.event): Notice(
            title: L("没有「日历」的访问权限", "No access to Calendar"),
            message: L("在系统设置的「隐私与安全性 → 日历」中允许 Daycatch 完全访问后再试一次。", "Allow Daycatch full access in System Settings → Privacy & Security → Calendars, then try again."),
            action: .calendarPrivacy)
        case .denied(.todo): Notice(
            title: L("没有「提醒事项」的访问权限", "No access to Reminders"),
            message: L("在系统设置的「隐私与安全性 → 提醒事项」中允许 Daycatch 完全访问后再试一次。", "Allow Daycatch full access in System Settings → Privacy & Security → Reminders, then try again."),
            action: .remindersPrivacy)
        case .noList(let kind): Notice(
            title: kind == .event ? L("找不到可写入的日历", "No writable calendar found") : L("找不到可写入的提醒事项列表", "No writable reminders list found"),
            message: L("在设置的「默认写入」中选择一个可写入的列表。", "Pick a writable list in Settings → Default destinations."), action: .openSettings)
        case .saveFailed(let reason): Notice(title: L("写入失败：\(reason)", "Couldn’t save: \(reason)"), message: L("请稍后重试。", "Please try again in a moment."))
        case .alertsChanged: Notice(title: L("提醒时间变了，还没有添加", "Alerts changed, nothing added yet"), message: L(
            "原定的提醒已经来不及了。列表里换成了现在来得及的时间，没写提醒的不会响。看一眼再点「添加」。",
            "It’s too late for the alerts shown before. The list now shows the ones that still work; items without an alert won’t alert you. Check it, then click Add again."))
        }
    }
}

struct WriteOptions {
    var eventCalendarID: String?
    var reminderListID: String?
    var alarmDefaults: AlarmDefaults
    /// 附在备注末尾的原文，nil = 不附
    var sourceText: String?
    /// 列表里显示的提醒是按哪一刻算的；照它写，写进去的才和看到的一样
    var previewedAt: Date
}

/// 一次写入的回执，撤销用
struct WriteReceipt {
    /// 写进去的每一条，包括替待办提前提醒的日程
    var ids: [String] = []
    /// 用户添加了几项
    var count: Int
    /// 「日历「工作」1 项 · 提醒事项「提醒」1 项」
    var summary: String
}

/// 读写「日历」和「提醒事项」
@MainActor
final class CalendarStore {
    let store = EKEventStore()
    /// 专门读日程，每次读都换新的：用久了的会留着读过的提醒，只靠系统通知「日历变了」来更新，漏掉一次，再读多少遍都是旧的
    private var reader: EKEventStore?
    var onChange: () -> Void = {}

    init() {
        NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.onChange() }
        }
    }

    // MARK: - 权限

    static func hasAccess(_ kind: ItemKind) -> Bool { status(kind) == .fullAccess }
    private static func status(_ kind: ItemKind) -> EKAuthorizationStatus { EKEventStore.authorizationStatus(for: kind == .event ? .event : .reminder) }

    /// 没决定过时由系统弹一次授权；明确拒绝过之后系统不会再弹
    func requestAccess(_ kind: ItemKind) async -> Bool {
        switch Self.status(kind) {
        case .fullAccess: return true
        case .denied, .restricted: return false
        default: break
        }
        return await withCheckedContinuation { continuation in
            // 系统在后台队列回调；显式声明成 @Sendable，不然闭包带着主线程隔离，在后台一运行就崩溃
            let done: @Sendable (Bool, (any Error)?) -> Void = { granted, _ in continuation.resume(returning: granted) }
            kind == .event ? store.requestFullAccessToEvents(completion: done) : store.requestFullAccessToReminders(completion: done)
        }
    }

    // MARK: - 列表

    /// 能写入的日历 / 提醒事项列表
    func lists(_ kind: ItemKind) -> [EKCalendar] {
        Self.hasAccess(kind) ? store.calendars(for: kind == .event ? .event : .reminder).filter(\.allowsContentModifications) : []
    }

    /// 写到哪里：选好的 → 名叫「工作」的 → 系统默认的
    func target(_ kind: ItemKind, id: String?) -> EKCalendar? {
        guard Self.hasAccess(kind) else { return nil }
        let lists = lists(kind)
        return lists.first { $0.calendarIdentifier == id } ?? lists.first { ["工作", "work"].contains($0.title.lowercased()) }
            ?? (kind == .event ? store.defaultCalendarForNewEvents : store.defaultCalendarForNewReminders()) ?? lists.first
    }

    private func requireTarget(_ kind: ItemKind, id: String?) throws -> EKCalendar {
        guard let list = target(kind, id: id) else { throw CalendarError.noList(kind) }
        return list
    }

    // MARK: - 写入

    func write(_ items: [ExtractedItem], options: WriteOptions) async throws -> WriteReceipt {
        func alerts(now: Date) -> [[Date]] { items.map { $0.alertPlan(defaults: options.alarmDefaults, now: now, calendar: .current)?.dates ?? [] } }
        let previewed = alerts(now: options.previewedAt), todoCount = items.count { $0.kind == .todo }
        // 待办提前的那次提醒也写在日历里
        let needsCalendar = zip(items, previewed).contains { $0.kind == .event || $1.count > 1 }
        if needsCalendar, await !requestAccess(.event) { throw CalendarError.denied(.event) }
        if todoCount > 0, await !requestAccess(.todo) { throw CalendarError.denied(.todo) }

        // 列表放久了，或者授权弹窗开了很久，原定的提醒可能已经来不及。
        // 悄悄改掉或丢掉都不行，让用户看过新的时间再写。从这里到写完不再等待
        guard alerts(now: Date()) == previewed else { throw CalendarError.alertsChanged }
        let calendar = needsCalendar ? try requireTarget(.event, id: options.eventCalendarID) : nil
        let list = todoCount > 0 ? try requireTarget(.todo, id: options.reminderListID) : nil

        let eventCount = items.count - todoCount, calendarName = calendar?.title ?? "", listName = list?.title ?? ""
        var receipt = WriteReceipt(count: items.count, summary: [
            eventCount > 0 ? L("日历「\(calendarName)」\(eventCount) 项", "Calendar “\(calendarName)”: \(eventCount)") : nil,
            todoCount > 0 ? L("提醒事项「\(listName)」\(todoCount) 项", "Reminders “\(listName)”: \(todoCount)") : nil,
        ].compactMap(\.self).joined(separator: " · "))

        func save(_ event: EKEvent) throws {
            try store.save(event, span: .thisEvent, commit: false)
            receipt.ids.append(event.calendarItemIdentifier)
        }
        try commit {
            for (item, dates) in zip(items, previewed) {
                let source = options.sourceText?.trimmed ?? ""
                let notes = [item.notes, source.isEmpty ? nil : L("原文：\n\(source)", "Source:\n\(source)")].compactMap(\.self)
                let note = notes.isEmpty ? nil : notes.joined(separator: "\n\n")
                guard item.kind == .todo else {
                    try save(event(for: item, in: calendar!, alerts: dates, notes: note))
                    continue
                }
                let reminder = reminder(for: item, in: list!, alert: dates.last, notes: note)
                try store.save(reminder, commit: false)
                receipt.ids.append(reminder.calendarItemIdentifier)
                if dates.count > 1 { try save(earlyAlert(for: item, reminder, in: calendar!, at: dates[0])) }
            }
        }
        return receipt
    }

    func undo(_ receipt: WriteReceipt) throws {
        try commit {
            for id in receipt.ids {
                switch store.calendarItem(withIdentifier: id) {
                case let event as EKEvent: try store.remove(event, span: .thisEvent, commit: false)
                case let reminder as EKReminder: try store.remove(reminder, commit: false)
                default: break // 已经删掉了
                }
            }
        }
    }

    /// 把待办标为已完成。找不到的跳过：已经在别的设备上删掉了
    func complete(_ ids: [String]) throws {
        try commit {
            for case let reminder as EKReminder in ids.map(store.calendarItem(withIdentifier:)) {
                reminder.isCompleted = true
                try store.save(reminder, commit: false)
            }
        }
    }

    /// 一起提交，有一步不成就都不算
    private func commit(_ changes: () throws -> Void) throws {
        do {
            try changes()
            try store.commit()
        } catch {
            store.reset()
            throw CalendarError.saveFailed(error.localizedDescription)
        }
    }

    private func event(for item: ExtractedItem, in calendar: EKCalendar, alerts: [Date], notes: String?) -> EKEvent {
        let event = EKEvent(eventStore: store), start = item.start?.date ?? Date()
        event.calendar = calendar
        event.title = item.title
        event.isAllDay = item.isAllDay
        event.startDate = start
        event.endDate = item.end?.date ?? start.addingTimeInterval(ExtractedItem.defaultEventDuration)
        event.location = item.location
        event.notes = notes
        // 用相对开始的偏移：之后在「日历」里改期，提醒会跟着走。
        // 整体赋值而不是逐个添加：设成全天时系统会自己放进一个默认闹钟，要一起换掉
        event.alarms = alerts.map { EKAlarm(relativeOffset: $0.timeIntervalSince(start)) }
        return event
    }

    private func reminder(for item: ExtractedItem, in list: EKCalendar, alert: Date?, notes: String?) -> EKReminder {
        let reminder = EKReminder(eventStore: store)
        reminder.calendar = list
        reminder.title = item.title
        reminder.location = item.location
        reminder.notes = notes
        if let due = item.due {
            var parts = Calendar.current.dateComponents(due.hasTime ? [.year, .month, .day, .hour, .minute] : [.year, .month, .day], from: due.date)
            if due.hasTime { parts.timeZone = .current }
            reminder.dueDateComponents = parts
            // 不加闹钟，提醒事项不会通知
            if let alert { reminder.addAlarm(EKAlarm(absoluteDate: alert)) }
        }
        return reminder
    }

    // MARK: - 替待办提前提醒的日程

    /// 写在这种日程的备注里，免得在日历里看到时不知道是什么。用户日历里已有的也靠它认出来，所以两种语言都一个字不能改
    private static let earlyAlertNotes = [
        "Daycatch 用这条日程提前提醒你。待办本身在「提醒事项」里，做完在那里打勾。",
        "Daycatch uses this event to alert you ahead of time. The todo itself is in Reminders; check it off there.",
    ]
    /// 在「提醒事项」里打开某条待办的链接
    private static let reminderScheme = "x-apple-reminderkit"

    /// 一条提醒事项靠不住能响两次：第一次的通知还留在通知中心时，系统不会再弹第二次。
    /// 所以待办到点那次由提醒事项响，提前那次由日历里一条同名日程响
    private func earlyAlert(for todo: ExtractedItem, _ reminder: EKReminder, in calendar: EKCalendar, at date: Date) -> EKEvent {
        var item = todo
        item.setKind(.event, now: Date())
        let event = event(for: item, in: calendar, alerts: [date], notes: L(Self.earlyAlertNotes[0], Self.earlyAlertNotes[1]))
        if !event.isAllDay { event.endDate = event.startDate.addingTimeInterval(15 * 60) }
        event.url = URL(string: "\(Self.reminderScheme)://REMCDReminder/\(reminder.calendarItemIdentifier)")
        return event
    }

    /// 要据此隐藏和删除，所以光有链接不算：用户从「提醒事项」拖进日历的日程也可能带这种链接，还要备注是我们写的
    static func isEarlyAlert(_ event: EKEvent) -> Bool {
        event.url?.scheme == reminderScheme && earlyAlertNotes.contains { event.notes?.hasPrefix($0) == true }
    }

    /// 待办提前做完了，就删掉替它提前提醒的日程，不然到时候还会响。
    /// 找不到对应的待办时不动：可能只是还没同步过来，误删会少一次提醒
    func removeFinishedEarlyAlerts() {
        guard Self.hasAccess(.event), Self.hasAccess(.todo) else { return }
        for event in events(from: Date(), to: Date() + 366 * 86400) where Self.isEarlyAlert(event) && event.calendar.allowsContentModifications {
            let todo = event.url.flatMap { store.calendarItem(withIdentifier: $0.lastPathComponent) } as? EKReminder
            if todo?.isCompleted == true { try? reader?.remove(event, span: .thisEvent, commit: true) }
        }
    }

    // MARK: - 读取

    /// 和这段时间有重叠的日程，不含已取消的
    private func events(from start: Date, to end: Date) -> [EKEvent] {
        let store = EKEventStore()
        reader = store
        return store.events(matching: store.predicateForEvents(withStart: start, end: end, calendars: nil)).filter { $0.status != .canceled }
    }

    /// 没完成的待办。EKReminder 不能带到别的线程，所以就地转换；读不到时报错，不能当成没有
    private func todos<T: Sendable>(_ transform: @escaping @Sendable (EKReminder) -> T) async throws -> [T] {
        let predicate = store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil)
        return try await withCheckedThrowingContinuation { continuation in
            let done: @Sendable ([EKReminder]?) -> Void = { reminders in // 同样在后台队列回调
                guard let reminders else { return continuation.resume(throwing: CalendarError.denied(.todo)) }
                continuation.resume(returning: reminders.filter { !$0.isCompleted }.map(transform))
            }
            store.fetchReminders(matching: predicate, completion: done)
        }
    }

    /// 这段时间的日程，按时间排好。替待办提前响的不算，待办那栏已经有了
    func eventEntries(from start: Date, to end: Date) -> [AgendaEntry] {
        events(from: start, to: end).filter { !Self.isEarlyAlert($0) }.map { Self.entry($0, now: start) }.sorted { $0.sortDate < $1.sortDate }
    }

    /// 没完成的待办，由近到远，过期的在最前，没写日期的在最后
    func todoEntries(now: Date) async -> [AgendaEntry] {
        let entries = (try? await todos { Self.entry($0, now: now) }) ?? []
        return entries.sorted { $0.sortDate == $1.sortDate ? $0.title.localizedStandardCompare($1.title) == .orderedAscending : $0.sortDate < $1.sortDate }
    }

    /// 这段时间里会响的每一次提醒，按时间排好
    func alerts(from start: Date, to end: Date) async throws -> [QQAlert] {
        guard Self.hasAccess(.event) || Self.hasAccess(.todo) else { throw CalendarError.denied(.event) }
        var alerts: Set<QQAlert> = []
        if Self.hasAccess(.event) {
            // 提醒可能比日程早好几天，往后多查两周。订阅的日历和生日，系统默认不提醒
            for event in events(from: start, to: end + 14 * 86400) where ![.subscription, .birthday].contains(event.calendar.type) {
                var entry = Self.entry(event, now: start)
                // 替待办提前响的那条日程，按待办来写
                if Self.isEarlyAlert(event) { entry.kind = .todo }
                alerts.formUnion(Self.alerts(event, entry))
            }
        }
        if Self.hasAccess(.todo) { alerts.formUnion(try await todos { Self.alerts($0, Self.entry($0, now: start)) }.joined()) }
        let range = Int(start.timeIntervalSince1970)...Int(end.timeIntervalSince1970)
        return alerts.filter { range.contains($0.at) }.sorted { ($0.at, $0.text) < ($1.at, $1.text) }
    }

    private nonisolated static func alerts(_ item: EKCalendarItem, _ entry: AgendaEntry) -> [QQAlert] {
        // 到了某个地点才响的，没有时间可言
        (item.alarms ?? []).filter { $0.structuredLocation == nil }.compactMap { alarm in
            (alarm.absoluteDate ?? entry.date?.addingTimeInterval(alarm.relativeOffset)).map { QQAlert(entry, at: $0) }
        }
    }

    private nonisolated static func entry(_ item: EKCalendarItem, now: Date) -> AgendaEntry {
        func clean(_ text: String?) -> String? {
            let text = text?.trimmed ?? ""
            return text.isEmpty ? nil : text
        }
        let event = item as? EKEvent, due = (item as? EKReminder)?.dueDateComponents, calendar = Calendar.current
        let date = event?.startDate ?? due.flatMap(calendar.date), hasTime = event.map { !$0.isAllDay } ?? (due?.hour != nil)
        let color = item.calendar?.color.usingColorSpace(.sRGB)
        return AgendaEntry(
            // 重复的日程和待办，每一次的标识都一样，加上时间才分得开
            id: "\(item.calendarItemIdentifier)@\(date.map { String(Int($0.timeIntervalSince1970)) } ?? "none")",
            kind: event == nil ? .todo : .event,
            title: clean(item.title) ?? (event == nil ? L("未命名待办", "Untitled reminder") : L("未命名日程", "Untitled event")),
            date: date, end: event?.endDate, isAllDay: event?.isAllDay ?? false, hasTime: hasTime, location: clean(item.location),
            calendarTitle: clean(item.calendar?.title) ?? (event == nil ? L("提醒事项", "Reminders") : L("日历", "Calendar")),
            calendarColorHex: color.map { [$0.redComponent, $0.greenComponent, $0.blueComponent].reduce(0) { $0 << 8 | UInt32((min(max($1, 0), 1) * 255).rounded()) } },
            // 只写了日期的待办，当天不算过期
            isOverdue: event == nil && date.map { $0 < (hasTime ? now : calendar.startOfDay(for: now)) } ?? false
        )
    }

    /// 从 `AgendaEntry.id` 取回这一条在 EventKit 里的标识，改动它时用
    static func itemID(_ entryID: AgendaEntry.ID) -> String { String(entryID[..<(entryID.lastIndex(of: "@") ?? entryID.endIndex)]) }
}
