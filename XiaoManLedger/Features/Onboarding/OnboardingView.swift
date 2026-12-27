import SwiftUI

/// 首次使用向导：3 步完成昵称、月预算，并引导记下第一笔。
struct OnboardingView: View {
    @Environment(LedgerStore.self) private var store
    @Environment(UIRouter.self) private var router
    let onDone: () -> Void

    @State private var step = 0
    @State private var nickname = ""
    @State private var budgetText = "2000"
    @FocusState private var nameFocused: Bool

    private let presets: [Int] = [1500, 2000, 3000, 5000]

    var body: some View {
        ZStack {
            AuroraBackground()
            VStack(spacing: 18) {
                Spacer(minLength: 24)
                progressDots
                Spacer(minLength: 4)
                Group {
                    switch step {
                    case 0: welcomeStep
                    case 1: budgetStep
                    default: readyStep
                    }
                }
                .transition(.asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                        removal: .move(edge: .leading).combined(with: .opacity)))
                Spacer(minLength: 20)
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 14)
        }
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .onAppear {
            nickname = store.settings.nickname == "Ledger 用户" ? "" : store.settings.nickname
            let current = Int(store.settings.totalBudget)
            budgetText = current > 0 ? String(current) : "2000"
        }
    }

    private var progressDots: some View {
        HStack(spacing: 7) {
            ForEach(0..<3, id: \.self) { i in
                Capsule()
                    .fill(i == step ? XMColor.blue : XMColor.blue.opacity(0.18))
                    .frame(width: i == step ? 24 : 8, height: 8)
                    .animation(.spring(response: 0.35, dampingFraction: 0.8), value: step)
            }
            Spacer()
            Button("跳过") { finish(addFirst: false) }
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(XMColor.textSecondary)
                .buttonStyle(.plain)
        }
        .padding(.horizontal, 4)
    }

    private var welcomeStep: some View {
        VStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 32, style: .continuous)
                    .fill(LinearGradient(colors: [.white.opacity(0.95), Color(red: 0.80, green: 0.92, blue: 1.0)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: 118, height: 118)
                    .overlay(RoundedRectangle(cornerRadius: 32, style: .continuous).strokeBorder(.white.opacity(0.9), lineWidth: 1.5))
                    .shadow(color: XMColor.blue.opacity(0.22), radius: 20, y: 10)
                Text("📘").font(.system(size: 56))
            }
            Text("欢迎来到 Ledger").font(XMFont.rounded(28, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
            Text("清爽、离线、有温度的个人账本。\n先花 20 秒，把它调成你喜欢的样子。")
                .font(.system(size: 14.5, weight: .medium))
                .foregroundStyle(XMColor.textSecondary)
                .multilineTextAlignment(.center)
                .lineSpacing(4)

            VStack(alignment: .leading, spacing: 7) {
                Text("怎么称呼你？").font(.system(size: 13, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                TextField("输入昵称（可留空）", text: $nickname)
                    .font(XMFont.rounded(17, weight: .bold))
                    .foregroundStyle(XMColor.textPrimary)
                    .focused($nameFocused)
                    .submitLabel(.next)
                    .onSubmit { next() }
                    .padding(.horizontal, 15).padding(.vertical, 14)
                    .background(Color.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.9), lineWidth: 1))
            }
            .padding(.top, 8)

            GlassPrimaryButton("下一步") { next() }
                .padding(.top, 4)
        }
        .padding(20)
        .glassCard(radius: 30)
    }

    private var budgetStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Text("🎯").font(.system(size: 32))
                VStack(alignment: .leading, spacing: 2) {
                    Text("设置每月预算").font(XMFont.rounded(22, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                    Text("只用于进度提醒，随时可以在预算页修改").font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                }
            }
            HStack(spacing: 8) {
                Text("¥").font(XMFont.rounded(30, weight: .heavy)).foregroundStyle(XMColor.blue)
                TextField("0", text: $budgetText)
                    .font(XMFont.rounded(38, weight: .heavy).monospacedDigit())
                    .foregroundStyle(XMColor.textPrimary)
                    .keyboardType(.numberPad)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .background(Color.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.9), lineWidth: 1))

            HStack(spacing: 8) {
                ForEach(presets, id: \.self) { v in
                    Button {
                        budgetText = String(v)
                        Haptics.tap()
                    } label: {
                        Text("¥\(v)")
                            .font(XMFont.rounded(13.5, weight: .bold))
                            .foregroundStyle(budgetText == String(v) ? .white : XMColor.blue)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(budgetText == String(v) ? AnyShapeStyle(XMColor.blue) : AnyShapeStyle(XMColor.blue.opacity(0.10)), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            Text("建议填每月固定开销 + 一点弹性空间；不确定就先用 ¥2000。")
                .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)

            HStack(spacing: 10) {
                Button("上一步") { back() }
                    .font(XMFont.rounded(15, weight: .bold)).foregroundStyle(XMColor.textSecondary)
                    .padding(.vertical, 14).frame(maxWidth: .infinity)
                    .glassCard(radius: 20)
                    .buttonStyle(.plain)
                GlassPrimaryButton("下一步") { next() }
            }
            .padding(.top, 4)
        }
        .padding(20).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 30)
    }

    private var readyStep: some View {
        VStack(spacing: 14) {
            Text("✨").font(.system(size: 50))
            Text("准备好了，\(displayName)").font(XMFont.rounded(25, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
            VStack(spacing: 10) {
                summaryRow(icon: "🙂", title: "昵称", value: displayName)
                summaryRow(icon: "🎯", title: "月度预算", value: parsedBudget > 0 ? Money.symbol(parsedBudget) : "暂不设置")
                summaryRow(icon: "🔒", title: "数据位置", value: "只存在本机")
            }
            .padding(14).glassCard(radius: 22)
            Text("先记一笔试试：选分类、输金额、点保存，3 秒完成。")
                .font(.system(size: 13, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                .multilineTextAlignment(.center)
            GlassPrimaryButton("记下第一笔", systemImage: "plus.circle.fill") { finish(addFirst: true) }
            Button("先自己逛逛") { finish(addFirst: false) }
                .font(.system(size: 13.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                .buttonStyle(.plain)
        }
        .padding(20).frame(maxWidth: .infinity).glassCard(radius: 30)
    }

    private func summaryRow(icon: String, title: String, value: String) -> some View {
        HStack(spacing: 10) {
            Text(icon).font(.system(size: 18))
            Text(title).font(.system(size: 14, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
            Spacer()
            Text(value).font(XMFont.rounded(14.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
        }
    }

    private var displayName: String {
        let t = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "记账新手" : String(t.prefix(12))
    }

    private var parsedBudget: Double {
        Double(budgetText.filter { $0.isNumber }) ?? 0
    }

    private func back() {
        withAnimation(.spring(response: 0.4, dampingFraction: 0.86)) { step = max(0, step - 1) }
    }

    private func next() {
        if step == 0 {
            let t = nickname.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { store.setNickname(String(t.prefix(12))) }
            nameFocused = false
        } else if step == 1 {
            if parsedBudget > 0 { store.setTotalBudget(parsedBudget) }
        }
        Haptics.soft()
        withAnimation(.spring(response: 0.4, dampingFraction: 0.86)) { step = min(2, step + 1) }
    }

    private func finish(addFirst: Bool) {
        if step >= 1, parsedBudget > 0 { store.setTotalBudget(parsedBudget) }
        if !nickname.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            store.setNickname(String(nickname.trimmingCharacters(in: .whitespacesAndNewlines).prefix(12)))
        }
        onDone()
        if addFirst {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
                router.presentAdd()
            }
        }
    }
}