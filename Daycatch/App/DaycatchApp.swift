import AppKit
import ServiceManagement

@main
@MainActor
final class DaycatchApp: NSObject, NSApplicationDelegate {
    private var controller: AppController?

    static func main() {
        let app = NSApplication.shared, delegate = DaycatchApp()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let controller = AppController()
        self.controller = controller
        NSApp.mainMenu = Self.menu()
        // 第一次从「应用程序」里打开时就登记开机启动。只做一次，用户之后关掉的话不再打开
        if !controller.settings.hasSetLaunchAtLogin, Bundle.main.bundlePath.hasPrefix("/Applications/") {
            controller.settings.hasSetLaunchAtLogin = true
            try? SMAppService.mainApp.register()
        }
    }

    func applicationWillTerminate(_ notification: Notification) { controller?.finishBeforeQuit() }

    /// 已经开着时又打开一次（例如在访达里双击）：显示设置
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        controller?.openSettings()
        return false
    }

    /// 菜单栏应用不显示主菜单，但 ⌘V ⌘C 这些键要靠里面的菜单项才会转给输入框；没有它，设置和输入框里都没法粘贴
    private static func menu() -> NSMenu {
        let menu = NSMenu(), item = menu.addItem(withTitle: "Daycatch", action: nil, keyEquivalent: ""), items = NSMenu()
        for (action, key) in [("performClose", "w"), ("terminate", "q"), ("undo", "z"), ("redo", "Z"), ("cut", "x"), ("copy", "c"), ("paste", "v"), ("selectAll", "a")] {
            items.addItem(withTitle: action, action: Selector("\(action):"), keyEquivalent: key)
        }
        item.submenu = items
        return menu
    }
}
