import SwiftUI

// MARK: - v6.0 十项工程页面共用小组件（延续液态玻璃 + 白蓝渐变设计语言）

struct V6MetricBox: View {
    let title: String
    let value: String
    var tint: Color = XMColor.blue
    var caption: String? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(XMColor.textSecondary)
                .lineLimit(1)
            Text(value)
                .font(XMFont.amount(15, weight: .heavy))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.65)
            if let caption {
                Text(caption)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(XMColor.textTertiary)
                    .lineLimit(1)
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.52), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.white.opacity(0.68), lineWidth: 0.8))
    }
}

struct V6Tag: View {
    let text: String
    var color: Color = XMColor.blue
    var emoji: String? = nil

    var body: some View {
        HStack(spacing: 3) {
            if let emoji { Text(emoji).font(.system(size: 11)) }
            Text(text)
                .font(XMFont.rounded(11.5, weight: .bold))
                .foregroundStyle(color)
                .lineLimit(1)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(color.opacity(0.13), in: Capsule())
        .overlay(Capsule().strokeBorder(color.opacity(0.22), lineWidth: 0.8))
    }
}

struct V6InfoBanner: View {
    let icon: String
    let title: String
    let message: String
    var color: Color = XMColor.blue

    var body: some View {
        HStack(alignment: .top, spacing: 11) {
            Text(icon).font(.system(size: 22))
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(XMFont.rounded(14, weight: .bold))
                    .foregroundStyle(XMColor.textPrimary)
                Text(message)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(XMColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(color.opacity(0.10), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.white.opacity(0.62), lineWidth: 0.8))
    }
}

struct V6ChipButton: View {
    let title: String
    var emoji: String? = nil
    var isSelected: Bool = false
    var tint: Color = XMColor.blue
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let emoji { Text(emoji).font(.system(size: 12)) }
                Text(title)
                    .font(XMFont.rounded(12.5, weight: .bold))
                    .lineLimit(1)
            }
            .foregroundStyle(isSelected ? Color.white : XMColor.textPrimary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background {
                if isSelected {
                    Capsule().fill(tint)
                } else {
                    Capsule().fill(Color.white.opacity(0.62))
                }
            }
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.72), lineWidth: 0.8))
        }
        .buttonStyle(.plain)
    }
}

struct V6ProgressRow: View {
    let title: String
    let leading: String
    let trailing: String
    let progress: Double
    var tint: Color = XMColor.blue

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(XMFont.rounded(13.5, weight: .semibold))
                    .foregroundStyle(XMColor.textPrimary)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(leading)
                    .font(XMFont.amount(12.5, weight: .semibold))
                    .foregroundStyle(XMColor.textSecondary)
                    .lineLimit(1)
                Text(trailing)
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(tint)
            }
            ProgressBar(progress: min(1, max(0, progress)), tint: tint, height: 7)
        }
    }
}