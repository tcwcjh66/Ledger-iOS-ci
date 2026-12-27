import SwiftUI
import Combine

// MARK: - v5.0 年度回顾 5.0：多主题 / 7 幕分镜 / 自动播放 / 分享长文

struct AnnualStoryV5View: View {
    @Environment(LedgerStore.self) private var store
    @State private var year = Calendar(identifier: .gregorian).component(.year, from: Date())
    @State private var theme: AnnualStoryTheme = .aurora
    @State private var showPlayer = false

    private var availableYears: [Int] {
        let years = Set(store.data.transactions.compactMap { Int($0.date.prefix(4)) })
        let nowYear = Calendar(identifier: .gregorian).component(.year, from: Date())
        let merged = years.union([nowYear, nowYear - 1])
        return merged.sorted(by: >)
    }
    private var nickname: String { store.data.settings.nickname }
    private var story: AnnualStoryV4 {
        AnnualStoryEngine.make(data: store.data, year: year, netWorthPoints: store.netWorthTrend(months: 24, now: Date()))
    }
    private var chapters: [AnnualStoryChapter] {
        AnnualStoryDirectorV5.chapters(story: story, nickname: nickname == "Ledger 用户" ? "你" : nickname)
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("年度回顾 5.0")
                    heroCard
                    themeCard
                    chaptersCard
                    shareCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .fullScreenCover(isPresented: $showPlayer) {
            AnnualStoryPlayerSheet(chapters: chapters, theme: theme, year: year)
        }
    }

