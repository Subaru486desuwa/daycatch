import AppKit
import Carbon.HIToolbox

/// 读取前台应用里选中的文字
@MainActor
enum SelectionReader {
    /// 先用辅助功能接口读，不动剪贴板；很多 Electron 和自绘控件不支持，再模拟 ⌘C 从剪贴板取
    static func read() async -> String? {
        if let text = readDirectly(), !text.trimmed.isEmpty { return text }
        guard let text = await readByCopying(), !text.trimmed.isEmpty else { return nil }
        return text
    }

    private static func readDirectly() -> String? {
        let system = AXUIElementCreateSystemWide()
        AXUIElementSetMessagingTimeout(system, 0.5)
        var focused: CFTypeRef?, selected: CFTypeRef?
        guard AXUIElementCopyAttributeValue(system, kAXFocusedUIElementAttribute as CFString, &focused) == .success,
              let focused, CFGetTypeID(focused) == AXUIElementGetTypeID() else { return nil }
        AXUIElementCopyAttributeValue(focused as! AXUIElement, kAXSelectedTextAttribute as CFString, &selected)
        return selected as? String
    }

    private static func readByCopying() async -> String? {
        let pasteboard = NSPasteboard.general, before = pasteboard.changeCount
        let saved = (pasteboard.pasteboardItems ?? []).map { old in
            let item = NSPasteboardItem()
            for type in old.types { if let data = old.data(forType: type) { item.setData(data, forType: type) } }
            return item
        }
        // 等用户松开快捷键里的修饰键，免得目标应用收到 ⌥⌘C
        await wait(for: 25) { CGEventSource.flagsState(.combinedSessionState).isDisjoint(with: [.maskAlternate, .maskShift, .maskControl, .maskCommand]) }
        let source = CGEventSource(stateID: .combinedSessionState)
        for isDown in [true, false] {
            let event = CGEvent(keyboardEventSource: source, virtualKey: CGKeyCode(kVK_ANSI_C), keyDown: isDown)
            event?.flags = .maskCommand
            event?.post(tap: .cghidEventTap)
        }
        guard await wait(for: 30, until: { pasteboard.changeCount != before }) else { return nil }
        // 有些应用会分多次写剪贴板，稍等片刻再读
        try? await Task.sleep(for: .milliseconds(30))
        let text = isCopyWithoutSelection(pasteboard) ? nil : pasteboard.string(forType: .string)
        pasteboard.clearContents()
        if !saved.isEmpty { pasteboard.writeObjects(saved) }
        return text
    }

    /// 每 20 毫秒看一次，最多看这么多次
    @discardableResult
    private static func wait(for times: Int, until isDone: () -> Bool) async -> Bool {
        for _ in 0..<times {
            if isDone() { return true }
            try? await Task.sleep(for: .milliseconds(20))
        }
        return isDone()
    }

    /// VS Code 没选中时按 ⌘C 会复制光标所在的整行，并在剪贴板里注明
    static func isCopyWithoutSelection(_ pasteboard: NSPasteboard) -> Bool {
        let mark = "\"isFromEmptySelection\":true".data(using: .utf16LittleEndian)!
        return pasteboard.data(forType: .init("org.chromium.web-custom-data"))?.range(of: mark) != nil
    }
}
