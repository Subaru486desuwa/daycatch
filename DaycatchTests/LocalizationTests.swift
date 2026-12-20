import XCTest

final class LocalizationTests: XCTestCase {
    func testSystemLanguageResolvesToSupportedLanguage() {
        XCTAssertNotEqual(AppLanguage.system.resolved, .system)
        XCTAssertEqual(AppLanguage.chinese.resolved, .chinese)
        XCTAssertEqual(AppLanguage.english.resolved, .english)
        XCTAssertTrue(AppLanguage.english.locale.identifier.hasPrefix("en"))
        XCTAssertTrue(AppLanguage.chinese.locale.identifier.hasPrefix("zh"))
    }

    func testEnglishStringsUseNaturalPlurals() {
        XCTAssertEqual([0, 1, 3].map { plural($0, "item") }, ["0 items", "1 item", "3 items"])
        inLanguage(.english) {
            let text = DateText(timeZone: shanghai)
            XCTAssertEqual(text.duration(90 * 60), "1.5 hours")
            XCTAssertEqual(text.duration(75 * 60), "1 hour 15 minutes")
            XCTAssertEqual(DateText.lead(1440), "1 day before")
            XCTAssertEqual(DateText.lead(120), "2 hours before")
        }
    }

    func testChineseStringsKeepExistingWording() {
        XCTAssertEqual([0, 5, 60, 1440, 2880].map(DateText.lead), ["开始时", "提前 5 分钟", "提前 1 小时", "提前 1 天", "提前 2 天"])
    }

    func testEnglishDateFormatting() {
        let text = inLanguage(.english) { DateText(timeZone: shanghai) }
        let start = shanghaiDate(2026, 11, 19, 15)
        let end = shanghaiDate(2026, 11, 19, 16, 30)
        XCTAssertEqual(text.month(start), "Nov")
        XCTAssertEqual(text.weekday(start), "Thu")
        XCTAssertEqual(text.monthDay(start), "Nov 19")
        XCTAssertEqual(inLanguage(.english) { text.dayTitle(start) }, "Thu, Nov 19")
        XCTAssertTrue(text.clock(start).contains("3:00"))
        XCTAssertEqual(text.eventTime(start: start, end: end, isAllDay: false).filter { $0 == "–" }.count, 1)
        XCTAssertEqual(inLanguage(.english) { text.eventTime(start: start, end: start, isAllDay: true) }, "All day")
    }

    func testChineseDateFormattingMatchesDesign() {
        let text = DateText(timeZone: shanghai)
        XCTAssertEqual(text.dayTitle(shanghaiDate(2026, 11, 17, 17, 43)), "11月17日 周二")
        XCTAssertEqual(text.monthDay(shanghaiDate(2026, 11, 20)), "11月20日")
        XCTAssertEqual(text.clock(shanghaiDate(2026, 11, 19, 15)), "15:00")
        XCTAssertEqual(
            text.eventTime(start: shanghaiDate(2026, 11, 28), end: shanghaiDate(2026, 11, 29), isAllDay: true),
            "全天 · 至 11月29日"
        )
    }

    /// 回答里要写明查的是哪段时间，AI 理解错了才看得出来
    func testQueryRangeText() {
        let chinese = DateText(timeZone: shanghai)
        func day(_ year: Int, _ month: Int, _ day: Int) -> ItemDate { ItemDate(date: shanghaiDate(year, month, day), hasTime: false) }
        func time(_ day: Int, _ hour: Int) -> ItemDate { ItemDate(date: shanghaiDate(2026, 11, day, hour), hasTime: true) }
        func text(_ from: ItemDate?, _ to: ItemDate?) -> String { chinese.range(from: from, to: to, now: referenceNow) }

        XCTAssertEqual(text(nil, nil), "从现在起")
        XCTAssertEqual(text(nil, day(2026, 11, 24)), "现在 – 11月24日 周二")
        XCTAssertEqual(text(day(2026, 11, 18), nil), "11月18日 周三起")
        XCTAssertEqual(text(day(2026, 11, 18), day(2026, 11, 18)), "11月18日 周三")
        XCTAssertEqual(text(day(2026, 11, 18), day(2026, 11, 20)), "11月18日 周三 – 11月20日 周五")
        XCTAssertEqual(text(time(18, 12), time(18, 18)), "11月18日 周三 12:00 – 18:00")
        XCTAssertEqual(text(time(18, 12), time(19, 9)), "11月18日 周三 12:00 – 11月19日 周四 09:00")
        XCTAssertEqual(text(day(2025, 12, 1), day(2025, 12, 1)), "2025年12月1日 周一")

        inLanguage(.english) {
            let english = DateText(timeZone: shanghai)
            XCTAssertEqual(english.range(from: nil, to: nil, now: referenceNow), "From now on")
            XCTAssertEqual(english.range(from: nil, to: day(2026, 11, 24), now: referenceNow), "Now – Tue, Nov 24")
            XCTAssertEqual(english.range(from: day(2026, 11, 18), to: nil, now: referenceNow), "From Wed, Nov 18")
            XCTAssertEqual(english.range(from: day(2025, 12, 1), to: day(2025, 12, 1), now: referenceNow), "Mon, Dec 1, 2025")
        }
    }

