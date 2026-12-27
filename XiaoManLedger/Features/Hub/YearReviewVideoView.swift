import SwiftUI
import AVKit
import AVFoundation
import UIKit

// MARK: - v3.3 年度回顾短片：15 秒竖版动画（720×1280 · 30fps · H.264 MP4）本地渲染导出

struct YearReviewData {
    let year: Int
    let totalExpense: Double
    let totalIncome: Double
    let txCount: Int
    let monthly: [Double]
    let topCategoryName: String
    let topCategoryIcon: String
    let topCategoryAmount: Double
    let personaEmoji: String
    let personaTitle: String
    let personaSubtitle: String

    @MainActor
    init(store: LedgerStore, now: Date = Date()) {
        let y = Int(DateKey.todayKey(now: now).prefix(4)) ?? 2026
        let ys = LedgerMath.yearStats(year: y, data: store.data)
        year = y
        totalExpense = ys.expense
        totalIncome = ys.income
        txCount = ys.count
        topCategoryName = ys.topCategory?.name ?? "餐饮"
        topCategoryIcon = ys.topCategory?.icon ?? "🍜"
        topCategoryAmount = ys.topCategory?.amount ?? 0
        monthly = (1...12).map { m in
            let ym = String(format: "%04d-%02d", y, m)
            return LedgerMath.monthStats(ym, txs: store.data.transactions).expense
        }
        let p = PersonalityEngine.analyze(txs: store.data.transactions, categories: store.data.categories, now: now)
        personaEmoji = p.emoji
        personaTitle = p.title
        personaSubtitle = p.subtitle
    }
}

struct YearReviewVideoView: View {
    @Environment(LedgerStore.self) private var store
    @State private var url: URL?
    @State private var progress: Double = 0
    @State private var isRendering = false
    @State private var errorText: String?

    private let frameW: CGFloat = 360
    private let frameH: CGFloat = 640

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("年度回顾短片")
                    introCard
                    previewCard
                    if isRendering { progressCard }
                    if let url { resultCard(url) }
                    if let errorText {
                        Text(errorText).font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.red)
                    }
                    footerNote
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .onDisappear {
            if let url { try? FileManager.default.removeItem(at: url) }
        }
    }

    private var introCard: some View {
        HStack(alignment: .top, spacing: 12) {
            MascotOrb(emoji: "🎬", size: 44, gradientIndex: 5)
            VStack(alignment: .leading, spacing: 3) {
                Text("把这一年的账单，剪成 15 秒短片").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Text("开场小鲸鱼 → 12 个月柱状生长 → 年度之最 → 消费人格揭晓 → 感谢认真生活的你。720×1280 竖版高清，全部在本机用 ImageRenderer + AVAssetWriter 逐帧渲染，可直接分享给朋友或存到相册。")
                    .font(.system(size: 12.5, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(3)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var previewCard: some View {
        let data = YearReviewData(store: store)
        return VStack(spacing: 12) {
            ZStack {
                YearReviewFrame(data: data, t: 0.78).frame(width: frameW, height: frameH)
            }
            .scaleEffect(0.62)
            .frame(width: frameW * 0.62, height: frameH * 0.62)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.8), lineWidth: 1.5))
            .shadow(color: XMColor.blue.opacity(0.18), radius: 14, y: 8)
            Text("预览的是人格揭晓那一帧；成片会有完整动画。")
                .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textTertiary)
            GlassPrimaryButton(isRendering ? "正在逐帧拍摄…" : (url == nil ? "生成 15 秒年度短片" : "重新生成短片"), systemImage: "film.stack", isEnabled: !isRendering) {
                startRender()
            }
        }
        .padding(16).frame(maxWidth: .infinity).glassCard(radius: 26)
    }

    private var progressCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("导演小鲸鱼正在剪辑…").font(XMFont.rounded(14.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Text("\(Int((progress * 100).rounded()))%").font(XMFont.amount(14, weight: .heavy)).foregroundStyle(XMColor.blue)
            }
            ProgressView(value: min(1, max(0, progress))).tint(XMColor.blue)
            Text("共 450 帧（30fps × 15 秒），预计需要几十秒，请保持 App 在前台。")
                .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
    }

    private func resultCard(_ url: URL) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("🎉 短片已生成").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Text("15 秒 · 720×1280").font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.textTertiary)
            }
            VideoPlayer(player: AVPlayer(url: url))
                .aspectRatio(9.0 / 16.0, contentMode: .fit)
                .frame(maxWidth: .infinity)
                .frame(height: 360)
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(.white.opacity(0.7), lineWidth: 1))
            ShareLink(item: url, preview: SharePreview("我的 Ledger 年度回顾短片", image: Image(systemName: "film"))) {
                Label("分享 / 保存到相册", systemImage: "square.and.arrow.up")
                    .font(XMFont.rounded(15, weight: .bold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity).frame(height: 46)
                    .background(XMColor.blue, in: Capsule())
            }.buttonStyle(.plain)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 26)
    }

    private var footerNote: some View {
        Text("提示：视频生成在系统临时目录，退出页面会自动清理；喜欢的话请先点分享保存。")
            .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textTertiary)
    }

    private func startRender() {
        guard !isRendering else { return }
        isRendering = true
        progress = 0
        errorText = nil
        if let old = url { try? FileManager.default.removeItem(at: old); url = nil }
        let data = YearReviewData(store: store)
        Task { @MainActor in
            do {
                let out = try await YearReviewVideoExporter.export(data: data) { p in
                    progress = p
                }
                url = out
                isRendering = false
                Haptics.success()
                store.showToast("年度短片已生成 🎬", style: .success)
                FunStore.shared.celebrate(message: "年度回顾短片拍摄完成 🎬", emoji: "🏆")
            } catch {
                isRendering = false
                errorText = "生成失败：\(error.localizedDescription)。可以再试一次，或先少开其他 App 留点内存。"
            }
        }
    }
}

