import AppKit

/// 菜单栏图标：左键打开日程面板，右键（或按住 ⌃ 点）是菜单
@MainActor
final class StatusItem: NSObject {
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    var onClick = {}
    var onSettings = {}
    var isHighlighted = false { didSet { item.button?.highlight(isHighlighted) } }

    override init() {
        super.init()
        // 资源缺失时用系统的日历符号，保证菜单栏里有可点的图标。NSImage(named:) 返回的是缓存的那一份，复制了再改
        let image = NSImage(named: "MenuBarIcon")?.copy() as? NSImage ?? NSImage(systemSymbolName: "calendar", accessibilityDescription: nil)
        image?.size = NSSize(width: 18, height: 18)
        image?.isTemplate = true
        image?.accessibilityDescription = "Daycatch"
        item.button?.image = image
        item.button?.target = self
        item.button?.action = #selector(click)
        item.button?.sendAction(on: [.leftMouseUp, .rightMouseUp])
        updateText()
    }

    func updateText() { item.button?.toolTip = L("Daycatch · 日程与待办", "Daycatch · Events and todos") }

    /// 在屏幕上的位置；还没在菜单栏里就位时是 nil
    var frame: NSRect? {
        guard let button = item.button, let window = button.window, let screen = window.screen else { return nil }
        let frame = window.convertToScreen(button.convert(button.bounds, to: nil))
        return frame.width > 0 && frame.minY >= screen.visibleFrame.maxY - 1 ? frame : nil
    }

    @objc private func click() {
        guard let event = NSApp.currentEvent, event.type == .rightMouseUp || event.modifierFlags.contains(.control) else { return onClick() }
        let menu = NSMenu()
        menu.addItem(withTitle: L("设置", "Settings") + "…", action: #selector(openSettings), keyEquivalent: ",").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: L("退出 Daycatch", "Quit Daycatch"), action: #selector(NSApplication.terminate), keyEquivalent: "q")
        item.menu = menu
        item.button?.performClick(nil)
        item.menu = nil
    }

    @objc private func openSettings() { onSettings() }
}
