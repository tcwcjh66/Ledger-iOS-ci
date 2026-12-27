import SwiftUI
import UIKit

// MARK: - v7.0 共用组件（延续 Liquid Glass + 白蓝渐变）

struct V7Card<Content: View>: View {
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(radius: 24)
    }
}

struct V7ActionChip: View {
    let title: String
    var emoji: String? = nil
    var tint: Color = XMColor.blue
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let emoji { Text(emoji).font(.system(size: 13)) }
                Text(title)
                    .font(XMFont.rounded(12.5, weight: .bold))
                    .lineLimit(1)
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 11)
            .padding(.vertical, 8)
            .background(tint.opacity(0.12), in: Capsule())
            .overlay(Capsule().strokeBorder(tint.opacity(0.22), lineWidth: 0.8))
        }
        .buttonStyle(.plain)
    }
}

struct V7TextEditor: View {
    let placeholder: String
    @Binding var text: String
    var minHeight: CGFloat = 110

    var body: some View {
        TextEditor(text: $text)
            .font(.system(size: 13.5, weight: .medium))
            .foregroundStyle(XMColor.textPrimary)
            .scrollContentBackground(.hidden)
            .frame(minHeight: minHeight)
            .padding(8)
            .background(Color.white.opacity(0.56), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.white.opacity(0.72), lineWidth: 0.8))
            .overlay(alignment: .topLeading) {
                if text.isEmpty {
                    Text(placeholder)
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(XMColor.textTertiary)
                        .padding(.horizontal, 13)
                        .padding(.vertical, 16)
                        .allowsHitTesting(false)
                }
            }
    }
}

struct V7Row: View {
    let title: String
    let value: String
    var tint: Color = XMColor.textPrimary

    var body: some View {
        HStack(alignment: .top) {
            Text(title)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(XMColor.textSecondary)
            Spacer(minLength: 12)
            Text(value)
                .font(XMFont.rounded(13, weight: .semibold))
                .foregroundStyle(tint)
                .multilineTextAlignment(.trailing)
        }
    }
}

struct V7TipRow: View {
    let index: String
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Text(index)
                .font(XMFont.rounded(11.5, weight: .heavy))
                .foregroundStyle(.white)
                .frame(width: 20, height: 20)
                .background(XMColor.blue.opacity(0.85), in: Circle())
            Text(text)
                .font(.system(size: 12.2, weight: .medium))
                .foregroundStyle(XMColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

struct V7Intro: View {
    let emoji: String
    let title: String
    let message: String
    var gradientIndex: Int = 0

    var body: some View {
        HStack(spacing: 12) {
            MascotOrb(emoji: emoji, size: 48, gradientIndex: gradientIndex)
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(XMFont.rounded(15, weight: .bold))
                    .foregroundStyle(XMColor.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(message)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(XMColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .glassCard(radius: 24)
    }
}

struct V7ShareButton: View {
    let title: String
    var emoji: String = "📤"
    let text: String
    var tint: Color = XMColor.blue

    var body: some View {
        ShareLink(item: text) {
            HStack(spacing: 5) {
                Text(emoji).font(.system(size: 13))
                Text(title)
                    .font(XMFont.rounded(13, weight: .bold))
                    .foregroundStyle(tint)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 11)
            .background(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(tint.opacity(0.22), lineWidth: 0.8))
        }
        .buttonStyle(.plain)
    }
}

struct ActivityViewV7: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

struct V7EmptyState: View {
    let emoji: String
    let title: String
    let message: String
    var tint: Color = XMColor.blue

    var body: some View {
        VStack(spacing: 8) {
            Text(emoji).font(.system(size: 34))
            Text(title)
                .font(XMFont.rounded(14, weight: .bold))
                .foregroundStyle(XMColor.textPrimary)
            Text(message)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(XMColor.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 16)
        .frame(maxWidth: .infinity)
        .background(tint.opacity(0.08), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    }
}

enum V7RiskColor {
    static func color(_ risk: RadarRiskV7) -> Color {
        switch risk {
        case .normal: return XMColor.green
        case .priceUp: return XMColor.orange
        case .trialSoon: return XMColor.purple
        case .unused: return XMColor.gray
        case .dueSoon: return XMColor.red
        }
    }

    static func color(_ status: ReconcileStatusV7) -> Color {
        switch status {
        case .matched: return XMColor.green
        case .missing: return XMColor.orange
        case .duplicate: return XMColor.gray
        case .refund: return XMColor.purple
        case .transfer: return XMColor.teal
        }
    }
}