// MARK: - 逐帧渲染器

@MainActor
enum YearReviewVideoExporter {
    static let width = 720
    static let height = 1280
    static let fps = 30
    static let duration: Double = 15.0

    enum ExportError: LocalizedError {
        case writerFailed(String)
        var errorDescription: String? {
            switch self { case .writerFailed(let m): return m }
        }
    }

    static func export(data: YearReviewData, onProgress: @escaping (Double) -> Void) async throws -> URL {
        let output = FileManager.default.temporaryDirectory.appendingPathComponent("Ledger-年度回顾-\(data.year)-\(Int(Date().timeIntervalSince1970)).mp4")
        try? FileManager.default.removeItem(at: output)
        let writer = try AVAssetWriter(outputURL: output, fileType: .mp4)
        let settings: [String: Any] = [
            AVVideoCodecKey: AVVideoCodecType.h264,
            AVVideoWidthKey: width,
            AVVideoHeightKey: height,
            AVVideoCompressionPropertiesKey: [
                AVVideoAverageBitRateKey: 3_600_000,
                AVVideoProfileLevelKey: AVVideoProfileLevelH264HighAutoLevel
            ]
        ]
        let input = AVAssetWriterInput(mediaType: .video, outputSettings: settings)
        input.expectsMediaDataInRealTime = false
        let attrs: [String: Any] = [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
            kCVPixelBufferWidthKey as String: width,
            kCVPixelBufferHeightKey as String: height
        ]
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(assetWriterInput: input, sourcePixelBufferAttributes: attrs)
        guard writer.canAdd(input) else { throw ExportError.writerFailed("无法创建视频输入") }
        writer.add(input)
        guard writer.startWriting() else { throw ExportError.writerFailed(writer.error?.localizedDescription ?? "启动编码失败") }
        writer.startSession(atSourceTime: .zero)

        let totalFrames = Int(duration * Double(fps))
        for i in 0..<totalFrames {
            if Task.isCancelled { writer.cancelWriting(); throw CancellationError() }
            while !input.isReadyForMoreMediaData {
                try await Task.sleep(nanoseconds: 2_000_000)
            }
            let t = Double(i) / Double(max(1, totalFrames - 1))
            let view = YearReviewFrame(data: data, t: t).frame(width: 360, height: 640)
            let renderer = ImageRenderer(content: view.environment(\.colorScheme, .light))
            renderer.scale = 2
            renderer.isOpaque = true
            guard let ui = renderer.uiImage, let cg = ui.cgImage, let pool = adaptor.pixelBufferPool else { continue }
            var pixelBuffer: CVPixelBuffer?
            guard CVPixelBufferPoolCreatePixelBuffer(nil, pool, &pixelBuffer) == kCVReturnSuccess, let buffer = pixelBuffer else { continue }
            CVPixelBufferLockBaseAddress(buffer, [])
            if let ctx = CGContext(data: CVPixelBufferGetBaseAddress(buffer), width: width, height: height, bitsPerComponent: 8,
                                   bytesPerRow: CVPixelBufferGetBytesPerRow(buffer), space: CGColorSpaceCreateDeviceRGB(),
                                   bitmapInfo: CGBitmapInfo.byteOrder32Little.rawValue | CGImageAlphaInfo.premultipliedFirst.rawValue) {
                let rect = CGRect(x: 0, y: 0, width: width, height: height)
                ctx.translateBy(x: 0, y: CGFloat(height))
                ctx.scaleBy(x: 1, y: -1)
                ctx.draw(cg, in: rect)
            }
            CVPixelBufferUnlockBaseAddress(buffer, [])
            let time = CMTime(value: CMTimeValue(i), timescale: CMTimeScale(fps))
            if !adaptor.append(buffer, withPresentationTime: time) {
                if writer.status == .failed { break }
            }
            if i % 12 == 0 {
                onProgress(Double(i) / Double(totalFrames))
                await Task.yield()
            }
        }
        input.markAsFinished()
        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            writer.finishWriting { cont.resume() }
        }
        guard writer.status == .completed else {
            throw ExportError.writerFailed(writer.error?.localizedDescription ?? "写入 MP4 失败")
        }
        onProgress(1.0)
        return output
    }
}

