import XCTest

final class AlertPlanTests: XCTestCase {
    private let calendar = DateText(timeZone: shanghai).calendar
    private let defaults = AlarmDefaults(otherEventMinutes: 10)

    /// 11 月 20 日 15:00 的日程，离 referenceNow 有三天
    private func event(_ category: ItemCategory?, alarm: Int? = nil) -> ExtractedItem {
        ExtractedItem(
            kind: .event, title: "x",
            start: ItemDate(date: shanghaiDate(2026, 11, 20, 15), hasTime: true),
            end: ItemDate(date: shanghaiDate(2026, 11, 20, 16), hasTime: true),
            alarmMinutesBefore: alarm, category: category
        )
    }

    private func todo(_ due: Date, hasTime: Bool = true, _ category: ItemCategory? = .deadline) -> ExtractedItem {
        ExtractedItem(kind: .todo, title: "x", due: ItemDate(date: due, hasTime: hasTime), category: category)
    }

    private func minutes(_ item: ExtractedItem, now: Date = referenceNow) -> [Int]? {
        item.alertPlan(defaults: defaults, now: now, calendar: calendar)?.minutesBefore
    }

    // MARK: - 提前量

    func testCategoryTableDecidesLeadAndAlwaysAlertsOnTime() {
        XCTAssertEqual(minutes(event(.meeting)), [15, 0])
        XCTAssertEqual(minutes(event(.outing)), [60, 0])
        XCTAssertEqual(minutes(event(.flight)), [180, 0])
        XCTAssertEqual(minutes(todo(shanghaiDate(2026, 11, 20, 17))), [1440, 0])
    }

    func testSettingsOverrideTable() {
        let custom = AlarmDefaults(leadMinutes: [.meeting: 5, .outing: 0], otherEventMinutes: nil)
        func plan(_ item: ExtractedItem) -> [Int]? {
            item.alertPlan(defaults: custom, now: referenceNow, calendar: calendar)?.minutesBefore
        }
        XCTAssertEqual(plan(event(.meeting)), [5, 0])
        XCTAssertEqual(plan(event(.outing)), [0])
        XCTAssertEqual(plan(event(.flight)), [180, 0])
    }

    func testSpokenLeadBeatsTable() {
        XCTAssertEqual(minutes(event(.flight, alarm: 30)), [30, 0])
        XCTAssertEqual(minutes(event(.flight, alarm: 0)), [0])
        XCTAssertNil(minutes(event(.flight, alarm: ExtractedItem.alarmNone)))
    }

    func testOtherItemsKeepPreviousDefaults() {
        XCTAssertEqual(minutes(event(nil)), [10, 0])
        XCTAssertNil(event(nil).alertPlan(defaults: AlarmDefaults(), now: referenceNow, calendar: calendar))
        XCTAssertEqual(minutes(todo(shanghaiDate(2026, 11, 20, 17), nil)), [0])
        XCTAssertNil(minutes(ExtractedItem(kind: .todo, title: "没有截止时间")))
    }

    func testAlertDates() {
        let plan = event(.meeting).alertPlan(defaults: defaults, now: referenceNow, calendar: calendar)
        XCTAssertEqual(plan?.dates, [shanghaiDate(2026, 11, 20, 14, 45), shanghaiDate(2026, 11, 20, 15)])
    }

    // MARK: - 来不及提前

    func testLeadShrinksWhenThereIsNotEnoughTime() {
        // 下午 2 点说"今天 5 点前交"：提前一天已经过去了
        XCTAssertEqual(minutes(todo(shanghaiDate(2026, 11, 17, 17)), now: shanghaiDate(2026, 11, 17, 14)), [60, 0])
        XCTAssertEqual(minutes(todo(shanghaiDate(2026, 11, 17, 17)), now: shanghaiDate(2026, 11, 17, 16, 20)), [15, 0])
        XCTAssertEqual(minutes(todo(shanghaiDate(2026, 11, 17, 17)), now: shanghaiDate(2026, 11, 17, 16, 50)), [5, 0])
        XCTAssertEqual(minutes(todo(shanghaiDate(2026, 11, 17, 17)), now: shanghaiDate(2026, 11, 17, 16, 52)), [0])
        // 2 点 35 说 3 点要出门：到点才响就晚了
        XCTAssertEqual(minutes(event(.outing), now: shanghaiDate(2026, 11, 20, 14, 35)), [10, 0])
    }

    /// 以前下拉框会列出来不及的选项，选了又悄悄弹回去
    func testEditorOnlyOffersLeadsThatStillWork() {
        func choices(_ item: ExtractedItem, now: Date = referenceNow) -> [AlertPlan] {
            item.alertChoices(defaults: defaults, now: now, calendar: calendar)
        }
        // 离 3 点还有 25 分钟
        XCTAssertEqual(
            choices(event(.outing), now: shanghaiDate(2026, 11, 20, 14, 35)).map(\.minutesBefore),
            [[0], [5, 0], [10, 0], [15, 0]]
        )
        // 口头说的 45 分钟不在固定选项里
        XCTAssertTrue(choices(event(.outing, alarm: 45)).map(\.minutesBefore).contains([45, 0]))
        XCTAssertEqual(choices(event(.outing), now: shanghaiDate(2026, 11, 21)), [])

        // 没写几点的只能按天提前；选了「不提醒」，其他选项也照样写明当天几点
        var item = todo(shanghaiDate(2026, 11, 23), hasTime: false)
        item.alarmMinutesBefore = ExtractedItem.alarmNone
        XCTAssertEqual(choices(item).map(\.minutesBefore), [[0], [1440, 0], [2880, 0]])
        XCTAssertEqual(DateText(timeZone: shanghai).alertOption(0, choices(item)[0], for: item), "当天 09:00")
    }

