import SwiftUI
import UIKit
import UniformTypeIdentifiers
import VisionKit

// MARK: - 离线家庭共享 2.0：二维码 / AirDrop 文件 / 分享码，全程不经过服务器

struct OfflineFamilyShareView: View {
    @Environment(LedgerStore.self) private var store

    @State private var qrImage: UIImage?
    @State private var qrString: String?
    @State private var qrError: String?
    @State private var shareSummary = ""
    @State private var exportFileURL: URL?
    @State private var showScanner = false
    @State private var showImporter = false
    @State private var showPaste = false
    @State private var pastedCode = ""
    @State private var pendingBundle: SyncBundle?
    @State private var pendingSource = ""
    @State private var message: String?
    @State private var messageIsError = false

    var body: some View {
        ZStack {
            AuroraBackground()
            ScrollView {
                VStack(spacing: 14) {
                    HubHeader("离线家庭共享")
                    heroCard
                    shareCard
                    receiveCard
                    if let bundle = pendingBundle { previewCard(bundle) }
                    notesCard
                }
                .padding(.horizontal, 20).padding(.top, 6).padding(.bottom, 120)
            }
            .scrollIndicators(.hidden)
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showScanner) {
            QRScannerContainer { code in
                receive(code: code, source: "二维码")
            }
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [UTType(filenameExtension: OfflineFamilyShareCodec.fileExtension) ?? .data, .json, .data], allowsMultipleSelection: false) { result in
            handleFile(result)
        }
    }

    private var heroCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text("👨‍👩‍👧").font(.system(size: 28))
                    .frame(width: 54, height: 54)
                    .background(.white.opacity(0.24), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text("面对面，把账本分享给家人").font(XMFont.rounded(19, weight: .heavy)).foregroundStyle(.white)
                    Text("扫码 / AirDrop / 存储为文件，离线交换、自动去重合并，不经过任何服务器")
                        .font(.system(size: 12.2, weight: .semibold)).foregroundStyle(.white.opacity(0.93))
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(XMColor.heroGradient, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(.white.opacity(0.6), lineWidth: 1))
        .shadow(color: XMColor.blue.opacity(0.22), radius: 16, y: 8)
    }

    // MARK: 分享出去

