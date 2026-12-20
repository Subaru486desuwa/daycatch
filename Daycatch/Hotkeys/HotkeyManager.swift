import AppKit
import Carbon.HIToolbox

/// 全局快捷键。两条通道同时工作，都收到时按时间去重，只算一次：
/// 1. Carbon `RegisterEventHotKey`：不需要权限；但 macOS 15 起，只用 ⌥ 或 ⌥⇧ 的组合（正是默认的 ⌥Space、⌥⇧S）可能不再触发
/// 2. `CGEventTap`：有辅助功能权限时启用，收得到上面那些组合，还能吞掉按键，免得在前台应用里打出不间断空格这类字符
@MainActor
final class HotkeyManager {
    var onPress: (HotkeyAction) -> Void = { _ in }
    var shortcuts: [HotkeyAction: Shortcut] = [:] { didSet { registerCarbon() } }
    var isSuspended = false { didSet { registerCarbon() } }
    /// 录制新快捷键：App 里的按键都交给它，原来的快捷键暂停响应；nil = 录完了
    var onRecord: ((NSEvent) -> Void)? {
        didSet {
            recorder.map(NSEvent.removeMonitor)
            recorder = onRecord.flatMap { record in
                NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
                    MainActor.assumeIsolated { record(event) }
                    return nil
                }
            }
            isSuspended = onRecord != nil
        }
    }

    private var recorder: Any?
    private var carbonKeys: [EventHotKeyRef] = []
    private var tap: CFMachPort?
    private var tapSource: CFRunLoopSource?
    private var lastPressed: [HotkeyAction: Date] = [:]

    init() {
        installCarbonHandler()
        updateTap()
        // 用户可能在运行中才给辅助功能权限，也可能收回，隔几秒看一次
        Timer.scheduledTimer(withTimeInterval: 3, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateTap() }
        }
    }

    private func press(_ action: HotkeyAction) {
        let now = Date()
        if isSuspended || now.timeIntervalSince(lastPressed[action] ?? .distantPast) < 0.35 { return }
        lastPressed[action] = now
        onPress(action)
    }

    // MARK: - Carbon

    private func installCarbonHandler() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetEventDispatcherTarget(), { _, event, manager in
            var key = EventHotKeyID()
            let status = GetEventParameter(
                event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID), nil, MemoryLayout<EventHotKeyID>.size, nil, &key)
            guard status == noErr, let manager else { return status }
            let index = Int(key.id)
            MainActor.assumeIsolated { Unmanaged<HotkeyManager>.fromOpaque(manager).takeUnretainedValue().press(HotkeyAction.allCases[index]) }
            return noErr
        }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), nil)
    }

    private func registerCarbon() {
        carbonKeys.forEach { UnregisterEventHotKey($0) }
        carbonKeys = []
        for (index, action) in HotkeyAction.allCases.enumerated() where !isSuspended {
            guard let shortcut = shortcuts[action] else { continue }
            var key: EventHotKeyRef?
            let id = EventHotKeyID(signature: 0x4443_5448, id: UInt32(index)) // "DCTH"
            RegisterEventHotKey(UInt32(shortcut.keyCode), shortcut.carbonModifiers, id, GetEventDispatcherTarget(), 0, &key)
            if let key { carbonKeys.append(key) }
        }
    }

    // MARK: - Event tap

    private func updateTap() {
        guard AXIsProcessTrusted() != (tap != nil) else { return }
        if let tap {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), tapSource, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: false)
            (self.tap, tapSource) = (nil, nil)
            return
        }
        let callback: CGEventTapCallBack = { _, type, event, manager in
            let isOurs = MainActor.assumeIsolated {
                manager.map { Unmanaged<HotkeyManager>.fromOpaque($0).takeUnretainedValue().handle(type, event) } ?? false
            }
            return isOurs ? nil : Unmanaged.passUnretained(event)
        }
        tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: 1 << CGEventType.keyDown.rawValue, callback: callback, userInfo: Unmanaged.passUnretained(self).toOpaque())
        guard let tap else { return }
        tapSource = CFMachPortCreateRunLoopSource(nil, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), tapSource, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    /// 返回 true 表示吞掉这次按键
    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        // 系统嫌慢时会停掉，要重新打开
        if let tap, type == .tapDisabledByTimeout || type == .tapDisabledByUserInput { CGEvent.tapEnable(tap: tap, enable: true) }
        guard type == .keyDown, !isSuspended else { return false }
        let shortcut = Shortcut(keyCode: UInt16(event.getIntegerValueField(.keyboardEventKeycode)), flags: .init(rawValue: UInt(event.flags.rawValue)))
        guard let action = shortcuts.first(where: { $0.value == shortcut })?.key else { return false }
        // 按住不放会重复发来，只算一次，但也要吞掉
        if event.getIntegerValueField(.keyboardEventAutorepeat) == 0 { press(action) }
        return true
    }
}
