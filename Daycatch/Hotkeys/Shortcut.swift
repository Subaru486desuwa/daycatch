import AppKit
import Carbon.HIToolbox

/// 全局快捷键（虚拟键码 + 修饰键）
struct Shortcut: Hashable, Codable, Sendable {
    struct Modifiers: OptionSet, Hashable, Codable, Sendable {
        let rawValue: Int
        static let control = Self(rawValue: 1), option = Self(rawValue: 2), shift = Self(rawValue: 4), command = Self(rawValue: 8)
    }

    var keyCode: UInt16
    var modifiers: Modifiers

    private typealias Row = (modifier: Modifiers, symbol: String, cocoa: NSEvent.ModifierFlags, carbon: Int)
    /// 各处对修饰键的叫法，按显示的顺序
    private static let rows: [Row] = [
        (.control, "⌃", .control, controlKey), (.option, "⌥", .option, optionKey),
        (.shift, "⇧", .shift, shiftKey), (.command, "⌘", .command, cmdKey),
    ]
    private var rows: [Row] { Self.rows.filter { modifiers.contains($0.modifier) } }

    init(keyCode: Int, modifiers: Modifiers) {
        self.keyCode = UInt16(keyCode)
        self.modifiers = modifiers
    }

    init(keyCode: UInt16, flags: NSEvent.ModifierFlags) {
        self.keyCode = keyCode
        modifiers = Modifiers(Self.rows.filter { flags.contains($0.cocoa) }.map(\.modifier))
    }

    /// 至少包含 ⌃ ⌥ ⌘ 之一才行（只有 ⇧ 会和正常打字冲突）
    var isValidGlobalShortcut: Bool { !modifiers.isDisjoint(with: [.control, .option, .command]) }

    var carbonModifiers: UInt32 { UInt32(rows.reduce(0) { $0 | $1.carbon }) }

    /// 设置里的写法："⌥ ⇧ S"
    var spacedDisplay: String { (rows.map(\.symbol) + [keyName]).joined(separator: " ") }
    /// 提示里的写法："⌥⇧S"
    var compactDisplay: String { rows.map(\.symbol).joined() + keyName }

    private var keyName: String {
        // 字母、数字和符号键的键码从 0 排到 50，空着的不是打字用的键
        let typing = "ASDFHGZXCV\u{0}BQWERYT123465=97-80]OU[IP\u{0}LJ'K;\\,/NM.\u{0}\u{0}`".map(String.init)
        let others: [Int: String] = [
            kVK_Space: "Space", kVK_Return: "↩", kVK_Tab: "⇥", kVK_Delete: "⌫", kVK_ForwardDelete: "⌦", kVK_Escape: "esc",
            kVK_LeftArrow: "←", kVK_RightArrow: "→", kVK_UpArrow: "↑", kVK_DownArrow: "↓",
            kVK_Home: "↖", kVK_End: "↘", kVK_PageUp: "⇞", kVK_PageDown: "⇟",
            kVK_F1: "F1", kVK_F2: "F2", kVK_F3: "F3", kVK_F4: "F4", kVK_F5: "F5", kVK_F6: "F6",
            kVK_F7: "F7", kVK_F8: "F8", kVK_F9: "F9", kVK_F10: "F10", kVK_F11: "F11", kVK_F12: "F12",
        ]
        let code = Int(keyCode)
        return others[code] ?? (typing.indices.contains(code) && typing[code] != "\u{0}" ? typing[code] : "Key\(code)")
    }
}

enum HotkeyAction: String, CaseIterable, Sendable {
    case selection, screenshot, manual, voice

    var title: String {
        switch self {
        case .selection: L("识别选中文字", "Capture selection")
        case .screenshot: L("截图识别", "Capture screenshot")
        case .manual: L("打开输入框", "Open input field")
        case .voice: L("语音输入", "Voice input")
        }
    }

    var defaultShortcut: Shortcut {
        switch self {
        case .selection: Shortcut(keyCode: kVK_Space, modifiers: .option)
        case .screenshot: Shortcut(keyCode: kVK_ANSI_S, modifiers: [.option, .shift])
        case .manual: Shortcut(keyCode: kVK_Space, modifiers: [.option, .shift])
        case .voice: Shortcut(keyCode: kVK_ANSI_V, modifiers: [.control, .option])
        }
    }
}
