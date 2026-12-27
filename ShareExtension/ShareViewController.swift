import UIKit
import UniformTypeIdentifiers

// MARK: - Ledger 分享扩展：从相册 / 微信 / 支付宝分享截图 → 写入剪贴板 → 打开 xiaoman://scan?clipboard=1

final class ShareViewController: UIViewController {

    private let card = UIView()
    private let titleLabel = UILabel()
    private let subtitleLabel = UILabel()
    private let statusLabel = UILabel()
    private let openButton = UIButton(type: .system)
    private let cancelButton = UIButton(type: .system)

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = UIColor(red: 0.93, green: 0.97, blue: 1.0, alpha: 1)
        buildUI()
        loadSharedImage { [weak self] image in
            guard let self else { return }
            if let image {
                UIPasteboard.general.image = image
                self.statusLabel.text = "截图已放进剪贴板，点下面按钮打开 Ledger 自动识别。"
                self.statusLabel.textColor = UIColor(red: 0.18, green: 0.45, blue: 0.82, alpha: 1)
                self.openButton.isEnabled = true
                self.openButton.alpha = 1
            } else {
                self.statusLabel.text = "没有找到可识别的截图，请返回重新选择图片。"
                self.statusLabel.textColor = UIColor.systemOrange
                self.openButton.isEnabled = false
                self.openButton.alpha = 0.5
            }
        }
    }

    private func buildUI() {
        card.backgroundColor = .white
        card.layer.cornerRadius = 26
        card.layer.cornerCurve = .continuous
        card.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(card)

        let icon = UILabel()
        icon.text = "🐳"
        icon.font = UIFont.systemFont(ofSize: 52)
        icon.textAlignment = .center
        icon.translatesAutoresizingMaskIntoConstraints = false

        titleLabel.text = "发给 Ledger 截图记账"
        titleLabel.font = UIFont.systemFont(ofSize: 21, weight: .heavy)
        titleLabel.textColor = UIColor(red: 0.11, green: 0.19, blue: 0.34, alpha: 1)
        titleLabel.textAlignment = .center
        titleLabel.translatesAutoresizingMaskIntoConstraints = false

        subtitleLabel.text = "自动把这张截图带入本机 OCR，识别金额与商户后由你确认入账，不上传图片。"
        subtitleLabel.font = UIFont.systemFont(ofSize: 13, weight: .medium)
        subtitleLabel.textColor = UIColor(red: 0.42, green: 0.48, blue: 0.57, alpha: 1)
        subtitleLabel.numberOfLines = 0
        subtitleLabel.textAlignment = .center
        subtitleLabel.translatesAutoresizingMaskIntoConstraints = false

        statusLabel.text = "正在读取分享的图片…"
        statusLabel.font = UIFont.systemFont(ofSize: 12.5, weight: .semibold)
        statusLabel.textColor = UIColor(red: 0.42, green: 0.48, blue: 0.57, alpha: 1)
        statusLabel.numberOfLines = 0
        statusLabel.textAlignment = .center
        statusLabel.translatesAutoresizingMaskIntoConstraints = false

        openButton.setTitle("打开 Ledger 并识别", for: .normal)
        openButton.setTitleColor(.white, for: .normal)
        openButton.titleLabel?.font = UIFont.systemFont(ofSize: 16, weight: .bold)
        openButton.backgroundColor = UIColor(red: 0.24, green: 0.58, blue: 0.97, alpha: 1)
        openButton.layer.cornerRadius = 18
        openButton.layer.cornerCurve = .continuous
        openButton.isEnabled = false
        openButton.alpha = 0.5
        openButton.translatesAutoresizingMaskIntoConstraints = false
        openButton.addTarget(self, action: #selector(openLedger), for: .touchUpInside)

        cancelButton.setTitle("取消", for: .normal)
        cancelButton.setTitleColor(UIColor(red: 0.42, green: 0.48, blue: 0.57, alpha: 1), for: .normal)
        cancelButton.titleLabel?.font = UIFont.systemFont(ofSize: 15, weight: .semibold)
        cancelButton.translatesAutoresizingMaskIntoConstraints = false
        cancelButton.addTarget(self, action: #selector(cancelTapped), for: .touchUpInside)

        [icon, titleLabel, subtitleLabel, statusLabel, openButton, cancelButton].forEach { card.addSubview($0) }
        NSLayoutConstraint.activate([
            card.centerXAnchor.constraint(equalTo: view.centerXAnchor),
            card.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            card.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            card.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            icon.topAnchor.constraint(equalTo: card.topAnchor, constant: 26),
            icon.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            titleLabel.topAnchor.constraint(equalTo: icon.bottomAnchor, constant: 8),
            titleLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 20),
            titleLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -20),
            subtitleLabel.topAnchor.constraint(equalTo: titleLabel.bottomAnchor, constant: 8),
            subtitleLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 24),
            subtitleLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -24),
            statusLabel.topAnchor.constraint(equalTo: subtitleLabel.bottomAnchor, constant: 12),
            statusLabel.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 24),
            statusLabel.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -24),
            openButton.topAnchor.constraint(equalTo: statusLabel.bottomAnchor, constant: 16),
            openButton.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 22),
            openButton.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -22),
            openButton.heightAnchor.constraint(equalToConstant: 48),
            cancelButton.topAnchor.constraint(equalTo: openButton.bottomAnchor, constant: 8),
            cancelButton.centerXAnchor.constraint(equalTo: card.centerXAnchor),
            cancelButton.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -16),
            cancelButton.heightAnchor.constraint(equalToConstant: 32)
        ])
    }

    private func loadSharedImage(completion: @escaping (UIImage?) -> Void) {
        let items = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
        let providers = items.flatMap { $0.attachments ?? [] }
        load(from: providers, index: 0, completion: completion)
    }

    private func load(from providers: [NSItemProvider], index: Int, completion: @escaping (UIImage?) -> Void) {
        guard index < providers.count else { completion(nil); return }
        let provider = providers[index]
        let imageType = UTType.image.identifier
        let fileType = UTType.fileURL.identifier
        if provider.hasItemConformingToTypeIdentifier(imageType) {
            provider.loadItem(forTypeIdentifier: imageType, options: nil) { [weak self] item, _ in
                var image: UIImage?
                if let img = item as? UIImage { image = img }
                else if let data = item as? Data { image = UIImage(data: data) }
                else if let url = item as? URL, let data = try? Data(contentsOf: url) { image = UIImage(data: data) }
                DispatchQueue.main.async {
                    if let image { completion(image) }
                    else { self?.load(from: providers, index: index + 1, completion: completion) }
                }
            }
        } else if provider.hasItemConformingToTypeIdentifier(fileType) {
            provider.loadItem(forTypeIdentifier: fileType, options: nil) { [weak self] item, _ in
                var image: UIImage?
                if let url = item as? URL, let data = try? Data(contentsOf: url) { image = UIImage(data: data) }
                DispatchQueue.main.async {
                    if let image { completion(image) }
                    else { self?.load(from: providers, index: index + 1, completion: completion) }
                }
            }
        } else {
            load(from: providers, index: index + 1, completion: completion)
        }
    }

    @objc private func openLedger() {
        guard let url = URL(string: "xiaoman://scan?clipboard=1") else { return }
        var responder: UIResponder? = self
        let selector = NSSelectorFromString("openURL:")
        while let current = responder {
            if current.responds(to: selector) {
                current.perform(selector, with: url)
                break
            }
            responder = current.next
        }
        extensionContext?.completeRequest(returningItems: [], completionHandler: nil)
    }

    @objc private func cancelTapped() {
        extensionContext?.cancelRequest(withError: NSError(domain: "com.xiaoman.ledger.share", code: 0, userInfo: [NSLocalizedDescriptionKey: "用户取消"]))
    }
}
