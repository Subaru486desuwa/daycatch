import Foundation

enum ExtractionError: NoticeError, Equatable {
    case emptyResponse, notJSON, invalidStructure(String)

    var notice: Notice {
        let reason = switch self {
        case .emptyResponse: L("AI 没有返回任何内容", "The AI returned nothing")
        case .notJSON: L("AI 返回的内容不是有效的 JSON", "The AI response isn’t valid JSON")
        case .invalidStructure(let detail): L("AI 返回的结构不符合要求：\(detail)", "The AI response has the wrong structure: \(detail)")
        }
        return Notice(
            title: L("AI 返回的内容无法解析", "The AI response couldn’t be parsed"),
            message: L("\(reason)。可以重试一次，或在设置里换一个模型。", "\(reason). Try again, or pick another model in Settings."), action: .retry
        )
    }
}

/// 把 AI 的回复解析成 `ExtractionResult`。尽量宽容：代码块和前后的说明文字会剥掉，不合法的事项会跳过，
/// 只有整体看不懂才抛错；AI 返回什么都不会崩溃
struct ExtractionParser: Sendable {
    var timeZone: TimeZone

    func parse(_ raw: String) throws -> ExtractionResult {
        guard !raw.trimmed.isEmpty else { throw ExtractionError.emptyResponse }
        guard let json = Self.json(in: raw), let object = try? JSONSerialization.jsonObject(with: Data(json.utf8)) else { throw ExtractionError.notJSON }
        // 有的模型直接给出事项列表
        let reply = object as? [String: Any] ?? ["items": object]
        var result = ExtractionResult(summary: text(reply["summary"]), items: [], answer: text(reply["answer"]))
        if let query = reply["query"] as? [String: Any] {
            result.query = AgendaQuery(
                from: date(query["from"]), to: date(query["to"]), kind: text(query["kind"]).flatMap { ItemKind(rawValue: $0.lowercased()) },
                keywords: (query["keywords"] as? [Any] ?? []).compactMap(text)
            )
        }
        let items: [Any]
        switch reply["items"] {
        case let list as [Any]: items = list
        case nil, is NSNull:
            // 没有 items 也没有标题：没识别到事项；有标题：只给了一个事项
            guard reply["kind"] != nil || reply["title"] != nil else { return result }
            items = [reply]
        default: throw ExtractionError.invalidStructure(L("items 不是数组", "items is not an array"))
        }
        result.items = items.compactMap { ($0 as? [String: Any]).flatMap(item) }
        if result.items.isEmpty, !items.isEmpty {
            throw ExtractionError.invalidStructure(L("没有一个事项包含可用的标题和时间", "no item had a usable title and time"))
        }
        return result
    }

    private func item(_ dict: [String: Any]) -> ExtractedItem? {
        guard let title = text(dict["title"]) else { return nil }
        let alarm = text(dict["alarmMinutesBefore"]).flatMap(Double.init) ?? -.infinity
        var item = ExtractedItem(
            kind: .todo, title: title, location: text(dict["location"]), notes: text(dict["notes"]),
            alarmMinutesBefore: (Double(ExtractedItem.alarmNone)...Double(ExtractedItem.alarmLimit)).contains(alarm) ? Int(alarm) : nil,
            category: text(dict["category"]).flatMap { ItemCategory(rawValue: $0.lowercased()) },
            inferred: Set((dict["inferred"] as? [Any] ?? []).compactMap { text($0)?.lowercased() })
        )
        let start = date(dict["start"]), end = date(dict["end"])
        let kind = (text(dict["kind"]) ?? text(dict["type"]) ?? "").lowercased()
        // 没说类型但有开始时间的算日程；没有开始时间的"日程"写不进日历，当作待办
        guard let start, !["todo", "task", "reminder", "待办"].contains(kind) else {
            item.due = date(dict["due"]) ?? start
            return item
        }
        item.kind = .event
        item.isAllDay = !start.hasTime || ["true", "yes", "1"].contains(text(dict["allDay"])?.lowercased())
        if item.isAllDay {
            item.start = ItemDate(date: start.date, hasTime: false)
            item.end = ItemDate(date: max(start.date, end?.date ?? start.date), hasTime: false)
            return item
        }
        item.start = start
        if let end, end.hasTime, end.date > start.date {
            item.end = end
        } else {
            item.end = ItemDate(date: start.date.addingTimeInterval(ExtractedItem.defaultEventDuration), hasTime: true)
            item.inferred.insert("end")
        }
        return item
    }

    /// 第一个 { 到最后一个 }，没有就找 [ … ]
    private static func json(in text: String) -> Substring? {
        for (open, close) in [("{", "}"), ("[", "]")] as [(Character, Character)] {
            if let start = text.firstIndex(of: open), let end = text.lastIndex(of: close), start < end { return text[start...end] }
        }
        return nil
    }

    /// 字符串或数字都行；空的、写成 "null" 的算没有
    private func text(_ value: Any?) -> String? {
        let text = (value as? String ?? (value as? NSNumber)?.stringValue ?? "").trimmed
        return text.isEmpty || text.lowercased() == "null" ? nil : text
    }

    private func date(_ value: Any?) -> ItemDate? { text(value).flatMap(ISODateParser(timeZone: timeZone).parse) }
}

/// 解析 `2026-11-19T15:00:00+08:00` 这类时间。秒、毫秒、时区都可以没有，中间也可以是空格；
/// 没写时区的按传入的算，只有日期的 `hasTime = false`
struct ISODateParser: Sendable {
    var timeZone: TimeZone

    func parse(_ raw: String) -> ItemDate? {
        let text = raw.trimmed.replacingOccurrences(of: " ", with: "T")
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.isLenient = false // 不写的话，11 月 31 日会被当成 12 月 1 日
        func date(_ format: String) -> Date? {
            formatter.dateFormat = format
            return formatter.date(from: text)
        }
        if text.count == 10 { return date("yyyy-MM-dd").map { ItemDate(date: $0, hasTime: false) } }
        for time in ["HH:mm:ss", "HH:mm", "HH:mm:ss.SSS"] {
            for zone in ["XXXXX", "XX", ""] {
                if let date = date("yyyy-MM-dd'T'" + time + zone) { return ItemDate(date: date, hasTime: true) }
            }
        }
        return nil
    }
}
