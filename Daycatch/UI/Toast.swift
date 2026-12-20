import SwiftUI

/// 右下角的通知卡片：添加成功后能撤销，缺权限时能去设置
struct Toast: View {
    var title: String
    var detail: String
    /// 左边的圆点：实心 = 添加好了，空心 = 提示，nil = 出错了（红色）
    var dot: ItemKind?
    var button: (title: String, action: () -> Void)?

    var body: some View {
        HStack(spacing: 12) {
            if let dot { KindDot(kind: dot) } else { KindDot(kind: .event).tint(.failure) }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).fontWeight(.semibold)
                Text(detail).font(.system(size: 12)).foregroundStyle(.muted).lineLimit(2)
            }
            Spacer(minLength: 0)
            if let button { Button(button.title, action: button.action).buttonStyle(PanelButtonStyle(look: .capsule)) }
        }
        .padding(.init(top: 14, leading: 18, bottom: 14, trailing: 16))
        .frame(width: 340)
    }
}
