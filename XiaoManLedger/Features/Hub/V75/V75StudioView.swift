import SwiftUI

// MARK: - v7.5 工程收官中心（iOS 27 验收 · 本地 AI 2.0 · 备份轮换 · 同步自检 · 无障碍）

enum V75Route: Hashable {
    case compatibility, coach, backup, sync, system, a11y
}

struct V75StudioView: View {
    @Environment(LedgerStore.self) private var store
    @AppStorage("xm.v75.focus") private var focus: String = ""
    @State private var tick = 0
    @State private var autoRoute: V75Route? = nil
    @State private var didAutoOpen = false

    private var compat: CompatibilityReportV75 {
        _ = tick
        return CompatibilityAuditV75.report(data: store.data, backupsCount: store.autoBackups().count)
    }
    private var coach: CoachReportV75 {
        _ = tick
        return LocalAICoachV75.weeklyReport(data: store.data)
    }
    private var backups: [BackupFileV75] {
        BackupRotationV75.inspect(urls: store.autoBackups())
    }

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("工程收官中心")
                    heroCard
                    if !focus.isEmpty { focusBanner }
                    LazyVGrid(columns: columns, spacing: 12) {
                        NavigationLink(value: V75Route.compatibility) {
                            entryCard("🍎", "iOS 27 验收 2.0", "兼容分 \(compat.score) · \(compat.requiredPassed)/\(compat.requiredTotal) 必选通过", "v75.entry.compat", 0)
                        }.buttonStyle(.plain)
                        NavigationLink(value: V75Route.coach) {
                            entryCard("🧠", "本地 AI 周报 / 月报", coach.anomalies.isEmpty ? "无异常 · 周报秒生成" : "发现 \(coach.anomalies.count) 条异常提醒", "v75.entry.coach", 1)
                        }.buttonStyle(.plain)
                        NavigationLink(value: V75Route.backup) {
                            entryCard("🛡️", "备份轮换 2.0", "\(backups.count) 份备份 · 加密轮换提醒", "v75.entry.backup", 2)
                        }.buttonStyle(.plain)
                        NavigationLink(value: V75Route.sync) {
                            entryCard("🔄", "双机同步自检", "WebDAV / CloudKit · 合并幂等验证", "v75.entry.sync", 3)
                        }.buttonStyle(.plain)
                        NavigationLink(value: V75Route.system) {
                            entryCard("🧩", "系统生态 2.0", "Siri 周报 · 异常提醒 · 控制中心", "v75.entry.system", 2)
                        }.buttonStyle(.plain)
                        NavigationLink(value: V75Route.a11y) {
                            entryCard("♿️", "无障碍巡检 2.0", "超大字体 · VoiceOver · 44pt 点击区", "v75.entry.a11y", 4)
                        }.buttonStyle(.plain)
                    }
                    noteCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(for: V75Route.self) { route in
            switch route {
            case .compatibility: V75CompatibilityView()
            case .coach: V75CoachView()
            case .backup: V75BackupView()
            case .sync: V75SyncView()
            case .system: V75SystemView()
            case .a11y: V75A11yView()
            }
        }
        .navigationDestination(item: $autoRoute) { route in
            switch route {
            case .compatibility: V75CompatibilityView()
            case .coach: V75CoachView()
            case .backup: V75BackupView()
            case .sync: V75SyncView()
            case .system: V75SystemView()
            case .a11y: V75A11yView()
            }
        }
        .onAppear {
            tick += 1
            if !didAutoOpen {
                didAutoOpen = true
                switch focus {
                case "coach": autoRoute = .coach
                case "backup": autoRoute = .backup
                case "sync": autoRoute = .sync
                case "compat": autoRoute = .compatibility
                default: break
                }
            }
        }
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                MascotOrb(emoji: "🧩", size: 50, gradientIndex: 3)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Ledger v\(ReleaseQualityV7.version)")
                        .font(XMFont.rounded(24, weight: .heavy))
                        .foregroundStyle(.white)
                    Text("iOS 27 工程收官 × 细节体验")
                        .font(XMFont.rounded(14, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.88))
                        .minimumScaleFactor(0.8)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Text("7.5")
                    .font(XMFont.rounded(12, weight: .heavy))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Color.white.opacity(0.22), in: Capsule())
            }
            HStack(spacing: 8) {
                heroMetric("\(compat.score)", "兼容分")
                heroMetric("\(ReleaseQualityV7.totalAutomationTests)", "自动化测试")
                heroMetric("\(backups.count)", "自动备份")
            }
        }
        .padding(18)
        .heroBlue(radius: 30)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Ledger 7.5 工程收官中心，兼容分 \(compat.score)，自动化测试 \(ReleaseQualityV7.totalAutomationTests) 项，自动备份 \(backups.count) 份")
        .accessibilityIdentifier("v75.hero")
    }

    private func heroMetric(_ value: String, _ title: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(XMFont.rounded(18, weight: .heavy)).foregroundStyle(.white)
            Text(title).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.82))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(Color.white.opacity(0.15), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var focusBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "arrow.down.right.circle.fill").font(.system(size: 13, weight: .bold)).foregroundStyle(XMColor.blue)
            Text("已通过快捷指令 / 控制中心进入，下面的「\(focusTitle)」入口已为你准备好。")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(XMColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button {
                focus = ""
            } label: {
                Image(systemName: "xmark.circle.fill").foregroundStyle(XMColor.textSecondary).frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("关闭快捷入口提示")
        }
        .padding(.leading, 14).padding(.vertical, 4)
        .glassCard(radius: 20)
        .accessibilityIdentifier("v75.focusBanner")
    }

    private var focusTitle: String {
        switch focus {
        case "coach": return "本地 AI 周报 / 月报"
        case "backup": return "备份轮换 2.0"
        case "sync": return "双机同步自检"
        default: return "iOS 27 验收 2.0"
        }
    }

    private func entryCard(_ emoji: String, _ title: String, _ subtitle: String, _ id: String, _ gradient: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(XMColor.funGradients[abs(gradient) % XMColor.funGradients.count])
                    .frame(width: 44, height: 44)
                Text(emoji).font(.system(size: 22))
            }
            Text(title).font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1).minimumScaleFactor(0.75)
            Text(subtitle).font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 142, alignment: .topLeading)
        .glassCard(radius: 24)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(title)，\(subtitle)")
        .accessibilityIdentifier(id)
    }

    private var noteCard: some View {
        HStack(alignment: .top, spacing: 8) {
            Text("ℹ️").font(.system(size: 14))
            Text("v7.5 全部能力离线可用：iOS 27 兼容审计、本地 AI 周报月报与异常提醒、备份保留 14 份 / 30 天轮换、WebDAV / CloudKit 同步自检、Siri 新指令与无障碍巡检。真机项会如实标为待确认。")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(XMColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 20)
    }
}