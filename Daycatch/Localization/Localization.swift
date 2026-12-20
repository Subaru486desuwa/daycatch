import Foundation
import Synchronization

/// 界面语言。`.system` 跟随系统首选语言（中文环境用中文，其余用英文）
enum AppLanguage: String, CaseIterable, Sendable {
    case system, chinese, english

    var resolved: AppLanguage {
        guard self == .system else { return self }
        return Locale.preferredLanguages.first?.hasPrefix("zh") == true ? .chinese : .english
    }

    /// 日期、时间、星期几用的
    var locale: Locale { Locale(identifier: resolved == .english ? "en_US" : "zh_CN") }
}

enum Localization {
    private static let current = Mutex(AppLanguage.chinese)

    /// 当前界面语言，启动时和改设置时写入。写入时就解析掉 `.system`，读的时候不用反复查系统
    static var language: AppLanguage {
        get { current.withLock { $0 } }
        set {
            let resolved = newValue.resolved
            current.withLock { $0 = resolved }
        }
    }
}

/// 界面文案：中英文并排写在用到的地方，不会漏翻
func L(_ chinese: String, _ english: String) -> String {
    Localization.language == .english ? english : chinese
}

/// 英文的数量：1 item / 2 items
func plural(_ count: Int, _ word: String) -> String { "\(count) \(word)\(count == 1 ? "" : "s")" }
