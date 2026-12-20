import Foundation

/// 日程面板和回答里的一条：「日历」里的日程，或「提醒事项」里没完成的待办
struct AgendaEntry: Identifiable, Equatable, Sendable {
    var id: String
    var kind: ItemKind
    var title: String
    /// 日程的开始 / 待办的截止；nil = 没有截止日期
    var date: Date?
    var end: Date?
    var isAllDay: Bool
    var hasTime: Bool
    var location: String?
    var calendarTitle: String
    var calendarColorHex: UInt32?
    var isOverdue: Bool

    /// 没有日期的待办排在最后
    var sortDate: Date { date ?? .distantFuture }
}

/// 用户问自己的安排时要查什么。AI 只给出这个范围，清单由 App 在本机查，日历内容不发出去
struct AgendaQuery: Sendable, Equatable {
    /// nil = 从现在起
    var from: ItemDate?
    /// nil = 不限
    var to: ItemDate?
    /// nil = 日程和待办都查
    var kind: ItemKind?
    /// 标题、地点或日历名里有其中一个就算；空 = 不限
    var keywords: [String] = []

    /// 只写了日期时，含那一整天
    func interval(now: Date, calendar: Calendar) -> DateInterval {
        let start = from.map { $0.hasTime ? $0.date : calendar.startOfDay(for: $0.date) } ?? now
        let end = to.map { $0.hasTime ? $0.date : Self.nextDay($0.date, calendar) } ?? calendar.date(byAdding: .year, value: 1, to: start)!
        // 只问某一刻（"三点有空吗"），或者模型把起止写反了
        return DateInterval(start: start, end: max(end, start.addingTimeInterval(3600)))
    }

    /// 挑出符合的，按时间由近到远，没写日期的待办排最后
    func matches(in entries: [AgendaEntry], now: Date, calendar: Calendar) -> [AgendaEntry] {
        let range = interval(now: now, calendar: calendar)
        let coversNow = range.start <= now && now < range.end
        return entries.filter { entry in
            guard kind == nil || entry.kind == kind, matchesKeywords(entry) else { return false }
            // 没写日期的、过期还没做的，现在都还要做
            guard let start = entry.date else { return coversNow }
            if entry.isOverdue, coversNow { return true }

            let isDeadline = entry.kind == .todo && entry.hasTime
            let end = entry.kind == .event ? entry.end ?? start : isDeadline ? start : Self.nextDay(start, calendar)
            // "六点前要做什么"：六点截止的也算；六点才开始的会不算
            let startsInTime = start < range.end || (isDeadline && start == range.end)
            let isOver = end <= range.start && start < range.start
            return startsInTime && !isOver
        }
        .sorted { $0.sortDate < $1.sortDate }
    }

    private func matchesKeywords(_ entry: AgendaEntry) -> Bool {
        keywords.isEmpty || keywords.contains { word in
            [entry.title, entry.location ?? "", entry.calendarTitle].contains { $0.localizedStandardContains(word) }
        }
    }

    private static func nextDay(_ date: Date, _ calendar: Calendar) -> Date {
        calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: date))!
    }
}

/// 在本机查到的结果
struct AgendaAnswer: Sendable, Equatable {
    var query: AgendaQuery
    var entries: [AgendaEntry]
    /// 日程和待办都要查，但其中一种没有权限
    var denied: ItemKind?
}
