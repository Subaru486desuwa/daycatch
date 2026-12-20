import Foundation
import Observation

/// 把接下来 30 天的提醒同步到自己的服务器，由那边的 AstrBot 插件（server/）到点发到 QQ。
/// 同步过去以后，Mac 睡着或者 Daycatch 没开时也照样会发
@MainActor
@Observable
final class QQSync {
    /// 没填服务器 / 接下来共有几条 / 怎么了
    enum Status: Equatable { case off, ready(Int), problem(String) }

    private(set) var status = Status.off
    private(set) var isTesting = false
    private(set) var isSyncing = false
    /// 一直有问题时提醒一次：QQ 收不到消息，不说很难发现
    @ObservationIgnored var onProblem: (String) -> Void = { _ in }

    private let calendar: CalendarStore
    private let settings: SettingsStore
    private var pending: (date: Date, task: Task<Void, Never>)?
    private var running: Task<QQPluginState?, Never>?
    /// 上次同步到了哪台、同步了什么；没变就不用再连一次
    private var synced: (server: QQServer, alerts: [QQAlert])?
    /// 就算没变，到这时候也再连一次，看看那边还正不正常
    private var nextCheck = Date.distantPast
    private var problemSince: Date?
    private var hasWarned = false
    private var testAlert: QQAlert?

    private static let window: TimeInterval = 30 * 24 * 3600
    /// 刚过点的也要带上，插件可能还没来得及发。和 main.py 里的 LATE 一致
    private static let late: TimeInterval = 15 * 60
    /// 系统偶尔会漏掉「日历变了」的通知，所以隔几分钟自己再读一遍
    private static let readInterval: TimeInterval = 5 * 60
    private static let checkInterval: TimeInterval = 30 * 60
    private static let retryInterval: TimeInterval = 60
    private static let patience: TimeInterval = 10 * 60

    init(calendar: CalendarStore, settings: SettingsStore) {
        self.calendar = calendar
        self.settings = settings
    }

    /// 几秒后同步，连着变化好几次只同步一次。已经排了更早的就不动
    func syncSoon(within delay: TimeInterval = 3) {
        let date = Date() + delay
        if let pending, pending.date <= date { return }
        pending?.task.cancel()
        pending = (date, Task { [weak self] in
            try? await Task.sleep(for: .seconds(delay))
            guard !Task.isCancelled, let self else { return }
            self.pending = nil
            await self.sync()
        })
    }

    /// 同步一次，返回插件的状态；nil = 没连上，或者插件没在运行。一次只跑一个，后来的排队
    @discardableResult
    func sync(force: Bool = false) async -> QQPluginState? {
        let previous = running
        let task = Task {
            _ = await previous?.value
            isSyncing = true
            defer { isSyncing = false }
            return await syncOnce(force: force)
        }
        running = task
        return await task.value
    }

    /// 发一条测试消息，插件说发出去了才算成功
    func sendTest() async {
        guard !isTesting else { return }
        let alert = QQAlert(at: Date(), text: L("测试消息：Daycatch 的提醒会发到这里。", "Test message: Daycatch alerts will arrive here."))
        (isTesting, testAlert) = (true, alert)
        defer { (isTesting, testAlert) = (false, nil) }
        // 插件每五秒看一次
        for _ in 0..<6 {
            guard let state = await sync(force: true), state.to != nil, !state.sent.contains(alert.key) else { return }
            try? await Task.sleep(for: .seconds(3))
        }
        if case .ready = status { status = .problem(L("测试消息还没有发出去，过一会儿再试。", "The test message hasn’t been sent yet. Try again in a moment.")) }
    }

    private func syncOnce(force: Bool) async -> QQPluginState? {
        let server = QQServer(settings.qqServer)
        var state: QQPluginState?, problem: String?, count = 0
        do {
            // 换了一台或者清空了：原来那台上的也清掉，不然还会接着发
            if let old = synced?.server, old != server {
                // 换新的时候，旧的连不上就算了；清空时要清到成功为止
                do { _ = try await Self.push([], to: old) } catch where server != nil {}
                synced = nil
            }
            if let server {
                let now = Date(), alerts = try await calendar.alerts(from: now - Self.late, to: now + Self.window)
                if !force, let synced, synced.alerts == alerts, now < nextCheck {
                    scheduleNext()
                    return nil
                }
                state = try await Self.push(alerts + [testAlert].compactMap(\.self), to: server)
                synced = (server, alerts)
                count = alerts.count
                if state == nil {
                    problem = L("服务器上的插件没有在运行。", "The plugin isn’t running on the server.")
                } else if state?.to == nil {
                    problem = L("还差一步：在 QQ 里给机器人发「绑定提醒」。", "One step left: send “绑定提醒” to the bot in QQ.")
                } else {
                    problem = state?.error.map { L("上一条没有发出去：\($0)", "The last alert wasn’t sent: \($0)") }
                }
            } else if settings.qqServer.isEmpty {
                (status, problemSince) = (.off, nil)
                return nil
            } else {
                problem = L("服务器要写成「主机:文件夹」。", "Write the server as host:folder.")
            }
        } catch {
            problem = L("没有同步成功：\(error.localizedDescription)", "Couldn’t sync: \(error.localizedDescription)")
        }
        nextCheck = Date() + (problem == nil ? Self.checkInterval : Self.retryInterval)
        scheduleNext()
        guard let problem else {
            (status, problemSince, hasWarned) = (.ready(count), nil, false)
            return state
        }
        status = .problem(problem)
        let since = problemSince ?? Date()
        problemSince = since
        // 刚断网、刚开始设置时都会有问题，等一会儿再说
        if !hasWarned, Date().timeIntervalSince(since) >= Self.patience {
            hasWarned = true
            onProblem(problem)
        }
        return state
    }

    private func scheduleNext() { syncSoon(within: max(1, min(Self.readInterval, nextCheck.timeIntervalSinceNow))) }

    /// 换掉服务器上的提醒，取回插件的状态。用系统的 ssh，主机别名和密钥都按用户自己的配置；要问密码的直接算失败
    private nonisolated static func push(_ alerts: [QQAlert], to server: QQServer) async throws -> QQPluginState? {
        let input = try JSONEncoder().encode(["alerts": alerts])
        return try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .utility).async {
                continuation.resume(with: Result {
                    // 从文件读而不是写进管道：ssh 提前退出时，写管道会让整个 App 跟着退出
                    let file = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
                    try input.write(to: file)
                    defer { try? FileManager.default.removeItem(at: file) }

                    let ssh = Process(), output = Pipe(), errors = Pipe()
                    ssh.executableURL = URL(filePath: "/usr/bin/ssh")
                    ssh.arguments = ["-T", "-o", "BatchMode=yes", "-o", "ConnectTimeout=10", "-o", "ServerAliveInterval=5", "--", server.host, server.command(byteCount: input.count)]
                    ssh.standardInput = try FileHandle(forReadingFrom: file)
                    ssh.standardOutput = output
                    ssh.standardError = errors
                    try ssh.run()
                    let text = String(decoding: output.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                    let message = String(decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                    ssh.waitUntilExit()
                    guard ssh.terminationStatus == 0 else {
                        throw Failure(message.split(whereSeparator: \.isNewline).last.map(String.init) ?? "ssh exit \(ssh.terminationStatus)")
                    }
                    return QQPluginState(output: text)
                })
            }
        }
    }
}
