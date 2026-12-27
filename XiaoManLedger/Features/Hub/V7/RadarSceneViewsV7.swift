import SwiftUI
import UIKit

// MARK: - v7.0 订阅与固定支出雷达 2.0

struct SubscriptionRadarV7View: View {
    @Environment(LedgerStore.self) private var store
    @State private var reminderDays = 3
    @State private var expandedId: String?
    @State private var copied = false

    private var report: SubscriptionRadarReportV7 {
        SubscriptionRadarV7.analyze(data: store.data, reminderDays: reminderDays)
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("订阅雷达 2.0")
                    V7Intro(emoji: "📡", title: "订阅与固定支出雷达 2.0",
                            message: "自动识别隐藏订阅与试用，折算年费成本，追踪涨价历史，扣款前提醒，并生成可以照着做的取消清单。",
                            gradientIndex: 0)
                    overviewCard
                    reminderPicker
                    if report.items.isEmpty { emptyCard } else { itemListCard }
                    if !report.cancelChecklist.isEmpty { checklistCard }
                    tipCard
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var overviewCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "固定支出总览", trailingText: "\(report.items.count) 项")
                HStack(spacing: 8) {
                    V6MetricBox(title: "每月固定支出", value: Money.symbol(report.monthlyTotal), tint: XMColor.blue, caption: "年化 \(Money.symbol(report.annualTotal))")
                    V6MetricBox(title: "预计每年可省", value: Money.symbol(report.potentialAnnualSaving), tint: report.potentialAnnualSaving > 0 ? XMColor.green : XMColor.teal, caption: "闲置 / 涨价 / 试用")
                    V6MetricBox(title: "订阅健康分", value: "\(report.healthScore)", tint: report.healthScore >= 80 ? XMColor.green : XMColor.orange, caption: report.healthLabel)
                }
                HStack(spacing: 8) {
                    V6MetricBox(title: "即将扣款", value: "\(report.dueSoonCount)", tint: XMColor.red, caption: "\(reminderDays) 天内")
                    V6MetricBox(title: "涨价中", value: "\(report.priceUpCount)", tint: XMColor.orange, caption: "对比历史")
                    V6MetricBox(title: "试用 / 闲置", value: "\(report.trialCount + report.unusedCount)", tint: XMColor.purple, caption: "优先检查")
                }
                V6InfoBanner(icon: "📡", title: report.items.isEmpty ? "雷达待命" : (report.potentialAnnualSaving > 0 ? "发现省钱空间" : "订阅结构健康"),
                             message: report.summary, color: report.potentialAnnualSaving > 0 ? XMColor.orange : XMColor.blue)
            }
        }
    }

    private var reminderPicker: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "扣款前提醒", trailingText: "提前 \(reminderDays) 天高亮")
                HStack(spacing: 8) {
                    ForEach([1, 3, 7], id: \.self) { d in
                        V6ChipButton(title: "提前 \(d) 天", emoji: d == 1 ? "⏰" : (d == 3 ? "🔔" : "📅"), isSelected: reminderDays == d, tint: XMColor.blue) {
                            reminderDays = d
                        }
                    }
                    Spacer(minLength: 0)
                }
                Text("系统会在添加日 / 扣款日前按这里的阈值高亮「即将扣款」，所有计算在本机完成，不注册推送也能看到。")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(XMColor.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var emptyCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 10) {
                V7EmptyState(emoji: "📭", title: "还没有固定订阅", message: "在「分期与订阅 / 周期记账」里添加一个每月固定支出，雷达就会追踪扣款日、涨价和试用。")
                V7TipRow(index: "1", text: "连续两个月出现相同商户、相近金额的支出，雷达会自动识别为「隐藏订阅」。")
                V7TipRow(index: "2", text: "备注含「试用 / 体验 / 首月」的支出会自动进入试用到期提醒。")
            }
        }
    }

    private var itemListCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "订阅明细", trailingText: "点一项展开取消清单")
                ForEach(report.items) { item in
                    itemCard(item)
                }
            }
        }
    }

    private func itemCard(_ item: SubscriptionRadarItemV7) -> some View {
        let expanded = expandedId == item.id
        let color = V7RiskColor.color(item.risk)
        return VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .top, spacing: 10) {
                Text(item.emoji).font(.system(size: 22))
                    .frame(width: 42, height: 42)
                    .background(color.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(item.title)
                            .font(XMFont.rounded(14, weight: .bold))
                            .foregroundStyle(XMColor.textPrimary)
                            .lineLimit(1)
                        V6Tag(text: item.risk.title, color: color, emoji: item.risk.emoji)
                    }
                    Text("\(item.source) · \(item.nextChargeDate)\(item.daysUntilCharge >= 0 ? " · \(item.daysUntilCharge == 0 ? "今天扣款" : "\(item.daysUntilCharge) 天后")" : "")")
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(XMColor.textSecondary)
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(Money.symbol(item.monthlyCost))
                        .font(XMFont.amount(15, weight: .heavy))
                        .foregroundStyle(XMColor.blue)
                    Text("年化 \(Money.symbol(item.annualCost))")
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(XMColor.textTertiary)
                }
            }
            Text(item.historySummary)
                .font(.system(size: 11.8, weight: .medium))
                .foregroundStyle(XMColor.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Text("\(item.risk.emoji) \(item.action)")
                .font(.system(size: 12.2, weight: .semibold))
                .foregroundStyle(color)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                V7ActionChip(title: expanded ? "收起取消清单" : "查看取消清单", emoji: "🧹", tint: XMColor.blue) {
                    withAnimation(.easeInOut(duration: 0.18)) { expandedId = expanded ? nil : item.id }
                }
                V7ActionChip(title: "复制取消步骤", emoji: "📋", tint: XMColor.teal) {
                    UIPasteboard.general.string = "\(item.title) 取消清单\n" + item.cancelSteps.map { "· \($0)" }.joined(separator: "\n")
                    copied = true
                    Haptics.soft()
                    store.showToast("已复制「\(item.title)」取消步骤", style: .success)
                }
                Spacer(minLength: 0)
            }
            if expanded {
                VStack(alignment: .leading, spacing: 6) {
                    Text("照着做，取消自动续费：")
                        .font(XMFont.rounded(12.5, weight: .bold))
                        .foregroundStyle(XMColor.textPrimary)
                    ForEach(Array(item.cancelSteps.enumerated()), id: \.offset) { idx, step in
                        V7TipRow(index: "\(idx + 1)", text: step)
                    }
                    Text("提醒设置：扣款前 \(item.reminderDays) 天高亮 · 不想续费请至少提前 2 天操作。")
                        .font(.system(size: 11.2, weight: .medium))
                        .foregroundStyle(XMColor.textTertiary)
                }
                .padding(10)
                .background(Color.white.opacity(0.44), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
        .padding(11)
        .background(Color.white.opacity(0.44), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(color.opacity(0.20), lineWidth: 0.8))
    }

    private var checklistCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "本月取消 / 复核清单", trailingText: "\(report.cancelChecklist.count) 项")
                ForEach(Array(report.cancelChecklist.enumerated()), id: \.offset) { _, line in
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: "checkmark.circle").font(.system(size: 13, weight: .bold)).foregroundStyle(XMColor.blue).padding(.top, 2)
                        Text(line)
                            .font(.system(size: 12.2, weight: .medium))
                            .foregroundStyle(XMColor.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                V7ShareButton(title: "分享取消清单", emoji: "📤", text: "📡 我的订阅复核清单\n" + report.cancelChecklist.joined(separator: "\n") + "\n每月 \(Money.symbol(report.monthlyTotal)) · 预计每年可省 \(Money.symbol(report.potentialAnnualSaving))")
            }
        }
    }

    private var tipCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "订阅雷达 2.0 口径")
                V7TipRow(index: "1", text: "「固定订阅」来自周期记账；「隐藏订阅」来自连续至少 2 次同商户、相近金额的支出自动识别。")
                V7TipRow(index: "2", text: "涨价判定：最近一次价格相对首次价格变化 ≥ 5% 且上涨 ≥ 1 元。")
                V7TipRow(index: "3", text: "预计每年可省 = 疑似闲置年费 + 试用年费 + 涨价差额 × 12，仅为提示，请按实际需求取消。")
                V7TipRow(index: "4", text: "取消前截图保存「已取消」页面，避免平台仍然扣款。")
            }
        }
    }
}

