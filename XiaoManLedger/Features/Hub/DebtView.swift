import SwiftUI
import UIKit

// MARK: - 借还款台账 + AA 分账计算器

struct DebtView: View {
    enum Tab: Hashable { case lend, borrow, settled }

    @Environment(LedgerStore.self) private var store
    @State private var tab: Tab = .lend
    @State private var showAdd = false
    @State private var repayTarget: Debt?

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("借还款 / AA") {
                        GlassIconButton(systemImage: "plus", size: 38, tint: XMColor.blue) { showAdd = true }
                    }
                    summaryCard
                    DebtPlannerSection()
                    aaCard
                    listSection
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showAdd) { AddDebtSheet().environment(store) }
        .sheet(item: $repayTarget) { debt in RepaySheet(debt: debt).environment(store) }
    }

    private var summaryCard: some View {
        let lend = DebtEngine.total(store.debts, direction: .lend)
        let borrow = DebtEngine.total(store.debts, direction: .borrow)
        let net = DebtEngine.netReceivable(store.debts)
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                MascotOrb(emoji: "🤝", size: 44, gradientIndex: 2)
                VStack(alignment: .leading, spacing: 1) {
                    Text("净应收").font(XMFont.rounded(13, weight: .semibold)).foregroundStyle(.white.opacity(0.9))
                    Text(Money.symbol(net))
                        .font(XMFont.amount(34, weight: .heavy)).foregroundStyle(.white)
                    Text(net > 0 ? "别人一共欠我 \(Money.symbol(net))" : (net < 0 ? "我一共欠别人 \(Money.symbol(-net))" : "两不相欠，轻松！"))
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.9))
                }
                Spacer()
            }
            HStack(spacing: 10) {
                statPill(title: "借出未还", value: Money.symbol(lend), emoji: "📤")
                statPill(title: "借入未还", value: Money.symbol(borrow), emoji: "📥")
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            XMColor.heroGradient,
            in: RoundedRectangle(cornerRadius: 28, style: .continuous)
        )
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.55), lineWidth: 1))
        .shadow(color: XMColor.blue.opacity(0.22), radius: 16, y: 8)
    }

    private func statPill(title: String, value: String, emoji: String) -> some View {
        HStack(spacing: 6) {
            Text(emoji).font(.system(size: 14))
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.system(size: 10.5, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                Text(value).font(XMFont.amount(14, weight: .bold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(Color.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var aaCard: some View {
        AACard()
    }

    private var listSection: some View {
        let items: [Debt]
        switch tab {
        case .lend: items = store.debts.filter { $0.direction == .lend && !$0.settled }
        case .borrow: items = store.debts.filter { $0.direction == .borrow && !$0.settled }
        case .settled: items = DebtEngine.settled(store.debts)
        }
        return VStack(alignment: .leading, spacing: 10) {
            GlassSegmented(options: [(Tab.lend, "借出"), (Tab.borrow, "借入"), (Tab.settled, "已结清")],
                           selection: $tab)
            if items.isEmpty {
                EmptyStateView(icon: "🧾", title: "这里还没有记录", message: "点右上角「＋」记一笔借出或借入，聚会 AA 也可以直接算。")
            } else {
                VStack(spacing: 10) {
                    ForEach(items) { d in debtRow(d) }
                }
            }
        }
    }

    private func debtRow(_ d: Debt) -> some View {
        let color = d.direction == .lend ? XMColor.green : XMColor.orange
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Text(d.direction.emoji).font(.system(size: 22))
                    .frame(width: 42, height: 42)
                    .background(color.opacity(0.16), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(d.counterparty).font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary).lineLimit(1)
                    Text("\(d.direction.title) \(Money.symbol(d.amount))\(d.note.isEmpty ? "" : " · \(d.note)") · \(DateKey.dayLabel(d.dateKey))")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineLimit(1)
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 1) {
                    Text(d.settled ? "已结清" : Money.symbol(d.remaining))
                        .font(XMFont.amount(16, weight: .bold))
                        .foregroundStyle(d.settled ? XMColor.green : color)
                    if !d.settled {
                        Text(d.direction == .lend ? "待收回" : "待归还")
                            .font(.system(size: 11, weight: .medium)).foregroundStyle(XMColor.textTertiary)
                    }
                }
            }
            if !d.settled, let dueDays = DebtEngine.daysUntilDue(d, now: Date()) {
                HStack(spacing: 5) {
                    Image(systemName: dueDays < 0 ? "exclamationmark.triangle.fill" : "calendar").font(.system(size: 10, weight: .bold))
                    Text(dueDays < 0 ? "已逾期 \(-dueDays) 天（到期日 \(d.dueDateKey ?? "")）" : (dueDays == 0 ? "今天到期" : "\(dueDays) 天后到期 · \(d.dueDateKey ?? "")"))
                        .font(.system(size: 11, weight: .bold))
                }
                .foregroundStyle(dueDays <= 0 ? XMColor.red : XMColor.orange)
            }
            if !d.settled {
                TrackBar(progress: d.progress, tint: color, height: 6)
                HStack {
                    Text("已还 \(Money.symbol(d.paid))")
                        .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                    Spacer()
                    CandyButton(title: "还一笔", emoji: "💸", index: d.direction == .lend ? 1 : 2) { repayTarget = d }
                    Button {
                        store.deleteDebt(id: d.id)
                    } label: {
                        Image(systemName: "trash").font(.system(size: 12, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
                            .frame(width: 30, height: 30)
                    }
                    .buttonStyle(.plain)
                }
            } else {
                HStack {
                    Spacer()
                    Button {
                        store.deleteDebt(id: d.id)
                    } label: {
                        Text("删除记录").font(.system(size: 12, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }
}

// MARK: - AA 分账

struct AACard: View {
    @Environment(LedgerStore.self) private var store
    @State private var totalText = ""
    @State private var people = 2
    @State private var tipRate = 0.0
    @State private var iPaid = true
    @State private var note = ""
    @State private var poster: UIImage?

    private var total: Double { Double(totalText) ?? 0 }
    private var result: (perPerson: Double, othersOweMe: Double, grandTotal: Double) {
        AACalculator.split(total: total, people: people, tipRate: tipRate, iPaid: iPaid)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("🍕").font(.system(size: 20))
                Text("AA 分账").font(XMFont.rounded(17, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                FunPill(text: "聚餐神器", emoji: "✨", index: 2)
            }
            HubField(placeholder: "账单总额（元）", text: $totalText, keyboard: .decimalPad)
            HStack(spacing: 10) {
                Text("人数").font(.system(size: 13, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                Spacer()
                Button { people = max(1, people - 1) } label: {
                    Image(systemName: "minus.circle.fill").font(.system(size: 24)).foregroundStyle(XMColor.blue.opacity(people > 1 ? 1 : 0.35))
                }.buttonStyle(.plain)
                Text("\(people) 人").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary).frame(minWidth: 46)
                Button { people = min(30, people + 1) } label: {
                    Image(systemName: "plus.circle.fill").font(.system(size: 24)).foregroundStyle(XMColor.blue)
                }.buttonStyle(.plain)
            }
            HStack(spacing: 8) {
                ForEach([0.0, 0.05, 0.10, 0.15], id: \.self) { r in
                    Button {
                        tipRate = r
                    } label: {
                        Text(r == 0 ? "无小费" : "小费 \(Int(r * 100))%")
                            .font(XMFont.rounded(12, weight: .bold))
                            .foregroundStyle(tipRate == r ? .white : XMColor.textSecondary)
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(tipRate == r ? AnyShapeStyle(XMColor.funGradients[3]) : AnyShapeStyle(Color.white.opacity(0.5)), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            Toggle(isOn: $iPaid) {
                Text("是我垫付的（别人要还我）").font(.system(size: 13.5, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
            }
            .tint(XMColor.blue)
            HubField(placeholder: "备注，比如「天河火锅」", text: $note)

            if total > 0 {
                HStack(spacing: 10) {
                    resultBox(title: "每人应付", value: Money.symbol(result.perPerson), index: 0)
                    resultBox(title: iPaid ? "别人共欠我" : "我要还垫付人", value: Money.symbol(iPaid ? result.othersOweMe : result.perPerson), index: 1)
                }
                if iPaid && result.othersOweMe > 0 {
                    CandyButton(title: "记一笔 AA 应收", emoji: "🤝", index: 1) {
                        if let err = store.addAADebt(total: total, people: people, tipRate: tipRate, iPaid: iPaid, note: note.isEmpty ? "AA 分账" : note) {
                            store.showToast(err, style: .warning)
                        } else {
                            totalText = ""; note = ""
                        }
                    }
                }
                GlassSecondaryButton("生成分账海报 · 发给室友", systemImage: "photo.on.rectangle.angled") {
                    renderPoster()
                }
                if let poster {
                    Image(uiImage: poster).resizable().scaledToFit()
                        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.75), lineWidth: 1))
                    ShareLink(item: Image(uiImage: poster), preview: SharePreview("AA 分账 · \(note.isEmpty ? "聚餐" : note)", image: Image(uiImage: poster))) {
                        Label("分享 / 保存分账海报", systemImage: "square.and.arrow.up")
                            .font(XMFont.rounded(14, weight: .bold)).foregroundStyle(XMColor.blue)
                            .frame(maxWidth: .infinity).padding(.vertical, 10)
                            .background(Color.white.opacity(0.65), in: Capsule())
                    }.buttonStyle(.plain)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 26, tint: XMColor.peach.opacity(0.08))
    }

    private func renderPoster() {
        let p = AASplitPoster(total: total, people: people, tipRate: tipRate, iPaid: iPaid,
                              note: note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "AA 分账" : note,
                              perPerson: result.perPerson, othersOweMe: result.othersOweMe, grandTotal: result.grandTotal)
        let renderer = ImageRenderer(content: p.frame(width: 440, height: 620).environment(\.colorScheme, .light))
        renderer.scale = 3
        renderer.isOpaque = true
        poster = renderer.uiImage
        Haptics.success()
        store.showToast("分账海报已生成 🍕", style: .success)
    }

    private func resultBox(title: String, value: String, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
            Text(value).font(XMFont.amount(20, weight: .heavy)).foregroundStyle(XMColor.textPrimary).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(XMColor.funGradients[index % XMColor.funGradients.count].opacity(0.35), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }
}

// MARK: - 添加借还记录 / 还款

struct AddDebtSheet: View {
    @Environment(LedgerStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var direction: DebtDirection = .lend
    @State private var counterparty = ""
    @State private var amountText = ""
    @State private var note = ""
    @State private var hasDueDate = false
    @State private var dueDate = Date()

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text("记一笔借还").font(XMFont.rounded(22, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                        Spacer()
                        GlassIconButton(systemImage: "xmark", size: 36) { dismiss() }
                    }.padding(.top, 8)
                    GlassSegmented(options: [(DebtDirection.lend, "借出 · 别人欠我"), (DebtDirection.borrow, "借入 · 我欠别人")], selection: $direction)
                    HubField(placeholder: direction == .lend ? "借给谁了？" : "向谁借的？", text: $counterparty)
                    HubField(placeholder: "金额（元）", text: $amountText, keyboard: .decimalPad)
                    HubField(placeholder: "备注（可选）", text: $note)
                    Toggle(isOn: $hasDueDate) {
                        Text("设置到期日（可选）").font(.system(size: 14, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    }.tint(XMColor.blue)
                    if hasDueDate {
                        DatePicker("到期日", selection: $dueDate, displayedComponents: .date)
                            .font(.system(size: 14, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
                            .padding(12).glassCard(radius: 18)
                    }
                    GlassPrimaryButton("保存", systemImage: "checkmark.circle.fill", isEnabled: !counterparty.trimmingCharacters(in: .whitespaces).isEmpty && (Double(amountText) ?? 0) > 0) {
                        if let err = store.addDebt(counterparty: counterparty, direction: direction, amount: Double(amountText) ?? 0, note: note, dueDateKey: hasDueDate ? DateKey.key(from: dueDate) : nil) {
                            store.showToast(err, style: .warning)
                        } else { dismiss() }
                    }
                }
                .padding(.horizontal, 20).padding(.bottom, 30)
            }
        }
    }
}

struct RepaySheet: View {
    @Environment(LedgerStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    let debt: Debt
    @State private var amountText: String

    init(debt: Debt) {
        self.debt = debt
        _amountText = State(initialValue: TxDraft.text(from: debt.remaining))
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(debt.direction == .lend ? "收回一笔" : "归还一笔").font(XMFont.rounded(22, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                    Spacer()
                    GlassIconButton(systemImage: "xmark", size: 36) { dismiss() }
                }.padding(.top, 8)
                Text("\(debt.counterparty) · 剩余 \(Money.symbol(debt.remaining))")
                    .font(.system(size: 14, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                HubField(placeholder: "本次金额（元）", text: $amountText, keyboard: .decimalPad)
                HStack(spacing: 8) {
                    CandyButton(title: "还剩余全部", emoji: "💯", index: 3) { amountText = TxDraft.text(from: debt.remaining) }
                    CandyButton(title: "一半", emoji: "➗", index: 4) { amountText = TxDraft.text(from: Money.round2(debt.remaining / 2)) }
                }
                GlassPrimaryButton("确认", systemImage: "checkmark.circle.fill", isEnabled: (Double(amountText) ?? 0) > 0) {
                    if let err = store.repayDebt(id: debt.id, amount: Double(amountText) ?? 0) { store.showToast(err, style: .warning) } else { dismiss() }
                }
                Spacer()
            }
            .padding(.horizontal, 20)
        }
    }
}


// MARK: - AA 分账海报（440×620pt，3x = 1320×1860）

struct AASplitPoster: View {
    let total: Double
    let people: Int
    let tipRate: Double
    let iPaid: Bool
    let note: String
    let perPerson: Double
    let othersOweMe: Double
    let grandTotal: Double

    private let ink = Color(hex: 0x17335E)
    private let sub = Color(hex: 0x5F7699)

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0xFFFFFF), Color(hex: 0xEAF7FF), Color(hex: 0xD9F1FF)], startPoint: .top, endPoint: .bottom)
            Circle().fill(Color(hex: 0xFFE0B8).opacity(0.55)).frame(width: 260, height: 260).blur(radius: 54).offset(x: 160, y: -240)
            Circle().fill(Color(hex: 0xA9F7E0).opacity(0.5)).frame(width: 220, height: 220).blur(radius: 54).offset(x: -150, y: 250)
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("🍕 AA 分账单").font(.system(size: 24, weight: .black, design: .rounded)).foregroundStyle(ink)
                    Spacer()
                    Text("Ledger").font(.system(size: 15, weight: .heavy, design: .rounded)).foregroundStyle(Color(hex: 0x2B93F5))
                        .padding(.horizontal, 10).padding(.vertical, 5).background(Color.white.opacity(0.75), in: Capsule())
                }
                Text(note).font(.system(size: 17, weight: .bold, design: .rounded)).foregroundStyle(sub).lineLimit(1)
                VStack(alignment: .leading, spacing: 4) {
                    Text("每人应付").font(.system(size: 13, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.92))
                    Text(Money.symbol(perPerson)).font(.system(size: 48, weight: .heavy, design: .rounded).monospacedDigit()).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
                    Text("\(people) 人 · 总账单 \(Money.symbol(total))\(tipRate > 0 ? " · 小费 \(Int(tipRate * 100))%" : "")")
                        .font(.system(size: 13.5, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.94))
                }
                .padding(18).frame(maxWidth: .infinity, alignment: .leading)
                .background(LinearGradient(colors: [Color(hex: 0x6FD3FF), Color(hex: 0x4AAEFF), Color(hex: 0x8E9BFF)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
                .shadow(color: Color(hex: 0x3EA5FF).opacity(0.25), radius: 14, y: 8)

                VStack(spacing: 0) {
                    row("账单总额", Money.symbol(total))
                    Divider().overlay(Color.white.opacity(0.5))
                    row("小费（\(Int(tipRate * 100))%）", Money.symbol(max(0, grandTotal - total)))
                    Divider().overlay(Color.white.opacity(0.5))
                    row("吃饭人数", "\(people) 人")
                    Divider().overlay(Color.white.opacity(0.5))
                    row("合计应付", Money.symbol(grandTotal), bold: true)
                    Divider().overlay(Color.white.opacity(0.5))
                    row(iPaid ? "别人共欠我" : "我要还垫付人", Money.symbol(iPaid ? othersOweMe : perPerson), highlight: true)
                }
                .padding(.horizontal, 16).padding(.vertical, 6)
                .background(Color.white.opacity(0.78), in: RoundedRectangle(cornerRadius: 22, style: .continuous))

                HStack(spacing: 10) {
                    Text("🐳").font(.system(size: 26))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("小鲸鱼提醒：算清楚，友谊更长久").font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundStyle(ink)
                        Text("本地离线计算 · 不收集任何账单信息 · iOS 18–27").font(.system(size: 10.5, weight: .semibold, design: .rounded)).foregroundStyle(sub)
                    }
                }
                Spacer(minLength: 0)
                Text("由 Ledger 生成 · \(DateKey.todayKey())").font(.system(size: 11, weight: .bold, design: .rounded)).foregroundStyle(sub)
                    .frame(maxWidth: .infinity, alignment: .center)
            }
            .padding(26)
        }
    }

    private func row(_ title: String, _ value: String, bold: Bool = false, highlight: Bool = false) -> some View {
        HStack {
            Text(title).font(.system(size: 14, weight: .semibold, design: .rounded)).foregroundStyle(sub)
            Spacer()
            Text(value).font(.system(size: highlight ? 20 : 15, weight: .heavy, design: .rounded).monospacedDigit())
                .foregroundStyle(highlight ? Color(hex: 0x2B93F5) : ink)
        }
        .padding(.vertical, 10)
        .opacity(bold ? 1 : 1)
    }
}
