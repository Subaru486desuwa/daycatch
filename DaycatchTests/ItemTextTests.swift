import XCTest

final class ItemTextTests: XCTestCase {
    private let formatter = DateText(timeZone: shanghai)

    private func event(_ start: Date, _ end: Date, inferred: Set<String> = [], allDay: Bool = false) -> ExtractedItem {
        ExtractedItem(
            kind: .event, title: "会",
            start: ItemDate(date: start, hasTime: !allDay), end: ItemDate(date: end, hasTime: !allDay),
            isAllDay: allDay, inferred: inferred
        )
    }

    /// 日期列：日程取开始那天，待办取截止那天
    func testPrimaryDate() {
        let start = shanghaiDate(2026, 11, 19, 15), due = ItemDate(date: shanghaiDate(2026, 11, 23), hasTime: false)
        XCTAssertEqual(event(start, shanghaiDate(2026, 11, 19, 16, 30)).primaryDate?.date, start)
        XCTAssertEqual(formatter.month(start) + formatter.weekday(start), "11月周四")
        XCTAssertEqual(ExtractedItem(kind: .todo, title: "x", due: due).primaryDate, due)
        XCTAssertEqual(formatter.month(due.date) + formatter.weekday(due.date), "11月周一")
        XCTAssertNil(ExtractedItem(kind: .todo, title: "x").primaryDate)
    }

    func testEventDetailLinesMatchDesign() {
        var item = event(shanghaiDate(2026, 11, 19, 15), shanghaiDate(2026, 11, 19, 16, 30))
        item.location = "3 楼大会议室"
        item.notes = "线上会议号 728 391 045"
        let alerts = AlertPlan(anchor: shanghaiDate(2026, 11, 19, 15), minutesBefore: [15, 0], dates: [])
        XCTAssertEqual(formatter.detailLines(for: item, alerts: alerts), [
            "15:00 – 16:30 · 3 楼大会议室",
            "线上会议号 728 391 045 · 提前 15 分钟、开始时提醒",
        ])
        XCTAssertEqual(formatter.detailLines(for: item, alerts: nil).count, 2)
        item.notes = nil
        XCTAssertEqual(formatter.detailLines(for: item, alerts: nil), ["15:00 – 16:30 · 3 楼大会议室"])
    }

    func testCrossDayAndAllDay() {
        let cross = event(shanghaiDate(2026, 11, 19, 22), shanghaiDate(2026, 11, 20, 1))
        XCTAssertEqual(formatter.detailLines(for: cross, alerts: nil).first, "22:00 – 11月20日 01:00")
        let allDay = event(shanghaiDate(2026, 11, 28), shanghaiDate(2026, 11, 28), allDay: true)
        XCTAssertEqual(formatter.detailLines(for: allDay, alerts: nil).first, "全天")
        let multiDay = event(shanghaiDate(2026, 11, 28), shanghaiDate(2026, 11, 29), allDay: true)
        XCTAssertEqual(formatter.detailLines(for: multiDay, alerts: nil).first, "全天 · 至 11月29日")
    }

    func testTodoDueText() {
        var todo = ExtractedItem(kind: .todo, title: "x", due: ItemDate(date: shanghaiDate(2026, 11, 19, 15), hasTime: true))
        XCTAssertEqual(formatter.detailLines(for: todo, alerts: nil).first, "15:00")
        todo.due = ItemDate(date: shanghaiDate(2026, 11, 21), hasTime: false)
        XCTAssertEqual(formatter.detailLines(for: todo, alerts: nil).first, "当天截止")
        todo.due = nil
        XCTAssertEqual(formatter.detailLines(for: todo, alerts: nil).first, "无截止时间")
    }

    /// 待办可能只是「到点提醒」（如“会话 15:49 重置”），所以截止行不写“前完成”。
    func testTodoDueTextIsNeutral() {
        let due = shanghaiDate(2026, 11, 19, 15, 49)
        XCTAssertEqual(formatter.dueTime(due, hasTime: true), "15:49")
        inLanguage(.english) {
            let english = DateText(timeZone: shanghai)
            // 系统短时间格式里"PM"前的空格不是普通空格，所以用 clock 拼
            XCTAssertEqual(english.dueTime(due, hasTime: true), "Due \(english.clock(due))")
            XCTAssertTrue(english.clock(due).hasPrefix("3:49"))
        }
    }

    private func reminder(_ minutes: [Int], isTodo: Bool = false) -> String? {
        let date = ItemDate(date: shanghaiDate(2026, 11, 19, 15), hasTime: true)
        let item = isTodo ? ExtractedItem(kind: .todo, title: "x", due: date) : ExtractedItem(kind: .event, title: "x", start: date, end: date)
        return DateText(timeZone: shanghai).detailLines(for: item, alerts: AlertPlan(anchor: date.date, minutesBefore: minutes, dates: [])).last
    }

