import Foundation
import UIKit
import CoreImage
import CoreImage.CIFilterBuiltins

// MARK: - 离线家庭共享 2.0：二维码 / AirDrop 文件 / 压缩编码（不经过任何服务器）

enum OfflineFamilyShareError: LocalizedError {
    case invalidCode
    case checksumMismatch
    case tooLargeForQR
    case imageFailed

    var errorDescription: String? {
        switch self {
        case .invalidCode: return "这不是有效的 Ledger 家庭分享码"
        case .checksumMismatch: return "分享码校验失败，可能被截断或修改过"
        case .tooLargeForQR: return "账单较多，二维码装不下，请改用 AirDrop / 存储为文件分享"
        case .imageFailed: return "二维码图片生成失败"
        }
    }
}

enum OfflineFamilyShareCodec {
    static let prefix = "LEDGERFAMILY4:"
    static let fileExtension = "ledgerfamily"

    /// AirDrop / 文件 App 用的完整分享文件（包含校验和）
    static func encodeFile(_ bundle: SyncBundle) throws -> Data {
        let payload = try SyncBundleCodec.encode(bundle)
        var out = Data("LGF4".utf8)
        out.append(Data(VaultCipher.checksum(payload).utf8))
        out.append(Data([0x0A]))
        out.append(payload)
        return out
    }

    static func decodeFile(_ raw: Data) throws -> SyncBundle {
        if raw.starts(with: Data("LGF4".utf8)) {
            let body = raw.dropFirst(4)
            guard let nl = body.firstIndex(of: 0x0A) else { throw OfflineFamilyShareError.invalidCode }
            let cs = String(data: body[body.startIndex..<nl], encoding: .utf8) ?? ""
            let payload = Data(body[body.index(after: nl)...])
            guard VaultCipher.checksum(payload) == cs else { throw OfflineFamilyShareError.checksumMismatch }
            return try SyncBundleCodec.decode(payload)
        }
        // 兼容直接选中的 JSON 同步文件
        return try SyncBundleCodec.decode(raw)
    }

    /// 二维码字符串：zlib 压缩 + Base64URL + 校验；内容过长返回 nil（让用户走文件分享）
    static func encodeQRString(_ bundle: SyncBundle, maxLength: Int = 2200) -> String? {
        guard let json = try? SyncBundleCodec.encode(bundle) else { return nil }
        guard let compressed = try? (json as NSData).compressed(using: .zlib) as Data else { return nil }
        let cs = VaultCipher.checksum(json).prefix(12)
        let body = base64URLEncode(compressed)
        let code = "\(prefix)\(cs).\(body)"
        guard code.count <= maxLength else { return nil }
        return code
    }

    static func decodeQRString(_ raw: String) throws -> SyncBundle {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix(prefix) else { throw OfflineFamilyShareError.invalidCode }
        let rest = String(trimmed.dropFirst(prefix.count))
        guard let dot = rest.firstIndex(of: ".") else { throw OfflineFamilyShareError.invalidCode }
        let cs = String(rest[..<dot])
        let body = String(rest[rest.index(after: dot)...])
        guard let compressed = base64URLDecode(body) else { throw OfflineFamilyShareError.invalidCode }
        guard let json = try? (compressed as NSData).decompressed(using: .zlib) as Data else { throw OfflineFamilyShareError.invalidCode }
        guard String(VaultCipher.checksum(json).prefix(12)) == cs else { throw OfflineFamilyShareError.checksumMismatch }
        return try SyncBundleCodec.decode(json)
    }

    static func base64URLEncode(_ data: Data) -> String {
        data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    static func base64URLDecode(_ s: String) -> Data? {
        var b = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b.count % 4 != 0 { b += "=" }
        return Data(base64Encoded: b)
    }

    /// 生成二维码 UIImage（高纠错等级 M）
    static func qrImage(from string: String, scale: CGFloat = 12) -> UIImage? {
        guard let data = string.data(using: .utf8) else { return nil }
        let filter = CIFilter.qrCodeGenerator()
        filter.message = data
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return nil }
        let transformed = output.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let context = CIContext()
        guard let cg = context.createCGImage(transformed, from: transformed.extent) else { return nil }
        return UIImage(cgImage: cg)
    }

    static func summary(of bundle: SyncBundle) -> String {
        "来自「\(bundle.deviceName)」的账本 · \(bundle.ledger.transactions.count) 笔流水 · \(bundle.ledger.accounts.count) 个账户"
    }
}