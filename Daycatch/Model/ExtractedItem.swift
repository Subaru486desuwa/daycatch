import Foundation

enum ItemKind: String, Sendable {
    /// 日程写进「日历」，待办写进「提醒事项」
    case event, todo
}

/// 一个时间点。原文可能只给到日期（"11 月 21 日前"），也可能精确到分钟
struct ItemDate: Sendable, Equatable {
    var date: Date
    var hasTime: Bool
}

struct ExtractedItem: Identifiable, Sendable, Equatable {
    static let defaultEventDuration: TimeInterval = 3600
    /// 原文或编辑时明确说了「不提醒」
    static let alarmNone = -1
    /// 最多提前一年。更大的数只会是听错或模型写错
    static let alarmLimit = 365 * 1440

    var id = UUID()
    var kind: ItemKind
    var title: String
    /// 日程一定有起止
    var start: ItemDate?
    var end: ItemDate?
    /// 待办的截止时间，可以没有
    var due: ItemDate?
    var isAllDay = false
    var location: String?
    var notes: String?
    /// 说好的提前量；nil = 跟随设置
    var alarmMinutesBefore: Int?
    /// 决定默认提前多久；nil = 不属于任何一类
    var category: ItemCategory?
    /// AI 推断的、不是原文给出的字段名，见提示词里的 `inferred`
    var inferred: Set<String> = []

    /// 日程取开始，待办取截止
    var primaryDate: ItemDate? { kind == .event ? start : due }

    var eventDuration: TimeInterval {
        guard let start, let end else { return Self.defaultEventDuration }
        return max(0, end.date.timeIntervalSince(start.date))
    }

    /// 实际会写入的提前分钟数；nil = 不提醒
    func effectiveAlarmMinutes(defaults: Int?) -> Int? {
        guard let explicit = alarmMinutesBefore else { return defaults }
        return explicit == Self.alarmNone ? nil : max(0, explicit)
    }
}

struct ExtractionResult: Sendable, Equatable {
    var summary: String?
    var items: [ExtractedItem]
    /// 用户在问自己的安排：要查的范围
    var query: AgendaQuery?
    /// 用户在问别的：AI 的回答
    var answer: String?
}

// MARK: - 行内编辑

extension ExtractedItem {
    /// 改开始时间，时长不变
    mutating func setStart(_ date: Date) {
        let duration = eventDuration
        start = ItemDate(date: date, hasTime: !isAllDay)
        end = ItemDate(date: date.addingTimeInterval(duration), hasTime: !isAllDay)
        inferred.subtract(["start", "time", "date"])
    }

    mutating func setEnd(_ date: Date) {
        guard let start else { return }
        end = ItemDate(date: max(date, start.date.addingTimeInterval(isAllDay ? 0 : 300)), hasTime: !isAllDay)
        inferred.remove("end")
    }

    mutating func setAllDay(_ allDay: Bool, calendar: Calendar) {
        guard allDay != isAllDay, let start else { return }
        let day = calendar.startOfDay(for: start.date)
        guard allDay else { return begin(at: calendar.date(byAdding: .hour, value: 9, to: day) ?? day, guessing: ["time", "end"]) }
        isAllDay = true
        self.start = ItemDate(date: day, hasTime: false)
        end = ItemDate(date: max(day, calendar.startOfDay(for: end?.date ?? day)), hasTime: false)
    }

    mutating func setDue(_ date: Date?, hasTime: Bool) {
        due = date.map { ItemDate(date: $0, hasTime: hasTime) }
        inferred.subtract(["due", "date", "time"])
    }

    mutating func setKind(_ newKind: ItemKind, now: Date) {
        guard newKind != kind else { return }
        kind = newKind
        if newKind == .todo {
            due = start.map { ItemDate(date: $0.date, hasTime: $0.hasTime && !isAllDay) }
            (start, end, isAllDay) = (nil, nil, false)
            return
        }
        if let due, due.hasTime {
            begin(at: due.date, guessing: ["end"])
        } else if let due {
            (start, end, isAllDay) = (due, due, true)
        } else { // 没有时间：先放在下一个整点
            let hour = (now.timeIntervalSinceReferenceDate / 3600).rounded(.down) + 1
            begin(at: Date(timeIntervalSinceReferenceDate: hour * 3600), guessing: ["date", "time", "end"])
        }
        due = nil
    }

    private mutating func begin(at date: Date, guessing fields: Set<String>) {
        isAllDay = false
        start = ItemDate(date: date, hasTime: true)
        end = ItemDate(date: date.addingTimeInterval(Self.defaultEventDuration), hasTime: true)
        inferred.formUnion(fields)
    }
}

extension String {
    /// 去掉首尾的空白和换行
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
}
