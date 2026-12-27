import SwiftUI

// MARK: - v3.3 真实年化利率（IRR）计算器：看清分期手续费到底有多贵

struct InstallmentCalcView: View {
    enum InputMode: String, CaseIterable, Identifiable {
        case monthly, fee
        var id: String { rawValue }
        var title: String { self == .monthly ? "按每期还款" : "按总手续费" }
    }

    @State private var mode: InputMode = .fee
    @State private var principalText = "5000"
    @State private var monthsText = "12"
    @State private var valueText = ""        // 每期还款额 或 总手续费
    @State private var isMonthlyRate = false
    @State private var rateText = "0.75"      // 月费率 %

    private var months: Int { max(1, min(120, Int(monthsText) ?? 12)) }
    private var principal: Double { max(0, Double(principalText) ?? 0) }

    private var cost: InstallmentCost? {
        if isMonthlyRate {
            return FinanceTools.planFromMonthlyRate(principal: principal, monthlyRatePercent: Double(rateText) ?? 0, months: months)
        }
        if mode == .monthly {
            return FinanceTools.installmentCost(principal: principal, monthlyPayment: Double(valueText) ?? 0, months: months)
        }
        return FinanceTools.installmentCostFromFee(principal: principal, totalFee: Double(valueText) ?? 0, months: months)
    }

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("真实利率计算器")
                    introCard
                    inputCard
                    if let cost = cost { resultCard(cost) } else { hintCard }
                    presetCard
                    formulaCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private var introCard: some View {
        HStack(alignment: .top, spacing: 12) {
            MascotOrb(emoji: "🧮", size: 44, gradientIndex: 4)
            VStack(alignment: .leading, spacing: 3) {
                Text("别再被「月费率 0.75%」骗了").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Text("分期每期都在还本金，但手续费常按全额计算。这里用 IRR 内部收益率算法估算真实年化，帮你判断分期到底多花多少钱。全程离线计算。")
                    .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(3)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var inputCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            GlassSegmented(options: InputMode.allCases.map { ($0, $0.title) }, selection: $mode)
            HStack(spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("分期本金（元）").font(.system(size: 11.5, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                    HubField(placeholder: "比如 5000", text: $principalText, keyboard: .decimalPad)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text("期数（月）").font(.system(size: 11.5, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                    HubField(placeholder: "12", text: $monthsText, keyboard: .numberPad)
                }
                .frame(width: 110)
            }
            if mode == .monthly && !isMonthlyRate {
                VStack(alignment: .leading, spacing: 4) {
                    Text("每期还款额（元）").font(.system(size: 11.5, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                    HubField(placeholder: "比如 450", text: $valueText, keyboard: .decimalPad)
                }
            } else if !isMonthlyRate {
                VStack(alignment: .leading, spacing: 4) {
                    Text("一次性总手续费（元）").font(.system(size: 11.5, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                    HubField(placeholder: "比如 360（5000×0.6%×12）", text: $valueText, keyboard: .decimalPad)
                }
            }
            Toggle(isOn: $isMonthlyRate) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("按银行宣传的「月费率 %」计算").font(XMFont.rounded(14, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    Text("比如宣传页写「月费率 0.75%」，打开开关填 0.75 即可对比真实年化").font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                }
            }
            .tint(XMColor.blue)
            if isMonthlyRate {
                VStack(alignment: .leading, spacing: 4) {
                    Text("月费率（%）").font(.system(size: 11.5, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                    HubField(placeholder: "比如 0.75", text: $rateText, keyboard: .decimalPad)
                }
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private func resultCard(_ c: InstallmentCost) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("真实年化利率（IRR 复利口径）").font(.system(size: 12, weight: .bold)).foregroundStyle(.white.opacity(0.9))
                    Text(FinanceTools.formatPercent(c.effectiveAPR)).font(XMFont.amount(40, weight: .heavy)).foregroundStyle(.white)
                }
                Spacer()
                Text(c.isHighCost ? "⚠️ 偏高" : "👍 可接受")
                    .font(XMFont.rounded(12.5, weight: .heavy)).foregroundStyle(c.isHighCost ? Color(hex: 0xB45309) : Color(hex: 0x047857))
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(c.isHighCost ? Color(hex: 0xFFE4B5) : Color(hex: 0xC9F7E3), in: Capsule())
            }
            HStack(spacing: 8) {
                resPill("名义年化（单利）", FinanceTools.formatPercent(c.nominalAPR), "📄")
                resPill("月利率", FinanceTools.formatPercent(c.monthlyIRR * 100), "📆")
                resPill("总手续费/利息", Money.symbol(max(0, c.totalFee)), "💸")
            }
            HStack(spacing: 8) {
                resPill("每期还款", Money.symbol(c.monthlyPayment), "💳")
                resPill("总还款", Money.symbol(c.totalRepay), "🧾")
                resPill("期数", "\(c.months) 个月", "🗓️")
            }
            Text(makeVerdict(c)).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(.white.opacity(0.95)).lineSpacing(3)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(c.isHighCost ? AnyShapeStyle(LinearGradient(colors: [Color(hex: 0xFFB86B), Color(hex: 0xFF8A65), Color(hex: 0xF56E8C)], startPoint: .topLeading, endPoint: .bottomTrailing)) : AnyShapeStyle(XMColor.heroGradient), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.55), lineWidth: 1))
        .shadow(color: XMColor.blue.opacity(0.2), radius: 16, y: 8)
    }

    private func resPill(_ title: String, _ value: String, _ emoji: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("\(emoji) \(title)").font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.88)).lineLimit(1).minimumScaleFactor(0.75)
            Text(value).font(XMFont.amount(13.5, weight: .bold)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.65)
        }
        .padding(.horizontal, 8).padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.18), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func makeVerdict(_ c: InstallmentCost) -> String {
        if c.totalFee <= 0 { return "这笔分期没有额外手续费，相当于免息，记得按时还款就好～" }
        if c.isHighCost { return "真实年化已达 \(FinanceTools.formatPercent(c.effectiveAPR))，比看上去的「月费率」贵不少；如果不是必要消费，建议一次性付清或换更低费率的方式。" }
        return "这笔分期总成本 \(Money.symbol(c.totalFee))。如果这笔钱留在手里能赚到超过 \(FinanceTools.formatPercent(c.effectiveAPR)) 的收益，分期才划算。"
    }

    private var hintCard: some View {
        HStack(spacing: 10) {
            Text("🧐").font(.system(size: 20))
            Text("填入本金、期数和每期还款额（或总手续费），就能看到真实年化与总成本。").font(.system(size: 13, weight: .medium)).foregroundStyle(XMColor.textSecondary)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
    }

    private var presetCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("常见分期费率 · 一键对比").font(XMFont.rounded(15.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            Text("以下按宣传「月费率」换算成真实年化（以 ¥5,000 分 12 期为例），不同平台实际费率以账单为准。").font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
            ForEach([0.5, 0.6, 0.75, 1.0], id: \.self) { rate in
                let c = FinanceTools.planFromMonthlyRate(principal: 5000, monthlyRatePercent: rate, months: 12)
                HStack(spacing: 8) {
                    Text(String(format: "月费率 %.2f%%", rate)).font(XMFont.rounded(13.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    Spacer()
                    if let c {
                        Text("真实年化 \(FinanceTools.formatPercent(c.effectiveAPR))").font(XMFont.amount(13, weight: .heavy)).foregroundStyle(c.isHighCost ? XMColor.orange : XMColor.blue)
                        Text("多还 \(Money.symbol(c.totalFee))").font(.system(size: 11, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                    }
                }
                .padding(10).background(Color.white.opacity(0.5), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var formulaCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("计算口径说明").font(XMFont.rounded(14.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            Text("• 名义年化 = 总手续费 ÷ 本金 ÷ 期数 × 12（单利口径，也是商家常宣传的数字）。\n• 真实年化（IRR）= 让「放款 −本金」与每期还款现金流净现值为 0 的月利率，再按 (1+r)^12 − 1 换算为年化。\n• 例：¥5000 分 12 期、每月手续费 0.75%，看似一年 9%，真实年化约 16%+。\n• 结果仅供个人理财参考，不构成任何金融建议。")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(3)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }
}
