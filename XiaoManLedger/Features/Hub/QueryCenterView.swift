import SwiftUI
import UIKit

// MARK: - v3.7 自然语言查账：离线解析中文问题，直接回答金额 / 分类 / 预算 / 净资产

struct QueryCenterView: View {
    @Environment(LedgerStore.self) private var store
    @State private var text = ""
    @State private var answer: QueryAnswer?
    @State private var history: [QueryAnswer] = []
    @State private var aiText: String?
    @State private var aiLoading = false
    @FocusState private var focused: Bool

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("问问小账")
                    heroCard
                    askCard
                    aiReviewCard(AIFinanceCopilot.review(store: store))
                    if let a = answer { answerCard(a, latest: true) }
                    if aiLoading { aiThinkingCard }
                    if let aiText, !aiText.isEmpty { aiCard(aiText) }
                    if history.count > 1 {
                        VStack(alignment: .leading, spacing: 10) {
                            SectionHeader(title: "刚才问过", trailingText: "\(history.count - 1) 条")
                            ForEach(Array(history.dropFirst().prefix(5).enumerated()), id: \.offset) { _, item in
                                answerCard(item, latest: false)
                            }
                        }
                    }
                    tipsCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var heroCard: some View {
        HStack(spacing: 12) {
            MascotOrb(emoji: "🔎", size: 48, gradientIndex: 3)
            VStack(alignment: .leading, spacing: 2) {
                Text("用大白话查账 · AI 3.0 离线复盘").font(XMFont.rounded(18, weight: .heavy)).foregroundStyle(.white)
                Text("完全离线解析，不联网、不上传你的账单 ✨")
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.92))
                Text(LocalFinancialAI.badgeText)
                    .font(.system(size: 10.5, weight: .bold)).foregroundStyle(.white.opacity(0.82))
            }
            Spacer(minLength: 0)
        }
        .padding(15).frame(maxWidth: .infinity, alignment: .leading)
        .background(XMColor.heroGradient, in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 26, style: .continuous).strokeBorder(.white.opacity(0.55), lineWidth: 1))
        .shadow(color: XMColor.blue.opacity(0.18), radius: 14, y: 6)
    }

    private var askCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("💬").font(.system(size: 17))
                TextField("比如：本月餐饮花了多少？", text: $text)
                    .font(XMFont.rounded(15, weight: .semibold))
                    .foregroundStyle(XMColor.textPrimary)
                    .focused($focused)
                    .submitLabel(.search)
                    .onSubmit { ask(text) }
                if !text.isEmpty {
                    Button { text = "" } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 15)).foregroundStyle(XMColor.textTertiary)
                    }.buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12).padding(.vertical, 11)
            .background(Color.white.opacity(0.68), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(XMColor.blue.opacity(0.16), lineWidth: 1))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(NaturalQueryEngine.sampleQueries, id: \.self) { q in
                        Button {
                            text = q
                            ask(q)
                        } label: {
                            Text(q).font(.system(size: 12, weight: .bold)).foregroundStyle(XMColor.blue)
                                .padding(.horizontal, 11).padding(.vertical, 7)
                                .background(XMColor.blue.opacity(0.10), in: Capsule())
                        }.buttonStyle(.plain)
                    }
                }
            }
            GlassPrimaryButton("问一问", systemImage: "sparkle.magnifyingglass", isEnabled: !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                ask(text)
            }
        }
        .padding(15).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private func answerCard(_ a: QueryAnswer, latest: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text(latest ? "🤖" : "💭").font(.system(size: 17))
                Text(a.scopeTitle).font(.system(size: 11.5, weight: .heavy)).foregroundStyle(XMColor.blue)
                    .padding(.horizontal, 8).padding(.vertical, 3).background(XMColor.blue.opacity(0.10), in: Capsule())
                Spacer()
                if a.matchedCount > 0 {
                    Text("\(a.matchedCount) 笔").font(.system(size: 11, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
                }
            }
            Text(a.text).font(XMFont.rounded(15.5, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
            if !latest && !a.suggestions.isEmpty {
                Text("继续问：" + a.suggestions.prefix(2).joined(separator: " · "))
                    .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(2)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 22)
    }

    private func ask(_ raw: String) {
        let q = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        focused = false
        let a = store.naturalQuery(q)
        answer = a
        history.insert(a, at: 0)
        if history.count > 8 { history.removeLast(history.count - 8) }
        Haptics.tap()
        aiText = nil
        aiLoading = LocalFinancialAI.isAvailable
        guard LocalFinancialAI.isAvailable else { return }
        Task { @MainActor in
            let reply = await LocalFinancialAI.ask(q, store: store)
            aiLoading = false
            withAnimation(.spring(response: 0.4, dampingFraction: 0.82)) {
                aiText = reply
            }
        }
    }

    private var aiThinkingCard: some View {
        HStack(spacing: 10) {
            ProgressView().tint(XMColor.blue)
            Text("Apple 端侧模型正在离线分析你的账本…")
                .font(.system(size: 13, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
            Spacer(minLength: 0)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
    }

    private func aiCard(_ text: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("✨").font(.system(size: 17))
                Text("本地 AI 深度解读").font(XMFont.rounded(15, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Text("离线")
                    .font(.system(size: 10.5, weight: .heavy)).foregroundStyle(XMColor.blue)
                    .padding(.horizontal, 7).padding(.vertical, 3)
                    .background(XMColor.blue.opacity(0.12), in: Capsule())
            }
            Text(text)
                .font(.system(size: 14.5, weight: .semibold))
                .foregroundStyle(XMColor.textPrimary)
                .lineSpacing(4)
                .fixedSize(horizontal: false, vertical: true)
            Text("由 Apple Foundation Models 在本机生成，不会上传账单")
                .font(.system(size: 11)).foregroundStyle(XMColor.textTertiary)
        }
        .padding(15).frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    // MARK: - AI 财务复盘 3.0

    private func aiReviewCard(_ r: AIReview) -> some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 10) {
                ZStack {
                    Circle().stroke(XMColor.blue.opacity(0.14), lineWidth: 7)
                    Circle().trim(from: 0, to: CGFloat(max(0.04, Double(r.score) / 100)))
                        .stroke(
                            AngularGradient(colors: r.score >= 80 ? [Color(hex: 0x4FA8FF), Color(hex: 0x67E0C2)] : [Color(hex: 0x6CB6FF), Color(hex: 0xFFC777)],
                                            center: .center),
                            style: StrokeStyle(lineWidth: 7, lineCap: .round)
                        )
                        .rotationEffect(.degrees(-90))
                    VStack(spacing: 0) {
                        Text("\(r.score)").font(XMFont.rounded(20, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                        Text("分").font(.system(size: 9, weight: .bold)).foregroundStyle(XMColor.textTertiary)
                    }
                }
                .frame(width: 62, height: 62)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text("AI 财务复盘 3.0").font(XMFont.rounded(16, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                        Text("离线").font(.system(size: 10, weight: .heavy)).foregroundStyle(XMColor.blue)
                            .padding(.horizontal, 6).padding(.vertical, 2).background(XMColor.blue.opacity(0.12), in: Capsule())
                    }
                    Text(r.grade).font(.system(size: 12.5, weight: .bold)).foregroundStyle(XMColor.blue)
                    Text(r.headline).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            Text(r.summary).font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
            if !r.warnings.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(r.warnings.prefix(2)) { w in
                        HStack(alignment: .top, spacing: 7) {
                            Text(w.icon).font(.system(size: 14))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(w.title).font(.system(size: 12.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                                Text(w.detail).font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                .padding(10)
                .background(XMColor.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            }
            if !r.suggestions.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(r.suggestions.prefix(2)) { s in
                        HStack(alignment: .top, spacing: 7) {
                            Text(s.icon).font(.system(size: 14))
                            VStack(alignment: .leading, spacing: 1) {
                                Text(s.title).font(.system(size: 12.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                                Text(s.detail).font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                .padding(10)
                .background(XMColor.teal.opacity(0.08), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            }
            HStack(spacing: 10) {
                Button {
                    UIPasteboard.general.string = AIFinanceCopilot.plainText(r)
                    store.showToast("AI 复盘已复制", style: .success)
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "doc.on.doc")
                        Text("复制复盘")
                    }
                    .font(.system(size: 12.5, weight: .bold)).foregroundStyle(XMColor.blue)
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(XMColor.blue.opacity(0.10), in: Capsule())
                }
                .buttonStyle(.plain)
                Spacer(minLength: 0)
                Text("本地规则引擎 · 可解释 · 不上传")
                    .font(.system(size: 10.5, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
            }
        }
        .padding(15).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private var tipsCard: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("支持这样问").font(XMFont.rounded(14.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            ForEach(["今天 / 昨天 / 本周 / 上周 / 本月 / 上月 / 今年 花了多少", "本月餐饮花了多少（会识别分类名）", "本月花得最多的分类 / 最大一笔支出", "本月预算还剩多少", "这个月收入多少 / 结余多少 / 几笔支出", "我的净资产是多少", "搜索 瑞幸（按备注找全部时间，或说“全部时间搜索 瑞幸”）"], id: \.self) { line in
                HStack(alignment: .top, spacing: 6) {
                    Text("•").font(.system(size: 12, weight: .heavy)).foregroundStyle(XMColor.blue)
                    Text(line).font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(15).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
    }
}
