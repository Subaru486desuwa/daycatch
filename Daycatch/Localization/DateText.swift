import Foundation

/// 日期和时间的文字。中文是「11月19日 周四」「15:00」，英文是「Thu, Nov 19」「3:00 PM」
struct DateText: Sendable {
    let calendar: Calendar

    init(timeZone: TimeZone = .current) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        calendar.locale = Localization.language.locale
        self.calendar = calendar
    }

    /// "11月" / "Nov"
    func month(_ date: Date) -> String { format(date, "MMM") }
    /// "周四" / "Thu"
    func weekday(_ date: Date) -> String { format(date, "EEE") }
    /// "11月19日" / "Nov 19"
    func monthDay(_ date: Date) -> String { format(date, "MMMd") }
    /// "15:00" / "3:00 PM"
    func clock(_ date: Date) -> String { format(date, nil) }

    /// "11月17日 周一" / "Mon, Nov 17"
    func dayTitle(_ date: Date, withYear: Bool = false) -> String {
        let day = format(date, withYear ? "yMMMd" : "MMMd"), weekday = weekday(date)
        return L("\(day) \(weekday)", "\(weekday), \(day)")
    }

    /// 日程的时间；跨天时带上结束日期："22:00 – 11月20日 01:00"
    func eventTime(start: Date, end: Date?, isAllDay: Bool) -> String {
        let end = end ?? start, isOneDay = calendar.isDate(start, inSameDayAs: end)
        if isAllDay {
            return isOneDay ? L("全天", "All day") : L("全天 · 至 \(monthDay(end))", "All day · until \(monthDay(end))")
        }
        return "\(clock(start)) – \(isOneDay ? "" : monthDay(end) + " ")\(clock(end))"
    }

    /// 待办的截止时间。不写成"X 前完成"：它也可能只是到点提醒，例如"Claude 会话将在 15:49 重置"
    func dueTime(_ due: Date, hasTime: Bool) -> String {
        hasTime ? L(clock(due), "Due \(clock(due))") : L("当天截止", "Due end of day")
    }

    /// 问的是哪段时间："11月18日 周三 12:00 – 18:00"；没写起点就是从现在起
    func range(from: ItemDate?, to: ItemDate?, now: Date = Date()) -> String {
        // 不是今年的带上年份
        func moment(_ item: ItemDate) -> String {
            let day = dayTitle(item.date, withYear: !calendar.isDate(item.date, equalTo: now, toGranularity: .year))
            return item.hasTime ? "\(day) \(clock(item.date))" : day
        }
        guard let from else { return to.map { "\(L("现在", "Now")) – \(moment($0))" } ?? L("从现在起", "From now on") }
        guard let to else { return L("\(moment(from))起", "From \(moment(from))") }
        guard calendar.isDate(from.date, inSameDayAs: to.date), from.hasTime == to.hasTime else { return "\(moment(from)) – \(moment(to))" }
        return from.hasTime ? "\(moment(from)) – \(clock(to.date))" : moment(from)
    }

    /// 相隔几个自然日：今天 = 0，明天 = 1，昨天 = -1
    func daysBetween(_ from: Date, _ to: Date) -> Int {
        calendar.dateComponents([.day], from: calendar.startOfDay(for: from), to: calendar.startOfDay(for: to)).day ?? 0
    }

    /// 「今天」「明天」「后天」「还有 3 天」「已过期 2 天」
    func countdown(days: Int) -> String {
        switch days {
        case ..<0: L("已过期 \(-days) 天", "\(plural(-days, "day")) overdue")
        case 0: L("今天", "Today")
        case 1: L("明天", "Tomorrow")
        case 2: L("后天", "In 2 days")
        default: L("还有 \(days) 天", "In \(plural(days, "day"))")
        }
    }

    /// 「45 分钟」「1 个半小时」「1 小时 15 分钟」
    func duration(_ seconds: TimeInterval) -> String {
        let (hours, rest) = Int((seconds / 60).rounded()).quotientAndRemainder(dividingBy: 60)
        if hours == 0 { return L("\(rest) 分钟", plural(rest, "minute")) }
        if rest == 0 { return L("\(hours) 小时", plural(hours, "hour")) }
        if rest == 30 { return L("\(hours) 个半小时", "\(hours).5 hours") }
        return L("\(hours) 小时 \(rest) 分钟", "\(plural(hours, "hour")) \(plural(rest, "minute"))")
    }

    /// `template` 为 nil 时只写几点几分
    private func format(_ date: Date, _ template: String?) -> String {
        let formatter = DateFormatter()
        formatter.locale = calendar.locale
        formatter.timeZone = calendar.timeZone
        formatter.calendar = calendar
        if let template { formatter.setLocalizedDateFormatFromTemplate(template) } else { formatter.timeStyle = .short }
        return formatter.string(from: date)
    }
}