    func testAlertReminderText() {
        XCTAssertEqual(reminder([0]), "开始时提醒")
        XCTAssertEqual(reminder([15]), "提前 15 分钟提醒")
        XCTAssertEqual(reminder([60, 0]), "提前 1 小时、开始时提醒")
        XCTAssertEqual(reminder([1440]), "提前 1 天提醒")
        // 待办在到点提醒
        XCTAssertEqual(reminder([0], isTodo: true), "到点提醒")
        XCTAssertEqual(reminder([1440, 0], isTodo: true), "提前 1 天、到点提醒")
        inLanguage(.english) {
            XCTAssertEqual(reminder([15, 0]), "Alert 15 minutes before, at start")
            XCTAssertEqual(reminder([0], isTodo: true), "Alert at due time")
        }
    }

    func testEffectiveAlarmMinutesFollowsDefaultUnlessEdited() {
        var item = event(shanghaiDate(2026, 11, 19, 15), shanghaiDate(2026, 11, 19, 16, 30))
        // AI 没给提醒 → 跟随设置里的默认值
        XCTAssertEqual(item.effectiveAlarmMinutes(defaults: 15), 15)
        XCTAssertNil(item.effectiveAlarmMinutes(defaults: nil))
        // 编辑器里选具体时间
        item.alarmMinutesBefore = 30
        XCTAssertEqual(item.effectiveAlarmMinutes(defaults: 15), 30)
        // 编辑器里选「不提醒」：覆盖默认值
        item.alarmMinutesBefore = ExtractedItem.alarmNone
        XCTAssertNil(item.effectiveAlarmMinutes(defaults: 15))
    }

    func testTodoDetailLinesShowAlarm() {
        let todo = ExtractedItem(kind: .todo, title: "x", due: ItemDate(date: shanghaiDate(2026, 11, 19, 15), hasTime: true))
        let onTime = AlertPlan(anchor: shanghaiDate(2026, 11, 19, 15), minutesBefore: [0], dates: [])
        XCTAssertEqual(formatter.detailLines(for: todo, alerts: onTime), ["15:00", "到点提醒"])
        XCTAssertEqual(formatter.detailLines(for: todo, alerts: nil), ["15:00"])
        // 只有日期没有时间时，写明当天几点提醒
        let untimed = ExtractedItem(kind: .todo, title: "x", due: ItemDate(date: shanghaiDate(2026, 11, 21), hasTime: false))
        let morning = AlertPlan(anchor: shanghaiDate(2026, 11, 21, 9), minutesBefore: [1440, 0], dates: [])
        XCTAssertEqual(formatter.detailLines(for: untimed, alerts: morning), ["当天截止", "提前 1 天、当天 09:00 提醒"])
    }

    func testInferredWarnings() {
        let item = event(shanghaiDate(2026, 11, 20, 14), shanghaiDate(2026, 11, 20, 15), inferred: ["end"])
        XCTAssertEqual(formatter.warnings(for: item), ["原文未写结束时间，暂按 1 小时"])

        let long = event(shanghaiDate(2026, 11, 20, 14), shanghaiDate(2026, 11, 20, 15, 30), inferred: ["end", "time"])
        XCTAssertEqual(formatter.warnings(for: long), ["原文未写具体时间，暂按 14:00", "原文未写结束时间，暂按 1 个半小时"])

        let todo = ExtractedItem(kind: .todo, title: "x", due: ItemDate(date: shanghaiDate(2026, 11, 21), hasTime: false), inferred: ["due"])
        XCTAssertEqual(formatter.warnings(for: todo), ["原文未写截止时间，暂按当天"])

        let unknown = event(shanghaiDate(2026, 11, 20, 14), shanghaiDate(2026, 11, 20, 15), inferred: ["title"])
        XCTAssertEqual(formatter.warnings(for: unknown), ["部分信息由 AI 推断，请核对"])

        XCTAssertEqual(formatter.warnings(for: event(shanghaiDate(2026, 11, 20, 14), shanghaiDate(2026, 11, 20, 15))), [])
    }

    func testDurationText() {
        XCTAssertEqual(formatter.duration(45 * 60), "45 分钟")
        XCTAssertEqual(formatter.duration(3600), "1 小时")
        XCTAssertEqual(formatter.duration(5400), "1 个半小时")
        XCTAssertEqual(formatter.duration(4500), "1 小时 15 分钟")
    }
}
