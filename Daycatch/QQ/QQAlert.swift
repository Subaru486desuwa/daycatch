import Foundation

/// 要发到 QQ 的一条提醒。只带标题和时间，地点和备注不发出去
struct QQAlert: Codable, Hashable, Sendable {
    /// 什么时候发，Unix 秒
    var at: Int
    var text: String

    init(at date: Date, text: String) {
        at = Int(date.timeIntervalSince1970)
        self.text = text
    }

    /// "Q4 复盘会\n11月19日 周四 · 15:00 – 16:30"
    init(_ entry: AgendaEntry, at date: Date, dateText: DateText = DateText()) {
        let time = entry.date.map { start in
            let clock = entry.kind == .event
                ? dateText.eventTime(start: start, end: entry.end, isAllDay: entry.isAllDay) : dateText.dueTime(start, hasTime: entry.hasTime)
            return "\n\(dateText.dayTitle(start)) · \(clock)"
        }
        self.init(at: date, text: entry.title + (time ?? ""))
    }

    /// 插件记「发过了」用的写法，要和 server/astrbot_plugin_daycatch/main.py 一致
    var key: String { "\(at) \(text)" }
}

/// 设置里填的服务器：「主机:文件夹」，和 scp 的写法一样
struct QQServer: Equatable, Sendable {
    var host: String
    var folder: String

    init?(_ text: String) {
        let parts = text.trimmed.split(separator: ":", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return nil }
        host = parts[0]
        // 登录以后本来就在主目录；放进引号的「~」不会展开
        folder = parts[1].hasPrefix("~/") ? String(parts[1].dropFirst(2)) : parts[1]
    }

    /// 在服务器上运行：从标准输入收下提醒，再打印那边的时间和插件写的状态。
    /// 先核对长度再换上去，传到一半断了，留着的还是上一份
    func command(byteCount: Int) -> String {
        let folder = "'" + folder.replacingOccurrences(of: "'", with: "'\\''") + "'"
        return "cd \(folder) && cat > alerts.tmp && [ $(wc -c < alerts.tmp) -eq \(byteCount) ] && mv alerts.tmp alerts.json"
            + " && date +%s && if [ -f state.json ]; then cat state.json; fi"
    }
}

/// 插件写在服务器上的状态
struct QQPluginState: Decodable, Equatable, Sendable {
    /// 绑定的对话，nil = 还没有人绑定
    var to: String?
    /// 发过的提醒
    var sent: [String]
    /// 最近一次没发出去的原因，之后发成功了会清掉
    var error: String?
    /// 插件最近一次还在运行的时间，每分钟更新
    var alive: Int

    /// nil = 插件没装，或者已经停了
    init?(output: String) {
        let parts = output.split(separator: "\n", maxSplits: 1)
        guard parts.count == 2, let now = Int(parts[0]), let state = try? JSONDecoder().decode(Self.self, from: Data(parts[1].utf8)),
              now - state.alive < 180 else { return nil }
        self = state
    }
}