    /// 模型胡编的数字以前会溢出崩溃
    func testHugeLeadDoesNotCrash() {
        var item = todo(shanghaiDate(2026, 11, 23), hasTime: false)
        for minutes in [999_999_999_999_999_999, Int.max] {
            item.alarmMinutesBefore = minutes
            XCTAssertEqual(self.minutes(item), [1440, 0])
        }
    }

    func testPastItemsGetNoAlert() {
        XCTAssertNil(minutes(event(.meeting), now: shanghaiDate(2026, 11, 20, 15)))
        XCTAssertNil(minutes(event(.meeting), now: shanghaiDate(2026, 11, 21)))
    }

    // MARK: - 夏令时

    func testDayLeadKeepsClockTimeAcrossDaylightSaving() {
        // 洛杉矶 2027 年 3 月 14 日凌晨拨快一小时，11 月 7 日凌晨拨慢一小时
        let calendar = DateText(timeZone: TimeZone(identifier: "America/Los_Angeles")!).calendar
        func date(_ month: Int, _ day: Int, _ hour: Int = 0) -> Date {
            calendar.date(from: DateComponents(year: 2027, month: month, day: day, hour: hour))!
        }
        func dates(_ item: ExtractedItem) -> [Date]? {
            item.alertPlan(defaults: defaults, now: date(3, 1), calendar: calendar)?.dates
        }
        XCTAssertEqual(dates(todo(date(3, 14, 15))), [date(3, 13, 15), date(3, 14, 15)])
        XCTAssertEqual(dates(todo(date(3, 14), hasTime: false)), [date(3, 13, 9), date(3, 14, 9)])
        XCTAssertEqual(dates(todo(date(11, 7, 15))), [date(11, 6, 15), date(11, 7, 15)])
        // 按小时提前的要真的隔那么久：凌晨 4 点起飞，3 小时前是拨快之前的 0 点
        XCTAssertEqual(dates(todo(date(3, 14, 4), .flight)), [date(3, 14, 0), date(3, 14, 4)])
    }

    // MARK: - 没写具体时间

    func testDateOnlyItemsAlertAtNine() {
        let plan = todo(shanghaiDate(2026, 11, 23), hasTime: false).alertPlan(defaults: defaults, now: referenceNow, calendar: calendar)
        XCTAssertEqual(plan?.dates, [shanghaiDate(2026, 11, 22, 9), shanghaiDate(2026, 11, 23, 9)])

        // 到点才做的待办只响一次
        XCTAssertEqual(minutes(todo(shanghaiDate(2026, 11, 23), hasTime: false, nil)), [0])
        // 明天截止：提前一天的 9 点已经过了，不能退到半夜去响
        XCTAssertEqual(minutes(todo(shanghaiDate(2026, 11, 18), hasTime: false)), [0])
        // 设成提前两天、但只剩一天多：退到提前一天
        let twoDays = AlarmDefaults(leadMinutes: [.deadline: 2880])
        let soon = todo(shanghaiDate(2026, 11, 19), hasTime: false)
        XCTAssertEqual(soon.alertPlan(defaults: twoDays, now: referenceNow, calendar: calendar)?.minutesBefore, [1440, 0])
    }

    /// 考试、会议没写几点时，当天早上才提醒太晚了
    func testDateOnlyEventsAlsoAlertTheDayBefore() {
        func allDay(_ day: Int = 21, _ category: ItemCategory? = nil, alarm: Int? = nil) -> ExtractedItem {
            let date = ItemDate(date: shanghaiDate(2026, 11, day), hasTime: false)
            return ExtractedItem(kind: .event, title: "x", start: date, end: date, isAllDay: true, alarmMinutesBefore: alarm, category: category)
        }
        func plan(_ item: ExtractedItem, _ defaults: AlarmDefaults) -> [Int]? {
            item.alertPlan(defaults: defaults, now: referenceNow, calendar: calendar)?.minutesBefore
        }
        for category in [nil, .meeting, .outing, .flight] as [ItemCategory?] {
            XCTAssertEqual(
                allDay(21, category).alertPlan(defaults: defaults, now: referenceNow, calendar: calendar)?.dates,
                [shanghaiDate(2026, 11, 20, 9), shanghaiDate(2026, 11, 21, 9)])
        }
        // 明天的事：前一天 9 点已经过了，只剩当天
        XCTAssertEqual(minutes(allDay(18)), [0])
        // 自己说好的照说的来
        XCTAssertEqual(minutes(allDay(alarm: 0)), [0])
        XCTAssertEqual(minutes(allDay(alarm: 60)), [0])
        XCTAssertEqual(minutes(allDay(alarm: 2880)), [2880, 0])
        XCTAssertNil(minutes(allDay(alarm: ExtractedItem.alarmNone)))
        // 设置里改过的也是：只在开始时、不提醒、提前两天
        XCTAssertEqual(plan(allDay(21, .meeting), AlarmDefaults(leadMinutes: [.meeting: 0])), [0])
        XCTAssertNil(plan(allDay(), AlarmDefaults()))
        XCTAssertEqual(plan(allDay(), AlarmDefaults(otherEventMinutes: 2880)), [2880, 0])
    }

    func testDateOnlyTodayMovesToEvening() {
        let today = todo(shanghaiDate(2026, 11, 17), hasTime: false)
        XCTAssertEqual(today.alertPlan(defaults: defaults, now: referenceNow, calendar: calendar)?.dates, [shanghaiDate(2026, 11, 17, 18)])
        XCTAssertNil(minutes(today, now: shanghaiDate(2026, 11, 17, 19)))
    }
}
