import SwiftUI

// MARK: - v8.0 七大工程中心（复式内核 · 全渠道流水线 · Apple 端侧 AI · 同步 4.0 · 长期规划 · 系统融合 3.0 · 工程现代化）

enum V8Route: Hashable {
    case accounting, pipeline, director, sync, planning, system, engineering
}

struct V8StudioView: View {
    @Environment(LedgerStore.self) private var store
    @AppStorage("xm.v8.focus") private var focus: String = ""
    @State private var autoRoute: V8Route? = nil
    @State private var didAutoOpen = false

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    private var healthPassed: Int { EngineeringHealthV8.checks().filter { $0.status == .pass }.count }
    private var healthTotal: Int { EngineeringHealthV8.checks().count }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("v8.0 工程中心")
                    heroCard
                    if !focus.isEmpty && focus != "hub" { focusBanner }
                    LazyVGrid(columns: columns, spacing: 12) {
                        NavigationLink(value: V8Route.accounting) {
                            entryCard("🧾", "复式财务内核", "借贷平衡 · 多币种敞口 · 月结审计", "v8.entry.accounting", 0)
                        }.buttonStyle(.plain)
                        NavigationLink(value: V8Route.pipeline) {
                            entryCard("⚡️", "全渠道自动记账", "7 大渠道 · 商户模板 · 双重去重", "v8.entry.pipeline", 1)
                        }.buttonStyle(.plain)
                        NavigationLink(value: V8Route.director) {
                            entryCard("🤖", "AI 财务总监", AIFinanceDirectorV8.availability().title, "v8.entry.director", 2)
                        }.buttonStyle(.plain)
                        NavigationLink(value: V8Route.sync) {
                            entryCard("🔄", "同步 4.0", "增量日志 · 墓碑 · 向量时钟", "v8.entry.sync", 3)
                        }.buttonStyle(.plain)
                        NavigationLink(value: V8Route.planning) {
                            entryCard("🧭", "长期财务规划", "12–60 个月 · FIRE · Monte Carlo", "v8.entry.planning", 4)
                        }.buttonStyle(.plain)
                        NavigationLink(value: V8Route.system) {
                            entryCard("🧩", "系统融合 3.0", "Spotlight · 控制中心 · Watch", "v8.entry.system", 2)
                        }.buttonStyle(.plain)
                        NavigationLink(value: V8Route.engineering) {
                            entryCard("🛠️", "工程现代化", "性能探针 · 10 万笔压测 · 健康门禁", "v8.entry.engineering", 0)
                        }.buttonStyle(.plain)
                    }
                    noteCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationDestination(for: V8Route.self) { route in
            V8RouteDestinationView(route: route)
        }
        .navigationDestination(item: $autoRoute) { route in
            V8RouteDestinationView(route: route)
        }
        .onAppear {
            if !didAutoOpen {
                didAutoOpen = true
                switch focus {
                case "accounting": autoRoute = .accounting
                case "pipeline": autoRoute = .pipeline
                case "director": autoRoute = .director
                case "sync": autoRoute = .sync
                case "planning": autoRoute = .planning
                case "system": autoRoute = .system
                case "engineering": autoRoute = .engineering
                default: break
                }
            }
        }
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                MascotOrb(emoji: "🌊", size: 50, gradientIndex: 1)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Ledger v\(ReleaseQualityV7.version)")
                        .font(XMFont.rounded(24, weight: .heavy))
                        .foregroundStyle(.white)
                    Text("八大工程一次落地 · 白蓝液态玻璃")
                        .font(XMFont.rounded(14, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.9))
                        .minimumScaleFactor(0.75).lineLimit(1)
                }
                Spacer(minLength: 4)
                Text("8.0")
                    .font(XMFont.rounded(12, weight: .heavy))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Color.white.opacity(0.22), in: Capsule())
            }
            HStack(spacing: 8) {
                heroMetric("7", "核心工程")
                heroMetric("\(healthPassed)/\(healthTotal)", "健康项")
                heroMetric("\(store.data.transactions.count)", "本机流水")
            }
        }
        .padding(18)
        .heroBlue(radius: 30)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Ledger 8.0 工程中心，7 大核心工程，健康项 \(healthPassed) 共 \(healthTotal) 项，本机流水 \(store.data.transactions.count) 笔")
        .accessibilityIdentifier("v8.hero")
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
            Image(systemName: "sparkles").font(.system(size: 13, weight: .bold)).foregroundStyle(XMColor.blue)
            Text("已通过快捷指令或系统入口定位到「\(focusTitle)」")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button {
                focus = "hub"
            } label: {
                Image(systemName: "xmark.circle.fill").foregroundStyle(XMColor.textSecondary).frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("关闭快捷入口提示")
        }
        .padding(.leading, 14).padding(.vertical, 4)
        .glassCard(radius: 20)
        .accessibilityIdentifier("v8.focusBanner")
    }

    private var focusTitle: String {
        switch focus {
        case "accounting": return "复式财务内核"
        case "pipeline": return "全渠道自动记账"
        case "director": return "AI 财务总监"
        case "sync": return "同步 4.0"
        case "planning": return "长期财务规划"
        case "system": return "系统融合 3.0"
        case "engineering": return "工程现代化"
        default: return "v8.0 工程中心"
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
            Text(title).font(XMFont.rounded(15.5, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1).minimumScaleFactor(0.72)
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
            Text("🌊").font(.system(size: 14))
            Text("全部能力离线可用，不依赖服务器与第三方库。Apple Foundation Models 仅在支持 Apple Intelligence 的 iOS 26+ 设备启用，其余系统自动降级为本地规则引擎，回答都会附带可回溯的账单证据。")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 20)
        .accessibilityIdentifier("v8.note")
    }
}

private struct V8RouteDestinationView: View {
    let route: V8Route
    var body: some View {
        switch route {
        case .accounting: V8AccountingView()
        case .pipeline: V8PipelineView()
        case .director: V8DirectorView()
        case .sync: V8SyncCenterView()
        case .planning: V8PlanningView()
        case .system: V8SystemCenterView()
        case .engineering: V8EngineeringView()
        }
    }
}

// MARK: - v8 共用组件

struct V8SectionTitle: View {
    let text: String
    var icon: String = "✨"
    var body: some View {
        HStack(spacing: 7) {
            Text(icon).font(.system(size: 14))
            Text(text).font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }
}

struct V8Card<Content: View>: View {
    var radius: CGFloat = 22
    @ViewBuilder let content: () -> Content
    var body: some View {
        content()
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(radius: radius)
    }
}

struct V8KeyValueRow: View {
    let label: String
    let value: String
    var tint: Color = XMColor.blue
    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Text(label).font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            Spacer(minLength: 8)
            Text(value).font(XMFont.rounded(13.5, weight: .bold)).foregroundStyle(tint)
                .multilineTextAlignment(.trailing).lineLimit(3).minimumScaleFactor(0.75)
        }
        .accessibilityElement(children: .combine)
    }
}

struct V8Pill: View {
    let text: String
    var tint: Color = XMColor.blue
    var body: some View {
        Text(text)
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(tint)
            .padding(.horizontal, 9).padding(.vertical, 5)
            .background(tint.opacity(0.12), in: Capsule())
            .overlay(Capsule().strokeBorder(tint.opacity(0.18), lineWidth: 0.8))
    }
}