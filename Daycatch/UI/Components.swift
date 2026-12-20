import SwiftUI

enum Theme {
    /// 可选的点缀色，存的就是这串字
    static let accents = ["#E8462E", "#2F6BFF", "#111111", "#1F9D55"]
    static func accent(_ name: String) -> Color { Color(hex: UInt32(name.dropFirst(), radix: 16) ?? 0xE8462E) }
}

extension Color {
    init(hex: UInt32) { self.init(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255) }
}

extension ShapeStyle where Self == Color {
    /// 正文、说明、占位和圆圈
    static var soft: Color { Color(hex: 0x4A4A4A) }
    static var muted: Color { Color(hex: 0x6B6B6B) }
    static var faint: Color { Color(hex: 0x9A9A9A) }
    static var warning: Color { Color(hex: 0x8A5A00) }
    static var failure: Color { Color(hex: 0xB42318) }
}

/// 面板和设置窗口共同的外观。换了语言就整个重建，文字才会跟着变
struct AppStyle: ViewModifier {
    let settings: SettingsStore

    func body(content: Content) -> some View {
        content.id(settings.language)
            .tint(Theme.accent(settings.accentHex))
            .environment(\.colorScheme, .light) // 设计稿只有浅色版
            .environment(\.locale, settings.language.locale)
            .font(.system(size: 13))
    }
}

/// 类型圆点：实心 = 日程，空心 = 待办
struct KindDot: View {
    var kind: ItemKind

    var body: some View {
        Image(systemName: kind == .event ? "circle.fill" : "circle")
            .font(.system(size: 7, weight: .bold))
            .foregroundStyle(kind == .event ? AnyShapeStyle(.tint) : AnyShapeStyle(.faint))
    }
}

struct CheckCircle: View {
    var isChecked: Bool
    var label: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isChecked ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 20, weight: isChecked ? .regular : .light))
                .foregroundStyle(isChecked ? AnyShapeStyle(.tint) : AnyShapeStyle(.faint))
                .contentShape(.circle)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(isChecked ? L("已选中", "Selected") : L("未选中", "Not selected"))
    }
}

/// 面板里的按钮：一行文字、灰底的胶囊、占满一行的主按钮
struct PanelButtonStyle: ButtonStyle {
    enum Look { case link, capsule, primary }
    var look = Look.link
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        Hovering { isHovering in
            let isActive = isEnabled && (isHovering || configuration.isPressed)
            configuration.label
                .font(.system(size: look == .primary ? 14 : 12, weight: look == .primary ? .semibold : .regular))
                .foregroundStyle(look == .link ? (isActive ? .black : .muted) : isEnabled ? .black : .faint)
                .padding(.horizontal, look == .capsule ? 12 : 0)
                .frame(maxWidth: look == .primary ? .infinity : nil)
                .frame(height: look == .link ? nil : look == .capsule ? 28 : 42)
                .background(.black.opacity(look == .link ? 0 : isActive ? 0.09 : 0.05), in: .rect(cornerRadius: look == .capsule ? 14 : 11))
                .contentShape(.rect)
        }
    }
}

struct IconButton: View {
    var icon: String
    var label: String
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Hovering { isHovering in
                Image(systemName: icon)
                    .font(.system(size: 13))
                    .foregroundStyle(.muted)
                    .frame(width: 28, height: 28)
                    .background(.black.opacity(isHovering ? 0.05 : 0), in: .circle)
                    .contentShape(.circle)
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .help(label)
    }
}

private struct Hovering<Content: View>: View {
    @ViewBuilder var content: (Bool) -> Content
    @State private var isHovering = false

    var body: some View { content(isHovering).onHover { isHovering = $0 } }
}

/// 内容矮就按内容的高度，超过最大高度才滚动
struct FittingScroll<Content: View>: View {
    var maxHeight: CGFloat
    @ViewBuilder var content: Content
    @State private var height: CGFloat = 1

    var body: some View {
        ScrollView {
            VStack(spacing: 0) { content }.onGeometryChange(for: CGFloat.self, of: \.size.height) { height = $0 }
        }
        .scrollDisabled(height <= maxHeight)
        .frame(height: min(height, maxHeight))
    }
}

/// 失败、引导、空结果的说明
struct NoticeView: View {
    var notice: Notice
    var isError = false
    var perform: (Notice.Action) -> Void = { _ in }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(notice.title).font(.system(size: isError ? 13 : 16, weight: .semibold)).foregroundStyle(isError ? .failure : .black)
            if !notice.message.isEmpty { Text(notice.message).foregroundStyle(.soft).lineSpacing(5) }
            if let action = notice.action {
                Button(Self.title(action)) { perform(action) }.buttonStyle(PanelButtonStyle(look: .capsule))
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 22)
        .padding(.vertical, 16)
    }

    private static func title(_ action: Notice.Action) -> String {
        switch action {
        case .retry: L("重试", "Try again")
        case .openSettings: L("打开设置", "Open Settings")
        case .recapture: L("重新框选", "Capture again")
        case .calendarPrivacy, .remindersPrivacy: L("打开系统设置", "Open System Settings")
        }
    }
}
