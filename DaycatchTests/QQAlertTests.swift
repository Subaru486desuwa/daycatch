import XCTest

/// 发到 QQ 的提醒：写什么，怎么送到服务器，怎么看插件的状态
final class QQAlertTests: XCTestCase {
    private let start = shanghaiDate(2026, 11, 19, 15)

    private func entry(_ kind: ItemKind, end: Date? = nil, isAllDay: Bool = false, hasTime: Bool = true) -> AgendaEntry {
        AgendaEntry(
            id: "1", kind: kind, title: "Q4 复盘会", date: start, end: end, isAllDay: isAllDay, hasTime: hasTime,
            location: "3 楼大会议室", calendarTitle: "工作", isOverdue: false
        )
    }

    private func text(_ entry: AgendaEntry, _ language: AppLanguage = .chinese) -> String {
        inLanguage(language) { QQAlert(entry, at: start, dateText: DateText(timeZone: shanghai)).text }
    }

    /// 只有标题和时间，地点不能发出去
    func testTextHasOnlyTitleAndTime() {
        XCTAssertEqual(text(entry(.event, end: shanghaiDate(2026, 11, 19, 16, 30))), "Q4 复盘会\n11月19日 周四 · 15:00 – 16:30")
        XCTAssertEqual(text(entry(.event, end: start, isAllDay: true, hasTime: false)), "Q4 复盘会\n11月19日 周四 · 全天")
        XCTAssertEqual(text(entry(.todo)), "Q4 复盘会\n11月19日 周四 · 15:00")
        XCTAssertEqual(text(entry(.todo, hasTime: false)), "Q4 复盘会\n11月19日 周四 · 当天截止")
        XCTAssertEqual(text(entry(.todo, hasTime: false), .english), "Q4 复盘会\nThu, Nov 19 · Due end of day")
        var undated = entry(.todo, hasTime: false)
        undated.date = nil
        XCTAssertEqual(text(undated), "Q4 复盘会")
    }

    func testServerAddress() {
        XCTAssertEqual(QQServer(" osaka:bot/data/daycatch ")?.host, "osaka")
        XCTAssertEqual(QQServer("me@1.2.3.4:/srv/bot")?.folder, "/srv/bot")
        XCTAssertEqual(QQServer("osaka:~/bot")?.folder, "bot")
        for bad in ["", "osaka", "osaka:", ":bot"] { XCTAssertNil(QQServer(bad), bad) }
    }

    /// 真的运行一遍那条命令，只是不经过 SSH。文件夹名里有空格和引号也要能用
    func testCommandReplacesAlertsOnlyWhenComplete() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        let folder = root.appendingPathComponent("it's a bot")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let file = folder.appendingPathComponent("alerts.json")
        let server = try XCTUnwrap(QQServer("osaka:it's a bot"))

        func run(_ input: String, byteCount: Int) throws -> String? {
            let process = Process(), stdin = Pipe(), stdout = Pipe()
            process.executableURL = URL(fileURLWithPath: "/bin/sh")
            process.arguments = ["-c", server.command(byteCount: byteCount)]
            process.currentDirectoryURL = root
            process.standardInput = stdin
            process.standardOutput = stdout
            try process.run()
            stdin.fileHandleForWriting.write(Data(input.utf8))
            try stdin.fileHandleForWriting.close()
            let output = String(decoding: stdout.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
            process.waitUntilExit()
            return process.terminationStatus == 0 ? output : nil
        }

        let first = try XCTUnwrap(try run("第一份", byteCount: 9))
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "第一份")
        XCTAssertNil(QQPluginState(output: first), "插件还没装")

        XCTAssertNil(try run("传到一", byteCount: 12))
        XCTAssertEqual(try String(contentsOf: file, encoding: .utf8), "第一份")

        let state = #"{"to": "bot:FriendMessage:1", "sent": ["100 组会"], "error": null, "alive": \#(Int(Date().timeIntervalSince1970))}"#
        try state.write(to: folder.appendingPathComponent("state.json"), atomically: true, encoding: .utf8)
        let second = try XCTUnwrap(try run("", byteCount: 0))
        XCTAssertEqual(QQPluginState(output: second)?.sent, ["100 组会"])
    }

    func testPluginState() {
        func state(alive: Int) -> QQPluginState? {
            QQPluginState(output: "1000\n{\"to\": null, \"sent\": [], \"error\": \"url 未报备\", \"alive\": \(alive)}")
        }
        XCTAssertEqual(state(alive: 940)?.error, "url 未报备")
        XCTAssertNil(state(alive: 940)?.to)
        XCTAssertNil(state(alive: 700), "几分钟没动静，就是停了")
        XCTAssertNil(QQPluginState(output: "1000\n"))
        XCTAssertNil(QQPluginState(output: ""))
    }

    /// 插件用「时间 文字」记哪些发过了
    func testKeyMatchesPlugin() {
        XCTAssertEqual(QQAlert(at: Date(timeIntervalSince1970: 100), text: "组会\n15:00").key, "100 组会\n15:00")
    }
}
