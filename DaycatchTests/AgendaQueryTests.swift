import XCTest

/// 「最近有什么要做的」：AI 只给出要查的范围，清单在本机挑
final class AgendaQueryTests: XCTestCase {
    private let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = shanghai
        return calendar
    }()

    private func day(_ month: Int, _ day: Int) -> ItemDate { ItemDate(date: shanghaiDate(2026, month, day), hasTime: false) }
    private func time(_ month: Int, _ day: Int, _ hour: Int) -> ItemDate { ItemDate(date: shanghaiDate(2026, month, day, hour), hasTime: true) }

    private func event(_ title: String, _ start: Date, _ end: Date, isAllDay: Bool = false, location: String? = nil, calendar: String = "个人") -> AgendaEntry {
        AgendaEntry(id: title, kind: .event, title: title, date: start, end: end, isAllDay: isAllDay, hasTime: !isAllDay, location: location, calendarTitle: calendar, isOverdue: false)
    }

    private func todo(_ title: String, _ due: ItemDate?) -> AgendaEntry {
        let isOverdue = due.map { $0.date < ($0.hasTime ? referenceNow : calendar.startOfDay(for: referenceNow)) } ?? false
        return AgendaEntry(id: title, kind: .todo, title: title, date: due?.date, isAllDay: false, hasTime: due?.hasTime ?? false, calendarTitle: "提醒", isOverdue: isOverdue)
    }

    /// 现在是 11月17日 周二 17:43
    private func titles(_ query: AgendaQuery, _ entries: [AgendaEntry]) -> [String] {
        query.matches(in: entries, now: referenceNow, calendar: calendar).map(\.title)
    }

    private lazy var todos = [todo("没写日期", nil), todo("下个月交", day(12, 20)), todo("今天交", day(11, 17)), todo("昨天就该交", time(11, 16, 18)), todo("后天六点交", time(11, 19, 18))]

    func testOpenTodosIncludeOverdueAndUndated() {
        XCTAssertEqual(titles(AgendaQuery(kind: .todo), todos), ["昨天就该交", "今天交", "后天六点交", "下个月交", "没写日期"])
        // 问的是以后某天，就只看那天
        XCTAssertEqual(titles(AgendaQuery(from: day(11, 19), to: day(11, 19)), todos), ["后天六点交"])
        XCTAssertEqual(titles(AgendaQuery(to: day(11, 24)), todos), ["昨天就该交", "今天交", "后天六点交", "没写日期"])
    }

    func testTodoDueExactlyAtTheEndCounts() {
        XCTAssertEqual(titles(AgendaQuery(from: time(11, 19, 12), to: time(11, 19, 18)), todos), ["后天六点交"])
        // 只有日期的待办算那一整天，前一天不算
        XCTAssertEqual(titles(AgendaQuery(from: day(12, 19), to: day(12, 19)), todos), [])
    }

    func testEventsOverlappingTheRange() {
        let events = [
            event("跨到明天", shanghaiDate(2026, 11, 17, 22), shanghaiDate(2026, 11, 18, 1)),
            event("明天上午", shanghaiDate(2026, 11, 18, 10), shanghaiDate(2026, 11, 18, 12)),
            event("明天全天", shanghaiDate(2026, 11, 18), shanghaiDate(2026, 11, 18, 23, 59), isAllDay: true),
            event("后天全天", shanghaiDate(2026, 11, 19), shanghaiDate(2026, 11, 19, 23, 59), isAllDay: true),
        ]
        XCTAssertEqual(titles(AgendaQuery(from: day(11, 18), to: day(11, 18)), events), ["跨到明天", "明天全天", "明天上午"])
        // 十二点结束的会不占下午
        XCTAssertEqual(titles(AgendaQuery(from: time(11, 18, 12), to: time(11, 18, 18)), events), ["明天全天"])
        XCTAssertEqual(titles(AgendaQuery(from: day(11, 18), to: day(11, 18), kind: .todo), events), [])
    }

    func testPastEventsCanBeAskedAbout() {
        let events = [event("昨天的会", shanghaiDate(2026, 11, 16, 10), shanghaiDate(2026, 11, 16, 11))]
        XCTAssertEqual(titles(AgendaQuery(from: day(11, 16), to: day(11, 16)), events), ["昨天的会"])
        XCTAssertEqual(titles(AgendaQuery(), events), [])
    }

    func testAnyKeywordMatchesTitleLocationOrCalendar() {
        let events = [
            event("口腔复诊", shanghaiDate(2026, 11, 20, 9), shanghaiDate(2026, 11, 20, 10)),
            event("Team Sync", shanghaiDate(2026, 11, 21, 9), shanghaiDate(2026, 11, 21, 10), location: "三楼"),
            event("Christmas Day", shanghaiDate(2026, 12, 25), shanghaiDate(2026, 12, 25, 23, 59), isAllDay: true, calendar: "US Holidays"),
        ]
        XCTAssertEqual(titles(AgendaQuery(keywords: ["牙", "口腔"]), events), ["口腔复诊"])
        XCTAssertEqual(titles(AgendaQuery(keywords: ["team"]), events), ["Team Sync"])
        XCTAssertEqual(titles(AgendaQuery(keywords: ["三楼"]), events), ["Team Sync"])
        XCTAssertEqual(titles(AgendaQuery(keywords: ["放假", "holiday"]), events), ["Christmas Day"])
        XCTAssertEqual(titles(AgendaQuery(keywords: ["体检"]), events), [])
    }

    /// 「三点有空吗」起止是同一刻；模型把起止写反也不能崩
    func testDegenerateRangesLookAtTheNextHour() {
        for query in [AgendaQuery(from: time(11, 18, 15), to: time(11, 18, 15)), AgendaQuery(from: time(11, 18, 15), to: day(11, 10))] {
            let range = query.interval(now: referenceNow, calendar: calendar)
            XCTAssertEqual(range.start, shanghaiDate(2026, 11, 18, 15))
            XCTAssertEqual(range.end, shanghaiDate(2026, 11, 18, 16))
        }
    }
}
