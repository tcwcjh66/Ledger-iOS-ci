import SwiftUI

// MARK: - v5.0 性能与无障碍中心：压力测试 / 本地诊断日志 / 大字与减弱动效

struct PerformanceCenterV5View: View {
    @Environment(LedgerStore.self) private var store
    @AppStorage("xm.a11y.reduceMotion") private var reduceMotion = false
    @AppStorage("xm.a11y.largeText") private var largeText = false
    @AppStorage("xm.a11y.boldText") private var boldText = false
    @AppStorage("xm.a11y.reduceTransparency") private var reduceTransparency = false
    @Environment(\.colorSchemeContrast) private var systemContrast
    @State private var currentBench: PerformanceBenchmarkV5?
    @State private var stressBench: PerformanceBenchmarkV5?
    @State private var stress100Result: PerformanceBudgetResultV73?
    @State private var healthReport: DataHealthReportV73?
    @State private var healthMessage: String?
    @State private var events: [DiagnosticEventV5] = []
    @State private var running = false

    private var dataSizeText: String {
        let bytes = store.exportJSON()?.count ?? 0
        if bytes >= 1024 * 1024 { return String(format: "%.2f MB", Double(bytes) / 1024 / 1024) }
        if bytes >= 1024 { return String(format: "%.1f KB", Double(bytes) / 1024) }
        return "\(bytes) B"
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("性能与体验")
                    overviewCard
                    benchCard
                    dataHealthCard
                    stressCard
                    a11yCard
                    diagnosticsCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            if currentBench == nil {
                currentBench = LedgerFastAggregate.benchmark(data: store.data, label: "当前账本")
            }
            if healthReport == nil {
                healthReport = store.dataHealthReportV73()
            }
            events = DiagnosticsV5.events()
        }
    }

    private var overviewCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                MascotOrb(emoji: "⚡️", size: 46, gradientIndex: 3)
                VStack(alignment: .leading, spacing: 3) {
                    Text("账本健康状态").font(XMFont.rounded(17, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    Text("单遍聚合引擎 · 深色模式 · 动态字体 · VoiceOver").font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                }
                Spacer()
            }
            HStack(spacing: 8) {
                statBox("交易笔数", "\(store.data.transactions.count)", XMColor.blue)
                statBox("账本体积", dataSizeText, XMColor.purple)
                statBox("分类数", "\(store.data.categories.count)", XMColor.teal)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var benchCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "实时性能基准", trailingText: "1 万笔目标 < 800ms")
            if let b = currentBench {
                benchmarkRow(b)
            } else {
                Text("正在测量…").font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            }
            Button {
                currentBench = LedgerFastAggregate.benchmark(data: store.data, label: "当前账本")
            } label: {
                Label("重新测量当前账本", systemImage: "gauge.with.needle")
                    .font(.system(size: 13, weight: .bold)).foregroundStyle(XMColor.blue)
                    .frame(maxWidth: .infinity).padding(.vertical, 10)
                    .background(Color.white.opacity(0.6), in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var dataHealthCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "数据健康检查", trailingText: healthReport.map { "\($0.score) 分" } ?? "待检查")
            if let report = healthReport {
                HStack(spacing: 8) {
                    statBox("健康分", "\(report.score)", report.score >= 85 ? XMColor.green : XMColor.orange)
                    statBox("可修复", "\(report.fixableCount)", XMColor.blue)
                    statBox("问题类", "\(report.allFindingCount)", XMColor.purple)
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("perf.health.summary")
                Text(report.summary)
                    .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
                Text("数据指纹 \(DataHealthV73.fingerprint(store.data))")
                    .font(.system(size: 11, weight: .semibold, design: .monospaced)).foregroundStyle(XMColor.textTertiary)
                    .accessibilityIdentifier("perf.health.fingerprint")
                if let msg = healthMessage {
                    Text(msg).font(.system(size: 12, weight: .semibold)).foregroundStyle(XMColor.blue)
                        .accessibilityIdentifier("perf.health.message")
                }
            }
            GlassPrimaryButton("一键体检并修复", systemImage: "cross.case.fill", accessibilityID: "perf.health.repair") {
                let msg = store.repairDataHealthV73()
                healthMessage = msg
                healthReport = store.dataHealthReportV73()
                currentBench = LedgerFastAggregate.benchmark(data: store.data, label: "当前账本")
                events = DiagnosticsV5.events()
                Haptics.success()
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var stressCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "10,000 笔压力测试", trailingText: stressBench == nil ? "未运行" : "已完成")
            Text("在内存中生成 10,000 笔跨 365 天的交易（不会写入你的账本），验证单遍聚合、分类统计与月度汇总的流畅度。")
                .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
            if let b = stressBench { benchmarkRow(b) }
            GlassPrimaryButton(running ? "压力测试中…" : "运行 10,000 笔压力测试", systemImage: "bolt.fill", accessibilityID: "perf.stress.run", isEnabled: !running) {
                runStress()
            }
            Button {
                stress100Result = store.runStress100kV73()
                events = DiagnosticsV5.events()
            } label: {
                Label("运行 100,000 笔极限压测", systemImage: "flame.fill")
                    .font(.system(size: 13, weight: .bold)).foregroundStyle(XMColor.orange)
                    .frame(maxWidth: .infinity).padding(.vertical, 10)
                    .background(Color.white.opacity(0.6), in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("perf.stress100k")
            if let r = stress100Result {
                Text(r.summary).font(.system(size: 12.5, weight: .bold)).foregroundStyle(r.passed ? XMColor.green : XMColor.orange)
                    .accessibilityIdentifier("perf.stress100k.result")
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func benchmarkRow(_ b: PerformanceBenchmarkV5) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(b.label).font(XMFont.rounded(14, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Text(b.passed ? "✅ 通过" : "⚠️ 偏慢")
                    .font(.system(size: 12, weight: .bold)).foregroundStyle(b.passed ? XMColor.green : XMColor.orange)
            }
            HStack(spacing: 8) {
                statBox("耗时", String(format: "%.2f ms", b.elapsedMs), b.passed ? XMColor.green : XMColor.orange)
                statBox("处理笔数", "\(b.txCount)", XMColor.blue)
                statBox("分类命中", "\(b.categoryCount)", XMColor.purple)
            }
            ProgressView(value: min(1, b.elapsedMs / max(1, b.budgetMs)))
                .tint(b.passed ? XMColor.green : XMColor.orange)
            Text("预算上限 \(Int(b.budgetMs)) ms · 统计支出 \(Money.symbol(b.expense))").font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
        }
    }

    private var a11yCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "体验与无障碍", trailingText: "实时生效")
            Toggle(isOn: $reduceMotion) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("减弱动态效果").font(XMFont.rounded(14, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                    Text("减少背景极光与缩放动画，适合容易眩晕的用户").font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                }
            }
            .tint(XMColor.blue)
            .accessibilityIdentifier("perf.a11y.reduceMotion")
            Toggle(isOn: $largeText) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("大字模式").font(XMFont.rounded(14, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                    Text("整体放大系统动态字体，长辈也能轻松看清").font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                }
            }
            .tint(XMColor.blue)
            .accessibilityIdentifier("perf.a11y.largeText")
            Toggle(isOn: $reduceTransparency) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("降低透明度").font(XMFont.rounded(14, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                    Text("液态玻璃卡片改用实色白底，文字对比更清晰").font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                }
            }
            .tint(XMColor.blue)
            .accessibilityIdentifier("perf.a11y.reduceTransparency")
            Toggle(isOn: $boldText) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("粗体文字").font(XMFont.rounded(14, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                    Text("全局加粗文字笔画，低视力用户更容易辨认").font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                }
            }
            .tint(XMColor.blue)
            .accessibilityIdentifier("perf.a11y.boldText")
            HStack(spacing: 8) {
                tag("深色模式已适配", "moon.fill", XMColor.indigo)
                tag("动态字体 1.28x", "textformat.size", XMColor.teal)
                tag("VoiceOver 标签", "accessibility", XMColor.purple)
                tag(systemContrast == .increased ? "已开启高对比度描边" : "高对比度跟随系统", "circle.lefthalf.filled", XMColor.blue)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var diagnosticsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "本地诊断日志", trailingText: "\(events.count) 条")
            Text("记录启动异常、压力测试、数据修复等非致命事件，只保存在本机，可一键导出给开发者排查。")
                .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).fixedSize(horizontal: false, vertical: true)
            if events.isEmpty {
                Text("暂无诊断记录，账本运行平稳 🫧").font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
            } else {
                ForEach(events.prefix(6)) { e in
                    HStack(alignment: .top, spacing: 8) {
                        Text(categoryEmoji(e.category)).font(.system(size: 15))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(e.message).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.textPrimary).lineLimit(2)
                            Text(e.date.formatted(date: .abbreviated, time: .shortened)).font(.system(size: 10.5, weight: .medium)).foregroundStyle(XMColor.textTertiary)
                        }
                        Spacer()
                    }
                    if e.id != events.prefix(6).last?.id { Divider().opacity(0.3) }
                }
            }
            HStack(spacing: 8) {
                Button {
                    DiagnosticsV5.record(category: "selfcheck", message: "手动自检：交易 \(store.data.transactions.count) 笔，体积 \(dataSizeText)")
                    events = DiagnosticsV5.events()
                    store.showToast("已记录自检事件", style: .success)
                } label: {
                    Label("记录自检", systemImage: "plus.circle.fill")
                        .font(.system(size: 13, weight: .bold)).foregroundStyle(XMColor.blue)
                        .frame(maxWidth: .infinity).padding(.vertical, 10)
                        .background(Color.white.opacity(0.65), in: Capsule())
                }
                .buttonStyle(.plain)
                ShareLink(item: DiagnosticsV5.exportText()) {
                    Label("导出日志", systemImage: "square.and.arrow.up")
                        .font(.system(size: 13, weight: .bold)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity).padding(.vertical, 10)
                        .background(XMColor.heroGradient, in: Capsule())
                }
                .buttonStyle(.plain)
                Button {
                    DiagnosticsV5.clear()
                    events = []
                    store.showToast("诊断日志已清空", style: .info)
                } label: {
                    Image(systemName: "trash.fill").font(.system(size: 13, weight: .bold)).foregroundStyle(XMColor.red)
                        .frame(width: 42, height: 40).background(Color.white.opacity(0.65), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("导出脱敏日志")
                .accessibilityIdentifier("perf.diagnostics.export")
            }
            Label("诊断导出会自动脱敏金额、手机号、邮箱与卡号；未发现敏感信息时保持原样。", systemImage: "checkmark.shield.fill")
                .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            Label("已内置 PrivacyInfo.xcprivacy 隐私清单：声明不追踪、仅使用 UserDefaults（CA92.1）。", systemImage: "checkmark.seal.fill")
                .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func tag(_ text: String, _ icon: String, _ color: Color) -> some View {
        HStack(spacing: 4) {
            Image(systemName: icon).font(.system(size: 10, weight: .bold))
            Text(text).font(.system(size: 10.5, weight: .semibold))
        }
        .foregroundStyle(color).padding(.horizontal, 8).padding(.vertical, 5)
        .background(color.opacity(0.12), in: Capsule())
    }

    private func statBox(_ label: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            Text(value).font(XMFont.amount(14, weight: .bold)).foregroundStyle(color).minimumScaleFactor(0.6).lineLimit(1)
        }
        .padding(9).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.55), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func categoryEmoji(_ c: String) -> String {
        switch c {
        case "crash": return "🛟"
        case "bench": return "⚡️"
        case "selfcheck": return "🩺"
        default: return "📝"
        }
    }

    private func runStress() {
        running = true
        DispatchQueue.main.async {
            let data = LedgerFastAggregate.makeStressData(count: 10_000)
            let bench = LedgerFastAggregate.benchmark(data: data, label: "10,000 笔压力测试", budgetMs: 800)
            stressBench = bench
            DiagnosticsV5.record(category: "bench", message: "压力测试 10,000 笔：\(String(format: "%.2f", bench.elapsedMs)) ms，\(bench.passed ? "通过" : "偏慢")")
            events = DiagnosticsV5.events()
            running = false
            store.showToast(bench.passed ? "压力测试通过：\(String(format: "%.2f", bench.elapsedMs)) ms" : "压力测试完成但偏慢", style: bench.passed ? .success : .info)
            Haptics.success()
        }
    }
}