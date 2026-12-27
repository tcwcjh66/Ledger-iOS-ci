import Foundation
#if canImport(CryptoKit)
import CryptoKit
#endif

// MARK: - 备份加密（AES-256-GCM，口令经盐 + 迭代 SHA-256 派生密钥；仅在设备本地完成）

enum BackupCryptoError: LocalizedError {
    case unavailable
    case emptyPassword
    case corrupted
    case wrongPassword

    var errorDescription: String? {
        switch self {
        case .unavailable: return "当前环境不支持加密备份"
        case .emptyPassword: return "口令不能为空"
        case .corrupted: return "加密备份文件已损坏或不完整"
        case .wrongPassword: return "口令不对，无法解密这份备份"
        }
    }
}

enum BackupCrypto {
    /// 文件头：Ledger 加密备份 v1
    static let magic = Data("LGB1".utf8)

    static func isEncrypted(_ raw: Data) -> Bool {
        raw.count > magic.count + 16 && raw.starts(with: magic)
    }

    /// 加密：输出 = "LGB1" + 16 字节随机盐 + AES-GCM combined（nonce + 密文 + 认证标签）
    static func encrypt(_ plain: Data, password: String) throws -> Data {
        guard !password.isEmpty else { throw BackupCryptoError.emptyPassword }
        #if canImport(CryptoKit)
        var salt = [UInt8](repeating: 0, count: 16)
        for i in 0..<salt.count { salt[i] = UInt8.random(in: 0...255) }
        let saltData = Data(salt)
        let key = deriveKey(password: password, salt: saltData)
        let sealed = try AES.GCM.seal(plain, using: key)
        guard let combined = sealed.combined else { throw BackupCryptoError.corrupted }
        var out = magic
        out.append(saltData)
        out.append(combined)
        return out
        #else
        throw BackupCryptoError.unavailable
        #endif
    }

    static func decrypt(_ raw: Data, password: String) throws -> Data {
        guard !password.isEmpty else { throw BackupCryptoError.emptyPassword }
        #if canImport(CryptoKit)
        guard isEncrypted(raw) else { throw BackupCryptoError.corrupted }
        let saltData = raw.subdata(in: magic.count..<(magic.count + 16))
        let combined = raw.subdata(in: (magic.count + 16)..<raw.count)
        let key = deriveKey(password: password, salt: saltData)
        do {
            let box = try AES.GCM.SealedBox(combined: combined)
            return try AES.GCM.open(box, using: key)
        } catch {
            throw BackupCryptoError.wrongPassword
        }
        #else
        throw BackupCryptoError.unavailable
        #endif
    }

    #if canImport(CryptoKit)
    /// 5000 轮迭代 SHA-256，抵御对导出口令的暴力枚举
    private static func deriveKey(password: String, salt: Data) -> SymmetricKey {
        var digest = Data(SHA256.hash(data: Data(password.utf8) + salt))
        for _ in 1..<5000 {
            var input = Data()
            input.append(digest)
            input.append(salt)
            digest = Data(SHA256.hash(data: input))
        }
        return SymmetricKey(data: digest)
    }
    #endif
}