import SwiftUI

/// 二级页面统一头部：返回按钮 + 居中标题 + 可选右侧按钮
struct SubHeader<Trailing: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    @ViewBuilder var trailing: () -> Trailing

    init(_ title: String, @ViewBuilder trailing: @escaping () -> Trailing) {
        self.title = title
        self.trailing = trailing
    }

    var body: some View {
        HStack {
            GlassIconButton(systemImage: "chevron.left", size: 38) { dismiss() }
            Spacer()
            Text(title)
                .font(XMFont.rounded(18, weight: .bold))
                .foregroundStyle(XMColor.textPrimary)
            Spacer()
            trailing()
                .frame(width: 38, height: 38)
        }
    }
}

extension SubHeader where Trailing == Color {
    init(_ title: String) {
        self.init(title) { Color.clear }
    }
}