// MARK: - v7.0 场景账本模板 2.0

struct SceneBooksV7View: View {
    @Environment(LedgerStore.self) private var store
    @State private var projects: [SceneProjectV7] = []
    @State private var kind: SceneKindV7 = .travel
    @State private var name = ""
    @State private var budgetText = ""
    @State private var membersText = ""
    @State private var note = ""
    @State private var selectedId: String?
    @State private var errorText: String?
    @State private var switchedNote: String?

    private var selectedProject: SceneProjectV7? {
        projects.first(where: { $0.id == selectedId }) ?? projects.first
    }

    private var report: SceneReportV7? {
        guard let p = selectedProject else { return nil }
        return SceneBooksV7.report(project: p, data: store.data)
    }

    private var projectBookMismatch: Bool {
        guard let p = selectedProject, let bid = p.bookId, !bid.isEmpty else { return false }
        return bid != store.activeBookId
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("场景账本 2.0")
                    V7Intro(emoji: "🎪", title: "场景账本模板 2.0",
                            message: "旅行、装修、婚礼、社团活动、副业、班级活动六套模板；项目预算、成员分摊、结项报告与分享文案一站完成。",
                            gradientIndex: 4)
                    templateCard
                    createCard
                    if !projects.isEmpty { projectListCard }
                    if let report, let p = selectedProject { reportCard(report, project: p) }
                    tipCard
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 130)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear {
            if projects.isEmpty { projects = SceneBooksV7.loadProjects() }
            if selectedId == nil { selectedId = projects.first?.id }
            if budgetText.isEmpty { budgetText = String(format: "%.0f", kind.defaultBudget) }
        }
    }

    private var templateCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "① 选择场景模板", trailingText: kind.emoji + " " + kind.title)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(SceneBooksV7.templates()) { t in
                            V6ChipButton(title: t.title, emoji: t.emoji, isSelected: kind == t, tint: Color(xmHex: t.colorHex)) {
                                kind = t
                                budgetText = String(format: "%.0f", t.defaultBudget)
                                errorText = nil
                            }
                        }
                    }
                    .padding(.horizontal, 2)
                }
                Text(kind.tagline)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(XMColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text("推荐分类：" + kind.suggestedCategories.map { store.data.categoryName($0) }.joined(separator: " / "))
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(XMColor.textTertiary)
            }
        }
    }

    private var createCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "② 创建项目账本", trailingText: "默认预算 \(Money.symbol(kind.defaultBudget))")
                field("项目名称（空 = \(kind.title)）", text: $name)
                HStack(spacing: 8) {
                    field("预算金额", text: $budgetText, keyboard: .decimalPad)
                    if kind.supportsMembers { field("成员（用逗号隔开，可空）", text: $membersText) }
                }
                field("备注（可空）", text: $note)
                if let errorText {
                    Text(errorText).font(.system(size: 12, weight: .semibold)).foregroundStyle(XMColor.orange)
                }
                if let switchedNote {
                    V6InfoBanner(icon: "✅", title: "已创建并切换账本", message: switchedNote, color: XMColor.green)
                }
                GlassPrimaryButton("创建场景账本并切换", systemImage: "plus.rectangle.on.folder.fill") {
                    createProject()
                }
                Text("创建后会新建一个同名独立账本并自动切换过去；在里边记的支出会实时进入下方结项报告。")
                    .font(.system(size: 11.2, weight: .medium))
                    .foregroundStyle(XMColor.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func field(_ placeholder: String, text: Binding<String>, keyboard: UIKeyboardType = .default) -> some View {
        TextField(placeholder, text: text)
            .keyboardType(keyboard)
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(XMColor.textPrimary)
            .padding(.horizontal, 11)
            .padding(.vertical, 9)
            .background(Color.white.opacity(0.58), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.white.opacity(0.72), lineWidth: 0.8))
    }

    private var projectListCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "我的项目", trailingText: "\(projects.count) 个")
                ForEach(projects) { p in
                    let active = p.bookId == store.activeBookId
                    Button {
                        selectedId = p.id
                        switchedNote = nil
                    } label: {
                        HStack(spacing: 10) {
                            Text(p.kind.emoji).font(.system(size: 20))
                                .frame(width: 40, height: 40)
                                .background(Color(xmHex: p.kind.colorHex).opacity(0.14), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                HStack(spacing: 5) {
                                    Text(p.name).font(XMFont.rounded(13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                                    if active { V6Tag(text: "当前账本", color: XMColor.green) }
                                }
                                Text("\(p.kind.title) · 预算 \(Money.symbol(p.budget)) · 成员 \(p.members.isEmpty ? "仅自己" : p.members.joined(separator: "、"))")
                                    .font(.system(size: 11.2, weight: .medium))
                                    .foregroundStyle(XMColor.textSecondary)
                                    .lineLimit(2)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: selectedId == p.id ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(selectedId == p.id ? XMColor.blue : XMColor.textTertiary)
                        }
                        .padding(10)
                        .background((selectedId == p.id ? XMColor.blue.opacity(0.10) : Color.white.opacity(0.42)), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func reportCard(_ r: SceneReportV7, project: SceneProjectV7) -> some View {
        V7Card {
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "③ \(r.title)", trailingText: project.closedAt == nil ? "进行中" : "已结项")
                if projectBookMismatch {
                    V6InfoBanner(icon: "🔀", title: "当前不在该项目账本",
                                 message: "结项报告读取的是当前账本「\(store.activeBook?.name ?? "当前账本")」的数据。切回「\(project.name)」账本可查看该项目真实支出。",
                                 color: XMColor.orange)
                    V7ActionChip(title: "切换到「\(project.name)」", emoji: "📂", tint: XMColor.blue) {
                        if let bid = project.bookId {
                            let err = store.switchBook(id: bid)
                            if let err { errorText = err } else { switchedNote = "已切换到「\(project.name)」"; Haptics.success() }
                        }
                    }
                }
                HStack(spacing: 8) {
                    V6MetricBox(title: "项目预算", value: Money.symbol(r.budget), tint: XMColor.blue)
                    V6MetricBox(title: "已花", value: Money.symbol(r.spent), tint: r.isOverBudget ? XMColor.red : XMColor.teal, caption: "\(r.txCount) 笔")
                    V6MetricBox(title: "结余", value: Money.symbol(r.remaining), tint: r.isOverBudget ? XMColor.red : XMColor.green, caption: r.isOverBudget ? "已超预算" : "剩余预算")
                }
                V6ProgressRow(title: "预算使用进度", leading: "\(Int((r.progress * 100).rounded()))%", trailing: r.isOverBudget ? "超支" : "可控",
                              progress: min(1, r.progress), tint: r.isOverBudget ? XMColor.red : XMColor.blue)
                V6InfoBanner(icon: r.isOverBudget ? "⚠️" : "🎯", title: r.isOverBudget ? "预算超支" : "项目摘要", message: r.summary,
                             color: r.isOverBudget ? XMColor.orange : XMColor.blue)
                if !r.categoryLines.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("分项占比").font(XMFont.rounded(13, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                        ForEach(r.categoryLines) { line in
                            V6ProgressRow(title: line.name, leading: Money.symbol(line.amount), trailing: "\(Int((line.ratio * 100).rounded()))%",
                                          progress: line.ratio, tint: XMColor.blue)
                        }
                    }
                }
                if !r.memberShares.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("成员分摊").font(XMFont.rounded(13, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                        ForEach(r.memberShares) { s in
                            HStack {
                                Text(s.name).font(XMFont.rounded(13, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                                Spacer()
                                Text("垫付 \(Money.symbol(s.paid)) · 应承担 \(Money.symbol(s.share))")
                                    .font(.system(size: 11.5, weight: .medium))
                                    .foregroundStyle(XMColor.textSecondary)
                                Text(s.statusText)
                                    .font(.system(size: 11.5, weight: .bold))
                                    .foregroundStyle(s.balance >= 0 ? XMColor.green : XMColor.orange)
                            }
                            .padding(9)
                            .background(Color.white.opacity(0.44), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                    }
                }
                HStack(spacing: 8) {
                    V7ShareButton(title: "分享结项文案", emoji: "📤", text: r.shareText)
                    V7ActionChip(title: project.closedAt == nil ? "标记结项" : "重新开启", emoji: project.closedAt == nil ? "🏁" : "🔄", tint: XMColor.teal) {
                        toggleClosed(project)
                    }
                }
            }
        }
    }

    private var tipCard: some View {
        V7Card {
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "场景账本 2.0 说明")
                V7TipRow(index: "1", text: "成员分摊按人数平均承担；在流水备注里写上成员名字（如「小明·门票」）会自动算作该成员垫付。")
                V7TipRow(index: "2", text: "结项报告读取当前账本的全部支出，跨账本时先点「切换到该项目」再查看。")
                V7TipRow(index: "3", text: "副业账本建议同时记录收入与成本，年终用「年度消费故事 2.0」复盘利润。")
            }
        }
    }

    private func createProject() {
        errorText = nil
        switchedNote = nil
        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = trimmedName.isEmpty ? kind.title : trimmedName
        let budget = max(0, Double(budgetText.trimmingCharacters(in: .whitespacesAndNewlines)) ?? kind.defaultBudget)
        let members = parseMembers(membersText)
        let err = store.addBook(name: finalName, icon: kind.emoji, colorHex: kind.colorHex, scene: nil)
        if let err {
            errorText = err
            return
        }
        let project = SceneBooksV7.createProject(name: finalName, kind: kind, budget: budget,
                                                 bookId: store.activeBookId, members: members, note: note)
        projects.insert(project, at: 0)
        SceneBooksV7.saveProjects(projects)
        selectedId = project.id
        name = ""
        membersText = ""
        note = ""
        switchedNote = "「\(project.name)」已创建并切换到新账本，开始记第一笔吧。"
        Haptics.success()
        store.showToast("场景账本「\(project.name)」已创建", style: .success)
    }

    private func parseMembers(_ raw: String) -> [String] {
        let separators = CharacterSet(charactersIn: ",，、;； \n\t")
        return raw.components(separatedBy: separators).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
    }

    private func toggleClosed(_ project: SceneProjectV7) {
        guard let idx = projects.firstIndex(where: { $0.id == project.id }) else { return }
        projects[idx].closedAt = projects[idx].closedAt == nil ? Date() : nil
        SceneBooksV7.saveProjects(projects)
        Haptics.soft()
        store.showToast(projects[idx].closedAt == nil ? "项目已重新开启" : "项目已结项，可分享结项报告", style: .success)
    }
}