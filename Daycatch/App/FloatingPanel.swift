import SwiftUI

/// 无边框的浮动面板，大小跟着内容变，左上角不动。
/// `.nonactivatingPanel` 让它能接收键盘，而前台应用（微信、钉钉…）保持激活，菜单栏也不会切换成 Daycatch
final class FloatingPanel: NSPanel {
    enum Key { case escape, enter, commandEnter, commandE, commandPeriod }

    /// 返回 true 表示处理了这个键；nil = 整个面板不接收键盘
    private let onKey: ((Key) -> Bool)?
    /// 左上角在屏幕上的位置
    private var topLeft = NSPoint.zero
    private var size = NSSize.zero

    init(_ content: some View, onKey: ((Key) -> Bool)? = nil) {
        self.onKey = onKey
        super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        level = .floating
        backgroundColor = .clear
        isOpaque = false
        hidesOnDeactivate = false
        isReleasedWhenClosed = false
        animationBehavior = .utilityWindow
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        appearance = NSAppearance(named: .aqua)
        let view = NSHostingView(rootView: content
            .background(.white).clipShape(.rect(cornerRadius: 16, style: .continuous)).fixedSize()
            .onGeometryChange(for: CGSize.self, of: \.size) { [weak self] size in
                self?.size = size
                self?.updateFrame()
            })
        view.sizingOptions = []
        contentView = view
    }

    override var canBecomeKey: Bool { onKey != nil }
    /// 位置自己算，不让 AppKit 再挪
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    func show(at topLeft: NSPoint) {
        size = contentView?.fittingSize ?? size
        move(to: topLeft)
        onKey == nil ? orderFrontRegardless() : makeKeyAndOrderFront(nil)
    }

    func move(to topLeft: NSPoint) {
        self.topLeft = topLeft
        updateFrame()
    }

    private func updateFrame() {
        guard size.width > 0, size.height > 0 else { return }
        var origin = NSPoint(x: topLeft.x, y: topLeft.y - size.height)
        // 放不下就挪回屏幕里
        if let screen = NSScreen.screens.first(where: { $0.frame.insetBy(dx: -1, dy: -1).contains(topLeft) }) ?? .main {
            let visible = screen.visibleFrame.insetBy(dx: 8, dy: 8)
            origin.x = min(max(origin.x, visible.minX), visible.maxX - size.width)
            origin.y = min(max(origin.y, visible.minY), visible.maxY - size.height)
        }
        setFrame(NSRect(origin: origin, size: size), display: true)
        invalidateShadow()
    }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, let key = key(for: event), onKey?(key) == true { return }
        super.sendEvent(event)
    }

    private func key(for event: NSEvent) -> Key? {
        let flags = event.modifierFlags.intersection([.command, .option, .control, .shift]), isEnter = [36, 76].contains(event.keyCode)
        switch (event.keyCode, flags) {
        case (53, []): return .escape
        case (14, .command): return .commandE
        case (47, .command): return .commandPeriod // macOS 惯用的「取消」
        case (_, .command) where isEnter: return .commandEnter
        // 正在文本框里输入时，↩ 交给文本框
        case (_, []) where isEnter && !(firstResponder is NSText): return .enter
        default: return nil
        }
    }
}
