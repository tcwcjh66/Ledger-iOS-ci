import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct ProfileView: View {
    @Environment(LedgerStore.self) private var store
    @Environment(AppLockManager.self) private var appLock
    @Environment(FunStore.self) private var fun
    @Environment(UIRouter.self) private var router
    @AppStorage("xm.appearance") private var appearanceRaw: String = XMAppearance.system.rawValue
    @AppStorage(PrivacyTools.maskKey) private var privacyMask: Bool = false

    @State private var backupJSONURL: URL?
    @State private var backupCSVURL: URL?
    @State private var showImport = false
    @State private var showStatementImport = false
    @State private var showEncryptedExport = false
    @State private var showResetSampleConfirm = false
    @State private var showClearAllConfirm = false

    private let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "3.8.0"
    private let buildNumber = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "380"

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    header
                    statsCard
                    appearanceCard
                    preferencesCard
                    featuresCard
                    dataCard
                    widgetTipCard
                    aboutCard
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onAppear { refreshBackupFiles() }
        .onChange(of: store.data) { _, _ in refreshBackupFiles() }
        .sheet(isPresented: $showImport) {
            ImportBackupSheet()
                .environment(store).environment(fun).environment(router).environment(appLock)
        }
        .sheet(isPresented: $showStatementImport) {
            StatementImportView()
                .environment(store).environment(fun).environment(router).environment(appLock)
        }
        .sheet(isPresented: $showEncryptedExport) {
            EncryptedExportSheet()
                .environment(store).environment(fun).environment(router).environment(appLock)
        }
        .alert("重置示例数据？", isPresented: $showResetSampleConfirm) {
            Button("重置为示例数据", role: .destructive) { store.resetSample() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("当前账本会被示例数据替换，已有记录将丢失，请先导出备份。")
        }
        .alert("清空全部数据？", isPresented: $showClearAllConfirm) {
            Button("清空全部", role: .destructive) { store.clearSample() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("所有账单、存钱目标、周期规则与账户余额都会清空，分类保留，请先导出备份。")
        }
    }

    // MARK: 头部

    private var header: some View {
        HStack(spacing: 14) {
            ZStack {
                Circle()
                    .fill(XMColor.heroGradient)
                    .frame(width: 62, height: 62)
                    .overlay(Circle().strokeBorder(Color.white.opacity(0.6), lineWidth: 1))
                    .shadow(color: XMColor.blue.opacity(0.35), radius: 12, y: 6)
                Text(String(store.settings.nickname.prefix(1)))
                    .font(XMFont.rounded(26, weight: .heavy))
                    .foregroundStyle(.white)
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(store.settings.nickname)
                    .font(XMFont.rounded(24, weight: .heavy))
                    .foregroundStyle(XMColor.textPrimary)
                Text(store.settings.isSample ? "正在体验示例数据 · 随时可以清空开始记账" : "每一笔都算数，小得盈满")
                    .font(.system(size: 13))
                    .foregroundStyle(XMColor.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 4)
    }

    private var statsCard: some View {
        let now = Date()
        let days = Set(store.data.transactions.map(\.date)).count
        let streak = LedgerMath.streak(txs: store.data.transactions, now: now)
        return HStack(spacing: 0) {
            statItem("累计账单", "\(store.data.transactions.count)", "笔")
            Divider().frame(height: 30).overlay(XMColor.separator)
            statItem("记账天数", "\(days)", "天")
            Divider().frame(height: 30).overlay(XMColor.separator)
            statItem("连续记账", "\(streak)", "天")
        }
        .padding(.vertical, 14)
        .glassCard(radius: 24)
    }

    private func statItem(_ title: String, _ value: String, _ unit: String) -> some View {
        VStack(spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value).font(XMFont.amount(20, weight: .heavy)).foregroundStyle(XMColor.textPrimary)
                Text(unit).font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textTertiary)
            }
            Text(title).font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary)
        }
        .frame(maxWidth: .infinity)
    }

    // MARK: 外观

    private var appearanceCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("外观", icon: "circle.lefthalf.filled", color: XMColor.indigo)
            GlassSegmented(
                options: XMAppearance.allCases.map { ($0, $0.title) },
                selection: Binding(
                    get: { XMAppearance(rawValue: appearanceRaw) ?? .system },
                    set: { appearanceRaw = $0.rawValue }
                )
            )
            Text("浅色是白 → 冰蓝渐变底板，深色是午夜蓝；iOS 26 及以上自动启用系统 Liquid Glass 材质。")
                .font(.system(size: 12))
                .foregroundStyle(XMColor.textTertiary)
                .padding(.horizontal, 4)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    // MARK: 偏好设置（提醒 / 安全 / 灵动岛）

    private var preferencesCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("提醒与安全", icon: "bell.badge.fill", color: XMColor.orange)
            VStack(spacing: 0) {
                // 每日记账提醒
                HStack(spacing: 12) {
                    prefIcon("clock.badge.checkmark.fill", "#FF9F0A")
                    VStack(alignment: .leading, spacing: 2) {
                        Text("每日记账提醒")
                            .font(XMFont.rounded(15.5, weight: .semibold))
                            .foregroundStyle(XMColor.textPrimary)
                        Text("每天 \(String(format: "%02d", store.settings.reminderHour)):00 提醒记一笔，顺带提醒存钱目标到期与周期扣款")
                            .font(.system(size: 11.5))
                            .foregroundStyle(XMColor.textSecondary)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 4)
                    Toggle("", isOn: Binding(
                        get: { store.settings.reminderEnabled },
                        set: { on in setReminder(on) }
                    ))
                    .labelsHidden()
                    .tint(XMColor.blue)
                }
                .padding(.horizontal, 12).padding(.vertical, 10)

                if store.settings.reminderEnabled {
                    Divider().overlay(XMColor.separator).padding(.leading, 52)
                    HStack(spacing: 12) {
                        prefIcon("bell.and.waves.left.and.right.fill", "#5856D6")
                        Text("提醒时间")
                            .font(XMFont.rounded(15.5, weight: .semibold))
                            .foregroundStyle(XMColor.textPrimary)
                        Spacer()
                        Picker("提醒时间", selection: Binding(
                            get: { store.settings.reminderHour },
                            set: { store.setReminder(enabled: true, hour: $0) }
                        )) {
                            ForEach(0..<24, id: \.self) { h in
                                Text(String(format: "%02d:00", h)).tag(h)
                            }
                        }
                        .pickerStyle(.menu)
                        .tint(XMColor.blue)
                    }
                    .padding(.horizontal, 12).padding(.vertical, 8)
                }

                Divider().overlay(XMColor.separator).padding(.leading, 52)

                // 灵动岛 / 锁屏实时预算
                HStack(spacing: 12) {
                    prefIcon("capsule.fill", "#0A7CFF")
                    VStack(alignment: .leading, spacing: 2) {
                        Text("灵动岛实时预算")
                            .font(XMFont.rounded(15.5, weight: .semibold))
                            .foregroundStyle(XMColor.textPrimary)
                        Text("在灵动岛和锁屏实时显示本月已花、剩余与日均可用")
                            .font(.system(size: 11.5))
                            .foregroundStyle(XMColor.textSecondary)
                    }
                    Spacer(minLength: 4)
                    Toggle("", isOn: Binding(
                        get: { store.settings.liveActivityEnabled },
                        set: { on in setLiveActivity(on) }
                    ))
                    .labelsHidden()
                    .tint(XMColor.blue)
                }
                .padding(.horizontal, 12).padding(.vertical, 10)

                Divider().overlay(XMColor.separator).padding(.leading, 52)

                // 面容 ID 锁
                HStack(spacing: 12) {
                    prefIcon("faceid", "#34C759")
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(appLock.biometryName) 应用锁")
                            .font(XMFont.rounded(15.5, weight: .semibold))
                            .foregroundStyle(XMColor.textPrimary)
                        Text("每次打开或从后台回来，先验证身份才能查看账本")
                            .font(.system(size: 11.5))
                            .foregroundStyle(XMColor.textSecondary)
                    }
                    Spacer(minLength: 4)
                    Toggle("", isOn: Binding(
                        get: { store.settings.faceIDLock },
                        set: { on in setFaceIDLock(on) }
                    ))
                    .labelsHidden()
                    .tint(XMColor.blue)
                }
                .padding(.horizontal, 12).padding(.vertical, 10)

                Divider().overlay(XMColor.separator).padding(.leading, 52)

                // 自动锁定策略（v3.8）
                HStack(spacing: 12) {
                    prefIcon("lock.fill", "#5856D6")
                    VStack(alignment: .leading, spacing: 2) {
                        Text("后台自动锁定")
                            .font(XMFont.rounded(15.5, weight: .semibold))
                            .foregroundStyle(XMColor.textPrimary)
                        Text("离开 App 超过设定时间后，回来需要重新验证身份")
                            .font(.system(size: 11.5))
                            .foregroundStyle(XMColor.textSecondary)
                    }
                    Spacer(minLength: 4)
                    Picker("自动锁定", selection: Binding(
                        get: { store.settings.autoLockSeconds },
                        set: { store.setAutoLockSeconds($0) }
                    )) {
                        ForEach(AutoLockPolicy.options, id: \.self) { sec in
                            Text(autoLockLabel(sec)).tag(sec)
                        }
                    }
                    .pickerStyle(.menu)
                    .tint(XMColor.blue)
                    .disabled(!store.settings.faceIDLock)
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .opacity(store.settings.faceIDLock ? 1 : 0.55)

                Divider().overlay(XMColor.separator).padding(.leading, 52)

                // 金额隐私遮罩
                HStack(spacing: 12) {
                    prefIcon("eye.slash.fill", "#8E8E93")
                    VStack(alignment: .leading, spacing: 2) {
                        Text("金额隐私遮罩")
                            .font(XMFont.rounded(15.5, weight: .semibold))
                            .foregroundStyle(XMColor.textPrimary)
                        Text("首页、统计、账单里的金额显示为 ••••，切到后台时自动盖上隐身幕布")
                            .font(.system(size: 11.5))
                            .foregroundStyle(XMColor.textSecondary)
                            .lineSpacing(1.5)
                    }
                    Spacer(minLength: 4)
                    Toggle("", isOn: $privacyMask)
                        .labelsHidden()
                        .tint(XMColor.blue)
                        .accessibilityLabel("金额隐私遮罩")
                }
                .padding(.horizontal, 12).padding(.vertical, 10)
            }
            .padding(6)
            .glassCard(radius: 24)
            Text("预算用到 90% 或超支时会自动发一条本地通知（每月一次）；所有通知都在本机调度，不经过服务器。")
                .font(.system(size: 11.5))
                .foregroundStyle(XMColor.textTertiary)
                .padding(.horizontal, 6)
        }
    }

    private func prefIcon(_ name: String, _ color: String) -> some View {
        Image(systemName: name)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Color(xmHex: color))
            .frame(width: 34, height: 34)
            .background(Color(xmHex: color).opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func setReminder(_ on: Bool) {
        Task { @MainActor in
            if on {
                let granted = await NotificationScheduler.shared.requestAuthorizationIfNeeded()
                if !granted {
                    store.showToast("请在系统设置中允许 Ledger 发送通知", style: .warning)
                    return
                }
            }
            store.setReminder(enabled: on, hour: store.settings.reminderHour)
            await NotificationScheduler.shared.sync(store: store)
            store.showToast(on ? "已开启每日提醒" : "已关闭每日提醒", style: on ? .success : .info)
        }
    }

    private func setLiveActivity(_ on: Bool) {
        #if canImport(ActivityKit)
        if on && !LedgerLiveActivityManager.isSupported {
            store.showToast("请在系统设置 → Ledger 中允许实时活动", style: .warning)
            return
        }
        store.setLiveActivityEnabled(on)
        LedgerLiveActivityManager.sync(enabled: on, snapshot: LedgerSnapshot.make(from: store, now: Date()))
        store.showToast(on ? "灵动岛预算已开启" : "已关闭灵动岛预算", style: on ? .success : .info)
        #else
        store.showToast("当前系统不支持实时活动", style: .warning)
        #endif
    }

    private func setFaceIDLock(_ on: Bool) {
        if on && !appLock.biometryAvailable {
            store.showToast("这台设备还没有设置面容 ID / 触控 ID，请先在系统设置里录入", style: .warning)
            return
        }
        store.setFaceIDLock(on)
        store.showToast(on ? "已开启 \(appLock.biometryName) 应用锁" : "已关闭应用锁", style: on ? .success : .info)
    }

    // MARK: 功能入口

    private var featuresCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("账本设置", icon: "slider.horizontal.3", color: XMColor.blue)
            GlassCard(radius: 24, padding: 6) {
                VStack(spacing: 0) {
                    linkRow(icon: "sparkles", color: "#7AD7FF", title: "趣味中心 · 新玩法", subtitle: "多账本 · 借还款 · 分期订阅 · 标签搜索 · 周报 · 外币 · 营销截图", route: .hub)
                    divider
                    linkRow(icon: "creditcard.fill", color: "#5856D6", title: "资产与账户", subtitle: "银行卡、钱包、信用卡、存钱罐", route: .assets)
                    divider
                    linkRow(icon: "chart.pie.fill", color: "#FF9F0A", title: "预算", subtitle: "月度总预算与分类预算", route: .budget)
                    divider
                    linkRow(icon: "square.grid.2x2.fill", color: "#30B0C7", title: "分类管理", subtitle: "自定义图标、颜色与分类预算", route: .categories, a11yID: "profile.categories")
                    divider
                    linkRow(icon: "arrow.triangle.2.circlepath", color: "#0A7CFF", title: "周期记账", subtitle: "生活费、话费、会员自动入账", route: .recurring)
                    divider
                    linkRow(icon: "banknote.fill", color: "#AF52DE", title: "存钱目标", subtitle: "攒钱进度、自动退回、达成庆祝", route: .goals)
                    divider
                    Button {
                        showStatementImport = true
                    } label: {
                        rowContent(icon: "square.and.arrow.down.on.square.fill", color: "#34C759", title: "智能导入账单", subtitle: "微信 / 支付宝 CSV 或支付截图识别", chevron: true)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func autoLockLabel(_ seconds: Int) -> String {
        switch seconds {
        case 0: return "立即锁定"
        case 30: return "30 秒后"
        case 60: return "1 分钟后"
        case 300: return "5 分钟后"
        default: return "\(seconds) 秒"
        }
    }

    // MARK: 数据与备份

    private var dataCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionTitle("数据与备份", icon: "externaldrive.fill", color: XMColor.teal)
            GlassCard(radius: 24, padding: 6) {
                VStack(spacing: 0) {
                    if let url = backupJSONURL {
                        ShareLink(item: url) {
                            rowContent(icon: "doc.badge.arrow.up.fill", color: "#0A7CFF", title: "导出 JSON 备份", subtitle: "完整账本，可再导入恢复", chevron: true)
                        }
                        .buttonStyle(.plain)
                    } else {
                        rowContent(icon: "doc.badge.arrow.up.fill", color: "#0A7CFF", title: "导出 JSON 备份", subtitle: "完整账本，可再导入恢复")
                    }
                    divider
                    if let url = backupCSVURL {
                        ShareLink(item: url) {
                            rowContent(icon: "tablecells.fill", color: "#34C759", title: "导出 CSV 表格", subtitle: "Excel / Numbers 可直接打开", chevron: true)
                        }
                        .buttonStyle(.plain)
                    } else {
                        rowContent(icon: "tablecells.fill", color: "#34C759", title: "导出 CSV 表格", subtitle: "Excel / Numbers 可直接打开")
                    }
                    divider
                    Button {
                        showEncryptedExport = true
                    } label: {
                        rowContent(icon: "lock.shield.fill", color: "#5856D6", title: "加密导出备份", subtitle: "AES-256 口令加密，适合存网盘", chevron: true)
                    }
                    .buttonStyle(.plain)
                    divider
                    Button {
                        UIPasteboard.general.string = store.exportJSONString()
                        store.showToast("备份文本已复制，粘贴到备忘录或发给自己保存", style: .success)
                    } label: {
                        rowContent(icon: "doc.on.doc.fill", color: "#AF52DE", title: "复制备份文本", subtitle: "发给自己的文件传输助手也能存")
                    }
                    .buttonStyle(.plain)
                    divider
                    Button {
                        UIPasteboard.general.string = PrivacyTools.redactedSummary(data: store.data)
                        Haptics.success()
                        store.showToast("脱敏月报已复制：只有分类占比与笔数，不含任何金额", style: .success)
                    } label: {
                        rowContent(icon: "eye.slash.fill", color: "#30B0C7", title: "复制脱敏月报", subtitle: "去掉所有金额与备注，可安心发群或给家人看")
                    }
                    .buttonStyle(.plain)
                    divider
                    Button {
                        showImport = true
                    } label: {
                        rowContent(icon: "square.and.arrow.down.fill", color: "#FF9F0A", title: "导入备份", subtitle: "粘贴备份文本或从文件读取", chevron: true)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("profile.importBackup")
                    divider
                    NavigationLink(value: HubDestination.backupCenterV38) {
                        rowContent(icon: "shield.checkered", color: "#30B0C7", title: "备份体检 2.0", subtitle: "审计修复 · 归档校验 · 恢复演练 · CSV 2.0", chevron: true)
                    }
                    .buttonStyle(.plain)
                    divider
                    NavigationLink(value: HubDestination.v74Studio) {
                        rowContent(icon: "sparkles.rectangle.stack.fill", color: "#5AB8FF", title: "体验与质量中心 7.4", subtitle: "续签管家 · 真机验收 · 保存筛选 · 图表 / 规则 / 预测", chevron: true)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("profile.v74")
                    divider
                    NavigationLink(value: HubDestination.v75Studio) {
                        rowContent(icon: "puzzlepiece.extension.fill", color: "#5AB8FF", title: "工程收官中心 7.5", subtitle: "iOS 27 验收 · AI 周报 · 备份轮换 · 同步自检 · 无障碍", chevron: true)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("profile.v75")
                    divider
                    Button {
                        showResetSampleConfirm = true
                    } label: {
                        rowContent(icon: "arrow.counterclockwise", color: "#30B0C7", title: "重置示例数据", subtitle: "回到 7–12 月的 606 笔示例账单")
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("profile.resetSample")
                    divider
                    Button {
                        showClearAllConfirm = true
                    } label: {
                        rowContent(icon: "trash.fill", color: "#FF453A", title: "清空全部数据", subtitle: "开始记自己的账", tint: XMColor.red)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("profile.clearAll")
                }
            }
        }
    }

    private var widgetTipCard: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: "apps.iphone")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(XMColor.blue)
                .frame(width: 40, height: 40)
                .background(XMColor.blue.opacity(0.12), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text("试试桌面与锁屏小组件")
                    .font(XMFont.rounded(15, weight: .bold))
                    .foregroundStyle(XMColor.textPrimary)
                Text("长按主屏幕 → 左上角「编辑」→「添加小组件」→ 搜索「Ledger」，不用打开 App 也能看到本月支出、预算进度和净资产。")
                    .font(.system(size: 12.5))
                    .foregroundStyle(XMColor.textSecondary)
                    .lineSpacing(2)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassCard(radius: 24)
    }

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionTitle("关于 Ledger", icon: "info.circle.fill", color: XMColor.textSecondary)
            VStack(alignment: .leading, spacing: 8) {
                aboutRow("版本", "\(appVersion)（Build \(buildNumber)）")
                aboutRow("技术架构", "SwiftUI · SwiftData · Observation · Swift Charts · Vision · ActivityKit")
                aboutRow("系统要求", "iOS 18 及以上；iOS 26 / 27 启用原生 Liquid Glass 与悬浮 Tab Bar")
                aboutRow("隐私", "所有数据只保存在这台设备上，不联网、不上传")
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(radius: 24)
        }
    }

    private func aboutRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(XMColor.textSecondary)
                .frame(width: 64, alignment: .leading)
            Text(value)
                .font(.system(size: 13))
                .foregroundStyle(XMColor.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    // MARK: 通用行

    private func sectionTitle(_ title: String, icon: String, color: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon).font(.system(size: 12, weight: .bold)).foregroundStyle(color)
            Text(title)
                .font(XMFont.rounded(15, weight: .bold))
                .foregroundStyle(XMColor.textPrimary)
        }
        .padding(.horizontal, 6)
    }

    private var divider: some View {
        Divider().overlay(XMColor.separator).padding(.leading, 52)
    }

    private func linkRow(icon: String, color: String, title: String, subtitle: String, route: AppRoute, a11yID: String? = nil) -> some View {
        NavigationLink(value: route) {
            rowContent(icon: icon, color: color, title: title, subtitle: subtitle, chevron: true)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(a11yID ?? "profile.link.\(title)")
    }

    private func rowContent(icon: String, color: String, title: String, subtitle: String, chevron: Bool = false, tint: Color? = nil) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color(xmHex: color))
                .frame(width: 34, height: 34)
                .background(Color(xmHex: color).opacity(0.14), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(XMFont.rounded(15.5, weight: .semibold))
                    .foregroundStyle(tint ?? XMColor.textPrimary)
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(XMColor.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            if chevron {
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(XMColor.textTertiary)
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }

    // MARK: 备份文件

    private func refreshBackupFiles() {
        let stamp = DateKey.todayKey()
        if let json = store.exportJSON() {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("Ledger 备份_\(stamp).json")
            if (try? json.write(to: url, options: .atomic)) != nil { backupJSONURL = url }
        }
        let csv = store.exportCSV()
        let csvURL = FileManager.default.temporaryDirectory.appendingPathComponent("Ledger 账单_\(stamp).csv")
        if (try? csv.data(using: .utf8)?.write(to: csvURL, options: .atomic)) != nil { backupCSVURL = csvURL }
    }
}

// MARK: - 导入备份

struct ImportBackupSheet: View {
    @Environment(LedgerStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var showFileImporter = false
    @State private var errorText: String?
    @State private var pendingEncrypted: Data?
    @State private var showPasswordPrompt = false
    @State private var password = ""

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Text("导入备份")
                            .font(XMFont.rounded(20, weight: .heavy))
                            .foregroundStyle(XMColor.textPrimary)
                        Spacer()
                        GlassIconButton(systemImage: "xmark", size: 36) { dismiss() }
                    }

                    Text("把之前「复制备份文本」或导出的 JSON 内容粘贴到下面，也可以从文件导入（支持 .json 与加密 .lgb 备份）。导入会覆盖当前账本，建议先导出备份。")
                        .font(.system(size: 13.5))
                        .foregroundStyle(XMColor.textSecondary)
                        .lineSpacing(3)

                    TextEditor(text: $text)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(XMColor.textPrimary)
                        .scrollContentBackground(.hidden)
                        .frame(minHeight: 200)
                        .padding(10)
                        .glassCard(radius: 20)
                        .accessibilityIdentifier("backup.import.text")

                    if let errorText {
                        Text(errorText)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(XMColor.red)
                            .accessibilityIdentifier("backup.import.error")
                    }

                    GlassPrimaryButton("从粘贴内容导入", systemImage: "square.and.arrow.down", isEnabled: !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, accessibilityID: "backup.import.submit") {
                        importText()
                    }

                    GlassSecondaryButton("从文件选择备份（JSON / 加密 lgb）", systemImage: "folder") {
                        showFileImporter = true
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 10)
                .padding(.bottom, 28)
            }
            .scrollIndicators(.hidden)
        }
        .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.json, .data], allowsMultipleSelection: false) { result in
            handleFileResult(result)
        }
        .alert("输入备份口令", isPresented: $showPasswordPrompt) {
            SecureField("加密备份的口令", text: $password)
            Button("解密并导入") { decryptPending() }
            Button("取消", role: .cancel) { pendingEncrypted = nil; password = "" }
        } message: {
            Text("这份备份经过 AES-256 加密，请输入导出时设置的口令。")
        }
    }

    private func decryptPending() {
        guard let raw = pendingEncrypted else { return }
        defer { pendingEncrypted = nil; password = "" }
        if let error = store.restoreFullBackup(raw, password: password) {
            errorText = error
        } else {
            dismiss()
        }
    }

    private func importText() {
        let raw = Data(text.trimmingCharacters(in: .whitespacesAndNewlines).utf8)
        if let error = store.restoreFullBackup(raw) {
            errorText = error
        } else {
            dismiss()
        }
    }

    private func handlePlainOrEncrypted(_ raw: Data) {
        if BackupCrypto.isEncrypted(raw) {
            pendingEncrypted = raw
            password = ""
            showPasswordPrompt = true
            return
        }
        if let error = store.restoreFullBackup(raw) {
            errorText = error
        } else {
            dismiss()
        }
    }

    private func handleFileResult(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let secured = url.startAccessingSecurityScopedResource()
            defer { if secured { url.stopAccessingSecurityScopedResource() } }
            do {
                let raw = try Data(contentsOf: url)
                handlePlainOrEncrypted(raw)
            } catch {
                errorText = "读取文件失败：\(error.localizedDescription)"
            }
        case .failure(let error):
            errorText = "选择文件失败：\(error.localizedDescription)"
        }
    }
}
