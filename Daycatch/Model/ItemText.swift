import Foundation

/// 事项行里的文字：时间和地点、备注和提醒、AI 推断的提示
extension DateText {
    /// - Parameter alerts: 实际会写入的提醒（见 `ExtractedItem.alertPlan`）
    func detailLines(for item: ExtractedItem, alerts: AlertPlan?) -> [String] {
        let time = if let start = item.start { eventTime(start: start.date, end: item.end?.date, isAllDay: item.isAllDay) }
            else if let due = item.due { dueTime(due.date, hasTime: due.hasTime) }
            else { L("无截止时间", "No due time") }
        return [[time, item.location], [item.notes, alerts.map { alertText($0, for: item) }]]
            .map { $0.compactMap(\.self).joined(separator: " · ") }.filter { !$0.isEmpty }
    }

    /// 每一次都写出来：「提前 1 小时、到点提醒」「提前 1 天、当天 09:00 提醒」
    private func alertText(_ alerts: AlertPlan, for item: ExtractedItem) -> String {
        let options = alerts.minutesBefore.map { alertOption($0, alerts, for: item) }
        return L(
            options.joined(separator: "、") + (item.primaryDate?.hasTime == false ? " 提醒" : "提醒"),
            "Alert " + options.map { $0.prefix(1).lowercased() + $0.dropFirst() }.joined(separator: ", ")
        )
    }

    /// 「提前 15 分钟」；0 是到点那一次，没写具体时间的要说明当天几点
    func alertOption(_ minutes: Int, _ alerts: AlertPlan, for item: ExtractedItem) -> String {
        if minutes > 0 { return Self.lead(minutes) }
        if item.primaryDate?.hasTime == false { return L("当天 \(clock(alerts.anchor))", "At \(clock(alerts.anchor)) that day") }
        return item.kind == .todo ? L("到点", "At due time") : Self.lead(0)
    }

    /// 「提前 1 天」「提前 2 小时」「提前 5 分钟」「开始时」
    static func lead(_ minutes: Int) -> String {
        if minutes == 0 { return L("开始时", "At start") }
        let (count, chinese, english) = minutes % 1440 == 0 ? (minutes / 1440, "天", "day")
            : minutes % 60 == 0 ? (minutes / 60, "小时", "hour") : (minutes, "分钟", "minute")
        return L("提前 \(count) \(chinese)", "\(plural(count, english)) before")
    }

    /// 哪些是 AI 猜的，提醒用户核对
    func warnings(for item: ExtractedItem) -> [String] {
        var fields = item.inferred, result: [String] = []
        /// 这几个字段里有没有猜的；看过就算处理了
        func guessed(_ names: String...) -> Bool {
            defer { fields.subtract(names) }
            return !fields.isDisjoint(with: names)
        }
        if item.primaryDate != nil, guessed("date") {
            result.append(L("原文日期不明确，请核对", "The date isn’t explicit in the text — please check it"))
        }
        if item.kind == .event {
            let time = guessed("start", "time"), end = guessed("end")
            if time, let start = item.start, !item.isAllDay {
                result.append(L("原文未写具体时间，暂按 \(clock(start.date))", "No time in the text — using \(clock(start.date))"))
            }
            if end, !item.isAllDay {
                let duration = duration(item.eventDuration)
                result.append(L("原文未写结束时间，暂按 \(duration)", "No end time in the text — using \(duration)"))
            }
        } else {
            let time = guessed("due", "time")
            if time, let due = item.due {
                let time = clock(due.date)
                result.append(due.hasTime
                    ? L("原文未写截止时间，暂按 \(time)", "No due time in the text — using \(time)")
                    : L("原文未写截止时间，暂按当天", "No due time in the text — using that day"))
            }
            fields.subtract(["start", "end"])
        }
        if guessed("location"), item.location != nil {
            result.append(L("地点由 AI 推断，请核对", "The location was guessed by the AI — please check it"))
        }
        // 剩下的字段说不清是哪里，笼统提醒一句
        if result.isEmpty, !fields.subtracting(["alarmminutesbefore", "alarm", "allday", "kind", "notes"]).isEmpty {
            result.append(L("部分信息由 AI 推断，请核对", "Some details were guessed by the AI — please check them"))
        }
        return result
    }
}