    private var shareCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text("📤").font(.system(size: 17))
                Text("分享我的账本").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                FunPill(text: "本地加密", emoji: "🔐", index: 1)
            }
            Text("当前账本共 \(store.data.transactions.count) 笔流水、\(store.data.accounts.count) 个账户。账单较多时二维码会装不下，请使用 AirDrop / 文件分享。")
                .font(.system(size: 12.2, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(2)
            HStack(spacing: 10) {
                CandyButton(title: "生成分享二维码", emoji: "🔳", index: 0) { generateQR() }
                CandyButton(title: "生成分享文件", emoji: "📦", index: 4) { generateFile() }
                Spacer(minLength: 0)
            }
            if let qrError {
                Text("⚠️ \(qrError)").font(.system(size: 12, weight: .semibold)).foregroundStyle(XMColor.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let qrImage {
                VStack(spacing: 9) {
                    Image(uiImage: qrImage)
                        .interpolation(.none)
                        .resizable().scaledToFit()
                        .frame(width: 210, height: 210)
                        .padding(12)
                        .background(Color.white, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(XMColor.blue.opacity(0.18), lineWidth: 1))
                    Text(shareSummary).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                        .multilineTextAlignment(.center)
                    if let qrString {
                        Button {
                            UIPasteboard.general.string = qrString
                            store.showToast("分享码已复制，可发给对方粘贴", style: .success)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "doc.on.doc")
                                Text("复制分享码文字")
                            }
                            .font(.system(size: 12.5, weight: .semibold)).foregroundStyle(XMColor.blue)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .frame(maxWidth: .infinity)
            }
            if let exportFileURL {
                ShareLink(item: exportFileURL) {
                    HStack(spacing: 7) {
                        Image(systemName: "square.and.arrow.up")
                        Text("AirDrop / 存储为文件（\(exportFileURL.lastPathComponent)）")
                    }
                    .font(XMFont.rounded(14.5, weight: .semibold)).foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 46)
                    .background(XMColor.blue, in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func generateQR() {
        qrError = nil
        let bundle = store.makeSyncBundle(deviceName: UIDevice.current.name)
        shareSummary = OfflineFamilyShareCodec.summary(of: bundle)
        if let code = OfflineFamilyShareCodec.encodeQRString(bundle), let img = OfflineFamilyShareCodec.qrImage(from: code) {
            qrString = code
            qrImage = img
            Haptics.success()
        } else {
            qrImage = nil
            qrString = nil
            qrError = "当前账本内容较大，二维码容量装不下；请点「生成分享文件」用 AirDrop 或文件 App 分享。"
        }
    }

    private func generateFile() {
        qrError = nil
        let bundle = store.makeSyncBundle(deviceName: UIDevice.current.name)
        shareSummary = OfflineFamilyShareCodec.summary(of: bundle)
        do {
            let data = try OfflineFamilyShareCodec.encodeFile(bundle)
            let dir = FileManager.default.temporaryDirectory.appendingPathComponent("LedgerFamily", isDirectory: true)
            try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            let url = dir.appendingPathComponent("Ledger-家庭共享-\(DateKey.todayKey()).\(OfflineFamilyShareCodec.fileExtension)")
            try data.write(to: url, options: .atomic)
            exportFileURL = url
            Haptics.success()
        } catch {
            qrError = "生成分享文件失败：\(error.localizedDescription)"
        }
    }

    // MARK: 接收

    private var receiveCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Text("📥").font(.system(size: 17))
                Text("接收家人的账本").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            }
            HStack(spacing: 10) {
                CandyButton(title: "扫描二维码", emoji: "📷", index: 2) {
                    if DataScannerViewController.isSupported { showScanner = true } else {
                        showMessage("这台设备不支持实时扫码，请让对方复制分享码或发文件。", error: true)
                    }
                }
                CandyButton(title: "选择分享文件", emoji: "📂", index: 3) { showImporter = true }
                CandyButton(title: "粘贴分享码", emoji: "📋", index: 1) {
                    withAnimation(.spring(response: 0.35, dampingFraction: 0.82)) { showPaste.toggle() }
                }
                    .padding(.top, 1)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            if showPaste {
                TextEditor(text: $pastedCode)
                    .font(.system(size: 12.5)).foregroundStyle(XMColor.textPrimary)
                    .scrollContentBackground(.hidden)
                    .frame(minHeight: 90)
                    .padding(8)
                    .background(Color.white.opacity(0.6), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(alignment: .topLeading) {
                        if pastedCode.isEmpty {
                            Text("粘贴以 LEDGERFAMILY4: 开头的分享码")
                                .font(.system(size: 12)).foregroundStyle(XMColor.textTertiary)
                                .padding(.horizontal, 13).padding(.vertical, 15).allowsHitTesting(false)
                        }
                    }
                GlassPrimaryButton("解析分享码", systemImage: "qrcode.viewfinder", isEnabled: !pastedCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                    receive(code: pastedCode, source: "分享码")
                    pastedCode = ""
                }
            }
            if let message {
                Text(message)
                    .font(.system(size: 12.2, weight: .semibold))
                    .foregroundStyle(messageIsError ? XMColor.red : XMColor.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private func previewCard(_ bundle: SyncBundle) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("🔎").font(.system(size: 17))
                Text("待合并的账本").font(XMFont.rounded(16, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                Spacer()
                Text(pendingSource).font(.system(size: 11, weight: .bold)).foregroundStyle(XMColor.blue)
                    .padding(.horizontal, 9).padding(.vertical, 4)
                    .background(XMColor.blue.opacity(0.10), in: Capsule())
            }
            Text(OfflineFamilyShareCodec.summary(of: bundle))
                .font(.system(size: 13.5, weight: .semibold)).foregroundStyle(XMColor.textPrimary)
            Text("导出时间：\(bundle.exportedAt.formatted(date: .abbreviated, time: .shortened)) · 仅合并去重，不会删除本机已有账单")
                .font(.system(size: 11.5, weight: .medium)).foregroundStyle(XMColor.textSecondary)
            HStack(spacing: 10) {
                GlassPrimaryButton("确认合并到本机", systemImage: "arrow.down.doc.fill", isEnabled: true) {
                    let res = store.mergeRemoteBundle(bundle)
                    if res.changed { Haptics.success() }
                    store.showToast("离线合并完成：\(res.report.summary)", style: .success)
                    showMessage("✅ 已合并：\(res.report.summary)", error: false)
                    pendingBundle = nil
                }
                Button("取消") { pendingBundle = nil }
                    .font(XMFont.rounded(14, weight: .semibold)).foregroundStyle(XMColor.textSecondary)
                    .buttonStyle(.plain)
            }
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 24)
    }

    private var notesCard: some View {
        VStack(alignment: .leading, spacing: 7) {
            Text("🛡️ 离线共享说明").font(XMFont.rounded(14.5, weight: .bold)).foregroundStyle(XMColor.textPrimary)
            Text("• 分享文件与分享码都包含账本校验和，被截断或改坏会直接拒绝导入。\n• 合并采用 Ledger 同步信封去重规则：同一笔不会重复入账，冲突以较新的记录为准。\n• 想只共享家庭共同账本，可先在「多账本」里切换到家庭账本再分享。")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(XMColor.textSecondary).lineSpacing(3)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading).glassCard(radius: 22)
    }

    // MARK: 处理接收

    private func receive(code: String, source: String) {
        do {
            let bundle = try OfflineFamilyShareCodec.decodeQRString(code)
            pendingBundle = bundle
            pendingSource = source
            showMessage("已解析成功，请确认合并。", error: false)
            Haptics.success()
        } catch {
            pendingBundle = nil
            showMessage("❌ \(error.localizedDescription)", error: true)
        }
    }

    private func handleFile(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let e):
            showMessage("❌ 选择文件失败：\(e.localizedDescription)", error: true)
        case .success(let urls):
            guard let url = urls.first else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            do {
                let raw = try Data(contentsOf: url)
                let bundle = try OfflineFamilyShareCodec.decodeFile(raw)
                pendingBundle = bundle
                pendingSource = "文件"
                showMessage("文件校验通过，请确认合并。", error: false)
            } catch {
                pendingBundle = nil
                showMessage("❌ \(error.localizedDescription)", error: true)
            }
        }
    }

    private func showMessage(_ text: String, error: Bool) {
        message = text
        messageIsError = error
    }
}

// MARK: - 系统 VisionKit 二维码扫描

struct QRScannerContainer: View {
    @Environment(\.dismiss) private var dismiss
    let onFound: (String) -> Void

    var body: some View {
        ZStack {
            if DataScannerViewController.isSupported {
                QRScannerRepresentable { code in
                    onFound(code)
                    dismiss()
                }
                .ignoresSafeArea()
                VStack(spacing: 8) {
                    Text("对准家人屏幕上的 Ledger 二维码")
                        .font(XMFont.rounded(15, weight: .bold)).foregroundStyle(.white)
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(Color.black.opacity(0.55), in: Capsule())
                    Text("二维码只会被本机读取，不会上传")
                        .font(.system(size: 12, weight: .medium)).foregroundStyle(.white.opacity(0.9))
                }
                .padding(.top, 76)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .allowsHitTesting(false)
            } else {
                Color(hex: 0xF4F9FF).ignoresSafeArea()
                VStack(spacing: 10) {
                    Text("📷").font(.system(size: 40))
                    Text("这台设备不支持实时扫码").font(XMFont.rounded(18, weight: .bold)).foregroundStyle(XMColor.textPrimary)
                    Text("请让对方「复制分享码文字」后发给你，再用「粘贴分享码」导入；或使用分享文件。")
                        .font(.system(size: 13, weight: .medium)).foregroundStyle(XMColor.textSecondary)
                        .multilineTextAlignment(.center).padding(.horizontal, 28)
                    Button("关闭") { dismiss() }
                        .font(XMFont.rounded(15, weight: .bold)).foregroundStyle(.white)
                        .padding(.horizontal, 26).padding(.vertical, 11)
                        .background(XMColor.blue, in: Capsule())
                        .buttonStyle(.plain)
                }
            }
            VStack {
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 14, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 38, height: 38)
                            .background(Color.black.opacity(0.5), in: Circle())
                    }
                    .buttonStyle(.plain)
                    .padding(16)
                }
                Spacer()
            }
        }
    }
}

struct QRScannerRepresentable: UIViewControllerRepresentable {
    let onFound: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onFound: onFound) }

    func makeUIViewController(context: Context) -> UIViewController {
        let host = UIViewController()
        guard DataScannerViewController.isSupported else { return host }
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode(symbologies: [.qr])],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isHighlightingEnabled: true
        )
        scanner.delegate = context.coordinator
        host.addChild(scanner)
        scanner.view.frame = host.view.bounds
        scanner.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        host.view.addSubview(scanner.view)
        scanner.didMove(toParent: host)
        DispatchQueue.main.async {
            try? scanner.startScanning()
        }
        return host
    }

    func updateUIViewController(_ uiViewController: UIViewController, context: Context) {}

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onFound: (String) -> Void
        private var done = false

        init(onFound: @escaping (String) -> Void) { self.onFound = onFound }

        func dataScanner(_ dataScanner: DataScannerViewController, didTapOn item: RecognizedItem) {
            handle(item, scanner: dataScanner)
        }

        func dataScanner(_ dataScanner: DataScannerViewController, didAdd addedItems: [RecognizedItem], allItems: [RecognizedItem]) {
            if let first = addedItems.first { handle(first, scanner: dataScanner) }
        }

        private func handle(_ item: RecognizedItem, scanner: DataScannerViewController) {
            guard !done, case .barcode(let barcode) = item, let code = barcode.payloadStringValue else { return }
            done = true
            scanner.stopScanning()
            DispatchQueue.main.async { [weak self] in self?.onFound(code) }
        }
    }
}