// MARK: - 动画面板（360×640pt，2x = 720×1280px）

struct YearReviewFrame: View {
    let data: YearReviewData
    let t: Double

    private let ink = Color(hex: 0x17335E)
    private let sub = Color(hex: 0x5F7699)

    private func ramp(_ a: Double, _ b: Double) -> Double {
        guard b > a else { return t >= b ? 1 : 0 }
        return min(1, max(0, (t - a) / (b - a)))
    }
    private func ease(_ x: Double) -> Double { 1 - pow(1 - x, 3) }

    private var maxMonth: Double { max(1, data.monthly.max() ?? 1) }

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0xFFFFFF), Color(hex: 0xEAF7FF), Color(hex: 0xE3EEFF), Color(hex: 0xFFEAF4)], startPoint: .top, endPoint: .bottom)
            Circle().fill(Color(hex: 0x9BDCFF).opacity(0.5)).frame(width: 280, height: 280).blur(radius: 56)
                .offset(x: 110 + CGFloat(t * 40), y: -230 + CGFloat(sin(t * 6) * 16))
            Circle().fill(Color(hex: 0xFFD45E).opacity(0.35)).frame(width: 220, height: 220).blur(radius: 56)
                .offset(x: -120, y: 240 - CGFloat(t * 30))
            Circle().fill(Color(hex: 0xFF9BC8).opacity(0.34)).frame(width: 200, height: 200).blur(radius: 56)
                .offset(x: 100, y: 300)

            VStack(spacing: 0) {
                // 顶部品牌
                HStack {
                    Text("🐳 LEDGER").font(.system(size: 13, weight: .black, design: .rounded)).foregroundStyle(ink)
                    Spacer()
                    Text("\(data.year) 年度回顾").font(.system(size: 11, weight: .heavy, design: .rounded)).foregroundStyle(sub)
                }
                .padding(.bottom, 10)

                // 开场小鲸鱼 + 年份
                Text("🐳").font(.system(size: 64))
                    .scaleEffect(0.7 + 0.3 * ease(ramp(0, 0.16)))
                    .rotationEffect(.degrees(sin(t * 10) * 5 * (1 - ramp(0.3, 0.5))))
                Text("\(data.year) 这一年").font(.system(size: 30, weight: .black, design: .rounded)).foregroundStyle(ink)
                    .padding(.top, 2)
                Text("你认真生活的证据，都藏在账单里").font(.system(size: 11.5, weight: .semibold, design: .rounded)).foregroundStyle(sub)
                    .opacity(ramp(0.04, 0.14))

                // 总支出
                VStack(spacing: 2) {
                    Text("年度总支出").font(.system(size: 11, weight: .bold, design: .rounded)).foregroundStyle(sub)
                    Text(Money.symbol(data.totalExpense * ease(ramp(0.1, 0.42)))).font(.system(size: 36, weight: .heavy, design: .rounded).monospacedDigit()).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.6)
                    Text("收入 \(Money.symbol(data.totalIncome)) · 共 \(data.txCount) 笔流水").font(.system(size: 11, weight: .semibold, design: .rounded)).foregroundStyle(sub)
                }
                .padding(.top, 8)
                .opacity(0.25 + 0.75 * ramp(0.08, 0.2))

                // 12 个月柱状图
                VStack(spacing: 6) {
                    HStack(alignment: .bottom, spacing: 5) {
                        ForEach(0..<12, id: \.self) { i in
                            let start = 0.25 + Double(i) * 0.015
                            let g = ease(ramp(start, start + 0.16))
                            let ratio = data.monthly[i] / maxMonth
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(LinearGradient(colors: [Color(hex: 0x8AD8FF), Color(hex: 0x4AAEFF)], startPoint: .top, endPoint: .bottom))
                                .frame(height: 6 + 62 * max(0.08, ratio) * g)
                                .frame(maxWidth: .infinity, alignment: .bottom)
                        }
                    }
                    .frame(height: 70, alignment: .bottom)
                    HStack {
                        Text("1月").font(.system(size: 8.5, weight: .bold, design: .rounded)).foregroundStyle(sub)
                        Spacer()
                        Text("12月").font(.system(size: 8.5, weight: .bold, design: .rounded)).foregroundStyle(sub)
                    }
                }
                .padding(12).frame(maxWidth: .infinity)
                .background(Color.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .padding(.top, 10)

                // 年度之最
                HStack(spacing: 10) {
                    Text(data.topCategoryIcon).font(.system(size: 26))
                    VStack(alignment: .leading, spacing: 1) {
                        Text("年度花钱最多").font(.system(size: 10, weight: .bold, design: .rounded)).foregroundStyle(sub)
                        Text("\(data.topCategoryName) · \(Money.symbol(data.topCategoryAmount))").font(.system(size: 16, weight: .heavy, design: .rounded)).foregroundStyle(ink).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    Spacer()
                }
                .padding(12).frame(maxWidth: .infinity)
                .background(Color.white.opacity(0.72), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                .padding(.top, 10)
                .opacity(ease(ramp(0.52, 0.64)))
                .offset(y: 14 * (1 - ease(ramp(0.52, 0.64))))

                // 消费人格揭晓
                HStack(spacing: 12) {
                    Text(data.personaEmoji).font(.system(size: 38))
                        .scaleEffect(0.7 + 0.3 * ease(ramp(0.68, 0.8)))
                    VStack(alignment: .leading, spacing: 2) {
                        Text("我的年度消费人格").font(.system(size: 10, weight: .bold, design: .rounded)).foregroundStyle(.white.opacity(0.9))
                        Text(data.personaTitle).font(.system(size: 22, weight: .black, design: .rounded)).foregroundStyle(.white)
                        Text(data.personaSubtitle).font(.system(size: 10.5, weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.92)).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                .padding(14).frame(maxWidth: .infinity)
                .background(LinearGradient(colors: [Color(hex: 0x6FD3FF), Color(hex: 0x7C9BFF), Color(hex: 0xD59BFF)], startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .padding(.top, 10)
                .opacity(ease(ramp(0.68, 0.8)))
                .scaleEffect(0.92 + 0.08 * ease(ramp(0.68, 0.82)))

                Spacer(minLength: 6)
                Text("认真生活的每一年，都值得被记住 ✨").font(.system(size: 13, weight: .heavy, design: .rounded)).foregroundStyle(ink)
                    .opacity(ease(ramp(0.84, 0.94)))
                Text("Ledger · 只属于你的本地账本 · iOS 18–27").font(.system(size: 9.5, weight: .bold, design: .rounded)).foregroundStyle(sub)
                    .padding(.top, 2)
                    .opacity(ease(ramp(0.84, 0.94)))
            }
            .padding(24)

            // 结尾撒糖
            ForEach(0..<14, id: \.self) { i in
                let p = ramp(0.86, 1.0)
                let angle = Double(i) * (2 * .pi / 14)
                Circle()
                    .fill([Color(hex: 0xFF8FBF), Color(hex: 0xFFD45E), Color(hex: 0x7AD7FF), Color(hex: 0xA9F7E0)][i % 4])
                    .frame(width: 7, height: 7)
                    .offset(x: CGFloat(cos(angle)) * CGFloat(160 * p), y: CGFloat(sin(angle)) * CGFloat(250 * p))
                    .opacity(p > 0 ? (1 - p * 0.4) : 0)
            }
        }
        .clipped()
    }
}