    private var heroCard: some View {
        let s = story
        let colors = theme.hexColors.map { Color(xmHex: $0) }
        return VStack(spacing: 14) {
            HStack {
                Button { if let idx = availableYears.firstIndex(of: year), idx + 1 < availableYears.count { year = availableYears[idx + 1] } } label: {
                    Image(systemName: "chevron.left").font(.system(size: 14, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                        .frame(width: 34, height: 34).background(Color.white.opacity(0.5), in: Circle())
                }.buttonStyle(.plain)
                Spacer()
                Text("\(String(year)) 年度账本故事").font(XMFont.rounded(18, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Button { if let idx = availableYears.firstIndex(of: year), idx > 0 { year = availableYears[idx - 1] } } label: {
                    Image(systemName: "chevron.right").font(.system(size: 14, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                        .frame(width: 34, height: 34).background(Color.white.opacity(0.5), in: Circle())
                }.buttonStyle(.plain)
            }
            ZStack {
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                VStack(spacing: 6) {
                    Text(theme.emoji).font(.system(size: 42))
                    Text("\(String(year))").font(.system(size: 44, weight: .black, design: .rounded)).foregroundStyle(.white.opacity(0.95))
                        .shadow(color: Color.black.opacity(0.12), radius: 8, y: 4)
                    Text(s.txCount == 0 ? "这一年还没有记账" : "共 \(s.txCount) 笔 · 支出 \(Money.symbol(s.totalExpense))")
                        .font(.system(size: 12.5, weight: .bold)).foregroundStyle(.white.opacity(0.95))
                        .padding(.horizontal, 12).padding(.vertical, 5)
                        .background(Color.black.opacity(0.16), in: Capsule())
                }
                .padding(.vertical, 22)
            }
            .frame(height: 190)
            HStack(spacing: 8) {
                statBox("年度支出", Money.symbol(s.totalExpense), XMColor.red)
                statBox("年度收入", Money.symbol(s.totalIncome), XMColor.green)
                statBox("年度结余", Money.symbol(s.netSaved), XMColor.blue)
            }
            HStack(spacing: 10) {
                GlassPrimaryButton("沉浸播放 7 幕故事", systemImage: "play.fill", isEnabled: s.txCount > 0) {
                    showPlayer = true
                    Haptics.tap()
                }
                NavigationLink(value: HubDestination.yearVideo) {
                    Text("视频大片")
                        .font(XMFont.rounded(14, weight: .bold)).foregroundStyle(XMColor.blue)
                        .padding(.horizontal, 14).frame(height: 48)
                        .background(Color.white.opacity(0.7), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16).frame(maxWidth: .infinity).glassCard(radius: 26)
    }

    private var themeCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "故事主题", trailingText: "\(theme.emoji) \(theme.title)")
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(AnnualStoryTheme.allCases) { t in
                        Button {
                            withAnimation(.snappy(duration: 0.25)) { theme = t }
                            Haptics.tap()
                        } label: {
                            VStack(spacing: 6) {
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .fill(LinearGradient(colors: t.hexColors.map { Color(xmHex: $0) }, startPoint: .topLeading, endPoint: .bottomTrailing))
                                    .frame(width: 78, height: 54)
                                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(theme == t ? XMColor.blue : Color.white.opacity(0.7), lineWidth: theme == t ? 2.5 : 1))
                                Text("\(t.emoji) \(t.title)").font(.system(size: 11.5, weight: theme == t ? .bold : .medium))
                                    .foregroundStyle(theme == t ? XMColor.textPrimary : XMColor.textSecondary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var chaptersCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "分镜章节", trailingText: "7 幕完整脚本")
            ForEach(chapters) { ch in
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text(ch.emoji).font(.system(size: 20))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(ch.kicker).font(.system(size: 10, weight: .bold)).foregroundStyle(XMColor.blue).tracking(0.8)
                            Text(ch.title).font(XMFont.rounded(15.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                        }
                        Spacer()
                        Text("\(ch.index)/\(chapters.count)").font(.system(size: 11, weight: .bold)).foregroundStyle(XMColor.textTertiary)
                    }
                    Text(ch.metric).font(.system(size: 12.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Color(xmHex: theme.hexColors[1]).opacity(0.28), in: Capsule())
                    Text(ch.narration).font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
                }
                .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(0.5), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var shareCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "分享年度故事", trailingText: "长文 / 视频")
            let text = AnnualStoryDirectorV5.shareText(story: story, nickname: nickname == "Ledger 用户" ? "我" : nickname, theme: theme)
            ShareLink(item: text) {
                Label("分享完整年度故事长文", systemImage: "square.and.arrow.up")
                    .font(XMFont.rounded(14, weight: .bold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).frame(height: 46)
                    .background(XMColor.heroGradient, in: Capsule())
            }
            Text("也可以把 7 幕脚本复制到任意平台，或进入「年度回顾短片」导出 15 秒竖版视频。")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func statBox(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            Text(value).font(XMFont.amount(14, weight: .bold)).foregroundStyle(color).minimumScaleFactor(0.6).lineLimit(1)
        }
        .padding(9).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

// MARK: - 全屏沉浸播放器

private struct AnnualStoryPlayerSheet: View {
    let chapters: [AnnualStoryChapter]
    let theme: AnnualStoryTheme
    let year: Int
    @Environment(\.dismiss) private var dismiss
    @State private var index = 0
    @State private var playing = true
    @State private var progress: CGFloat = 0
    let timer = Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()

    private var colors: [Color] { theme.hexColors.map { Color(xmHex: $0) } }

    var body: some View {
        ZStack {
            LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing).ignoresSafeArea()
            if !chapters.isEmpty {
                let ch = chapters[min(index, chapters.count - 1)]
                VStack(spacing: 0) {
                    HStack {
                        Text("\(String(year)) · \(theme.emoji) \(theme.title)").font(.system(size: 13, weight: .bold)).foregroundStyle(.white.opacity(0.9))
                        Spacer()
                        Button { dismiss() } label: {
                            Image(systemName: "xmark").font(.system(size: 14, weight: .heavy)).foregroundStyle(.white)
                                .frame(width: 34, height: 34).background(Color.black.opacity(0.2), in: Circle())
                        }.buttonStyle(.plain)
                    }
                    .padding(.horizontal, 22).padding(.top, 12)
                    // 进度条
                    HStack(spacing: 4) {
                        ForEach(Array(chapters.enumerated()), id: \.element.id) { i, _ in
                            GeometryReader { geo in
                                Capsule().fill(Color.white.opacity(0.3))
                                    .overlay(alignment: .leading) {
                                        Capsule().fill(Color.white)
                                            .frame(width: geo.size.width * (i < index ? 1 : (i == index ? progress : 0)))
                                    }
                            }
                            .frame(height: 3.5)
                        }
                    }
                    .padding(.horizontal, 22).padding(.top, 12)
                    Spacer()
                    VStack(spacing: 14) {
                        Text(ch.emoji).font(.system(size: 76)).scaleEffect(playing ? 1.04 : 1).animation(.easeInOut(duration: 1.2).repeatForever(autoreverses: true), value: playing)
                        Text(ch.kicker).font(.system(size: 11.5, weight: .heavy)).foregroundStyle(.white.opacity(0.85)).tracking(2)
                        Text(ch.title).font(.system(size: 29, weight: .black, design: .rounded)).foregroundStyle(.white).multilineTextAlignment(.center)
                        Text(ch.metric).font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                            .padding(.horizontal, 14).padding(.vertical, 7).background(Color.black.opacity(0.18), in: Capsule())
                        Text(ch.narration).font(.system(size: 15, weight: .semibold)).foregroundStyle(.white.opacity(0.95))
                            .multilineTextAlignment(.center).lineSpacing(4)
                            .padding(.horizontal, 8)
                    }
                    .padding(.horizontal, 26)
                    Spacer()
                    HStack(spacing: 14) {
                        Button { go(-1) } label: {
                            Image(systemName: "backward.fill").font(.system(size: 18, weight: .bold)).foregroundStyle(.white)
                                .frame(width: 48, height: 48).background(Color.black.opacity(0.18), in: Circle())
                        }.buttonStyle(.plain).disabled(index == 0).opacity(index == 0 ? 0.4 : 1)
                        Button { playing.toggle() } label: {
                            Image(systemName: playing ? "pause.fill" : "play.fill").font(.system(size: 20, weight: .bold)).foregroundStyle(colors.last ?? .blue)
                                .frame(width: 62, height: 62).background(Color.white, in: Circle()).shadow(color: .black.opacity(0.15), radius: 12, y: 5)
                        }.buttonStyle(.plain)
                        Button { go(1) } label: {
                            Image(systemName: index >= chapters.count - 1 ? "checkmark" : "forward.fill").font(.system(size: 18, weight: .bold)).foregroundStyle(.white)
                                .frame(width: 48, height: 48).background(Color.black.opacity(0.18), in: Circle())
                        }.buttonStyle(.plain)
                    }
                    .padding(.bottom, 44)
                }
                .id(ch.id)
                .transition(.opacity.combined(with: .scale(scale: 0.98)))
            }
        }
        .onReceive(timer) { _ in
            guard playing, !chapters.isEmpty else { return }
            progress += 0.1 / 5.0
            if progress >= 1 {
                if index < chapters.count - 1 {
                    withAnimation(.easeInOut(duration: 0.45)) { index += 1; progress = 0 }
                    Haptics.tap()
                } else {
                    progress = 1
                    playing = false
                }
            }
        }
    }

    private func go(_ delta: Int) {
        let next = min(max(0, index + delta), max(0, chapters.count - 1))
        withAnimation(.easeInOut(duration: 0.4)) { index = next; progress = 0 }
        playing = next < chapters.count - 1 || delta < 0 ? true : false
        Haptics.tap()
    }
}