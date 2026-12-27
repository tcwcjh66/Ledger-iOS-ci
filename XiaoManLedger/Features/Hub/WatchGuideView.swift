import SwiftUI

// MARK: - Apple Watch 伴侣说明（源码在工程 WatchApp/ 目录）

struct WatchGuideView: View {
    private let features: [(String, String, String)] = [
        ("⌚️", "手腕记账", "抬腕三秒记一笔：金额快捷键盘 + 常用分类（餐饮 / 交通 / 购物 / 日用）"),
        ("💧", "预算进度环", "表盘 Complication 圆环实时显示本月预算使用率与剩余日均"),
        ("📈", "本月概览", "本月已花、收入、预算剩余一眼看清，和 iPhone 实时同步"),
        ("🎯", "存钱目标", "查看目标进度，随时存入一笔零花钱")
    ]

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("Apple Watch")
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 12) {
                            MascotOrb(emoji: "⌚️", size: 54, gradientIndex: 4)
                            VStack(alignment: .leading, spacing: 3) {
                                Text("Ledger for watchOS").font(XMFont.rounded(20, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                                Text("watchOS 10+ · SwiftUI · 与 iPhone 通过 WatchConnectivity 同步账本快照")
                                    .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                            }
                        }
                    }
                    .padding(16).frame(maxWidth: .infinity, alignment: .leading)
                    .glassCard(radius: 26, tint: XMColor.mint.opacity(0.10))

                    VStack(spacing: 10) {
                        ForEach(Array(features.enumerated()), id: \.offset) { pair in
                            let f = pair.element
                            HStack(spacing: 12) {
                                Text(f.0).font(.system(size: 24))
                                    .frame(width: 46, height: 46)
                                    .background(XMColor.funGradients[pair.offset % XMColor.funGradients.count].opacity(0.55), in: RoundedRectangle(cornerRadius: 15, style: .continuous))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(f.1).font(XMFont.rounded(15.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                                    Text(f.2).font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(12).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("如何启用").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                        step(1, "把工程根目录的 `WatchApp/LedgerWatch/` 拖进 Xcode 工程（或 File → New → Target → watchOS App，名字 LedgerWatch）。")
                        step(2, "向 Watch 与 iPhone 两个 target 同时加入 `Shared/LedgerShared.swift` 与 `WatchApp/LedgerWatch/WatchPayload.swift`。")
                        step(3, "iPhone 端在 `XiaoManLedgerApp` 的 Watch 同步管理器里调用 `WatchSyncManager.shared.push(store:)`，手表端即可实时看到本月数据并快速记账。")
                        step(4, "免费 Apple ID 无法在真机安装 Watch App（需付费账号）；模拟器可直接预览，源码已按 watchOS 10+ 编写并通过语法检查。")
                    }
                    .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text("\(n)").font(XMFont.rounded(12, weight: .heavy)).foregroundStyle(.white)
                .frame(width: 24, height: 24).background(XMColor.funGradients[n % XMColor.funGradients.count], in: Circle())
            Text(text).font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(3)
        }
    }
}