    func testCountdownStrings() {
        func texts() -> [String] { [-2, -1, 0, 1, 2, 3, 6].map(DateText(timeZone: shanghai).countdown) }
        XCTAssertEqual(texts(), ["已过期 2 天", "已过期 1 天", "今天", "明天", "后天", "还有 3 天", "还有 6 天"])
        XCTAssertEqual(inLanguage(.english, texts), ["2 days overdue", "1 day overdue", "Today", "Tomorrow", "In 2 days", "In 3 days", "In 6 days"])
    }

    func testDaysBetweenCountsCalendarDays() {
        let text = DateText(timeZone: shanghai)
        XCTAssertEqual(text.daysBetween(shanghaiDate(2026, 11, 17, 23, 30), shanghaiDate(2026, 11, 18, 0, 30)), 1)
        XCTAssertEqual(text.daysBetween(shanghaiDate(2026, 11, 17, 0, 30), shanghaiDate(2026, 11, 17, 23, 30)), 0)
        XCTAssertEqual(text.daysBetween(shanghaiDate(2026, 11, 17), shanghaiDate(2026, 11, 16)), -1)
        XCTAssertEqual(text.daysBetween(shanghaiDate(2026, 11, 17), shanghaiDate(2026, 12, 17)), 30)
    }

    func testItemFormatterFollowsLanguage() {
        let item = ExtractedItem(
            kind: .event, title: "Q4 review",
            start: ItemDate(date: shanghaiDate(2026, 11, 19, 15), hasTime: true),
            end: ItemDate(date: shanghaiDate(2026, 11, 19, 16, 30), hasTime: true),
            location: "3F", inferred: ["end"]
        )
        let alerts = AlertPlan(anchor: shanghaiDate(2026, 11, 19, 15), minutesBefore: [15], dates: [])
        func texts() -> (lines: [String], warnings: [String]) {
            let text = DateText(timeZone: shanghai)
            return (text.detailLines(for: item, alerts: alerts), text.warnings(for: item))
        }
        let (englishLines, englishWarnings) = inLanguage(.english, texts)
        XCTAssertEqual(englishLines.count, 2)
        XCTAssertTrue(englishLines[0].contains("3:00"))
        XCTAssertTrue(englishLines[0].contains("4:30"))
        XCTAssertTrue(englishLines[0].hasSuffix(" · 3F"))
        XCTAssertEqual(englishLines[1], "Alert 15 minutes before")
        XCTAssertEqual(englishWarnings, ["No end time in the text — using 1.5 hours"])

        XCTAssertEqual(texts().lines, ["15:00 – 16:30 · 3F", "提前 15 分钟提醒"])
        XCTAssertEqual(texts().warnings, ["原文未写结束时间，暂按 1 个半小时"])
    }

    func testEnglishPromptSwitchesLanguage() {
        let message = inLanguage(.english) { ExtractionPrompt.userMessage(text: "sync tomorrow", now: referenceNow, timeZone: shanghai) }
        XCTAssertTrue(message.contains("Current time: 2026-11-17T17:43:00+08:00 (Tuesday)"))
        XCTAssertTrue(message.contains("- 2026-11-18 Wednesday (tomorrow)"))
        XCTAssertTrue(message.contains("<text>\nsync tomorrow\n</text>"))
        let system = inLanguage(.english) { ExtractionPrompt.system() }
        XCTAssertTrue(system.contains("You are Daycatch"))
        XCTAssertFalse(system.contains("日程"))
        XCTAssertTrue(ExtractionPrompt.system().contains("日程提取引擎"))
    }

    func testCurrentLanguageDrivesGlobalStrings() {
        func texts() -> [String] { [L("撤销", "Undo"), AIError.unauthorized.notice.title, HotkeyAction.screenshot.title, ProviderKind.qwen.displayName] }
        XCTAssertEqual(inLanguage(.english, texts), ["Undo", "Invalid API key", "Capture screenshot", "Qwen"])
        XCTAssertEqual(texts(), ["撤销", "API Key 无效", "截图识别", "通义千问"])
    }
}
