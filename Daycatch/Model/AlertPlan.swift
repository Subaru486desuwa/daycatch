import Foundation

/// 事项类型，只用来决定提前多久提醒。AI 只判断类型，分钟数查表，免得每次给的都不一样
enum ItemCategory: String, Sendable, CaseIterable {
    case meeting, outing, flight, deadline

    var defaultLeadMinutes: Int {
        switch self {
        case .meeting: 15
        case .outing: 60
        case .flight: 180
        case .deadline: 1440
        }
    }
}

/// 原文没说提前多久时用的提前量（设置里可改）
struct AlarmDefaults: Sendable, Equatable {
    static let options = [0, 5, 10, 15, 30, 60, 120, 180, 1440, 2880]

    /// 没改过的类型不在里面，按 `defaultLeadMinutes`
    var leadMinutes: [ItemCategory: Int] = [:]
    /// 没有类型的日程；nil = 不提醒
    var otherEventMinutes: Int?

    func lead(for category: ItemCategory) -> Int { leadMinutes[category] ?? category.defaultLeadMinutes }
}

/// 一条事项实际会写入的提醒：先提前一次，再到点一次
struct AlertPlan: Sendable, Equatable {
    /// 到点的时刻：日程开始 / 待办截止；没写具体时间的是当天 9:00
    var anchor: Date
    /// 从早到晚排列，0 = 到点
    var minutesBefore: [Int]
    /// 每次响的时刻，和 `minutesBefore` 一一对应
    var dates: [Date]
}

extension ExtractedItem {
    private static let day = 1440
    /// 没写具体时间的事项当天几点提醒；9 点已经过了（上午说"今天要交"）就改到傍晚
    private static let dateOnlyHours = [9, 18]
    /// 来不及按原定提前量提醒时的备选
    private static let shorterLeads = [1440, 180, 120, 60, 30, 15, 10, 5]

    /// nil 表示不提醒：选了「不提醒」、没有日期，或时间已经过了
    func alertPlan(defaults: AlarmDefaults, now: Date, calendar: Calendar) -> AlertPlan? {
        let byTable = category.map(defaults.lead) ?? (kind == .event ? defaults.otherEventMinutes : 0)
        guard let lead = effectiveAlarmMinutes(defaults: byTable), let target = primaryDate else { return nil }

        func date(_ minutes: Int, before anchor: Date) -> Date {
            // 整天数按日历倒推：中间隔着夏令时切换，也还是同一个钟点
            if minutes % Self.day == 0, let date = calendar.date(byAdding: .day, value: -minutes / Self.day, to: anchor) { return date }
            return anchor.addingTimeInterval(-TimeInterval(minutes) * 60)
        }
        func plan(_ anchor: Date, early: Int?) -> AlertPlan {
            let minutes = early.map { [$0, 0] } ?? [0]
            return AlertPlan(anchor: anchor, minutesBefore: minutes, dates: minutes.map { date($0, before: anchor) })
        }

        guard target.hasTime else {
            let hours = Self.dateOnlyHours.compactMap { calendar.date(bySettingHour: $0, minute: 0, second: 0, of: target.date) }
            guard let anchor = hours.first(where: { $0 > now }) else { return nil }
            // 不知道几点，提前几小时没有意义：没说提前多久的日程改成提前一天，其余的只有提前一天以上才多响一次
            let lead = kind == .event && alarmMinutesBefore == nil && lead > 0 ? max(lead, Self.day) : lead
            return plan(anchor, early: [lead, Self.day].first { $0 <= lead && $0 >= Self.day && date($0, before: anchor) > now })
        }

        let remaining = target.date.timeIntervalSince(now) / 60
        guard remaining > 0 else { return nil }
        // 来不及就缩短：取不超过剩余时间一半的最大一档，给准备留出时间
        let early = date(lead, before: target.date) > now ? lead : Self.shorterLeads.first { Double($0) <= remaining / 2 }
        return plan(target.date, early: early == 0 ? nil : early)
    }

    /// 行内编辑里能选的提前量。只列来得及的，选了哪个就照哪个写入；
    /// 口头说的分钟数（如提前 45 分钟）不在固定选项里，也要列出来
    func alertChoices(defaults: AlarmDefaults, now: Date, calendar: Calendar) -> [AlertPlan] {
        let current = alertPlan(defaults: defaults, now: now, calendar: calendar).map { [$0.minutesBefore[0]] } ?? []
        return Set(AlarmDefaults.options + current).sorted().compactMap { minutes in
            var item = self
            item.alarmMinutesBefore = minutes
            let plan = item.alertPlan(defaults: defaults, now: now, calendar: calendar)
            return plan?.minutesBefore[0] == minutes ? plan : nil
        }
    }
}
