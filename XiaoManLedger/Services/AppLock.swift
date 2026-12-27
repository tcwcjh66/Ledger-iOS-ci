import Foundation
import LocalAuthentication
import Observation

// MARK: - 面容 ID / 触控 ID 应用锁（回退到设备密码）

@MainActor
@Observable
final class AppLockManager {
    var isLocked = false
    var isAuthenticating = false
    var lastErrorText: String?

    nonisolated init() {}

    /// 设备是否支持生物识别（Face ID / Touch ID）
    var biometryAvailable: Bool {
        let ctx = LAContext()
        var err: NSError?
        return ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &err)
    }

    var biometryName: String {
        let ctx = LAContext()
        var err: NSError?
        _ = ctx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &err)
        switch ctx.biometryType {
        case .faceID: return "Face ID"
        case .touchID: return "Touch ID"
        case .opticID: return "Optic ID"
        default: return "面容 / 密码"
        }
    }

    /// 进入后台或重新打开时调用
    func lockIfNeeded(enabled: Bool) {
        guard enabled else { isLocked = false; return }
        isLocked = true
        lastErrorText = nil
    }

    func unlock() async {
        guard !isAuthenticating else { return }
        isAuthenticating = true
        defer { isAuthenticating = false }
        let ctx = LAContext()
        ctx.localizedFallbackTitle = "输入设备密码"
        let ok: Bool
        do {
            ok = try await ctx.evaluatePolicy(.deviceOwnerAuthentication, localizedReason: "验证身份以解锁 Ledger 账本")
        } catch {
            ok = false
            lastErrorText = "验证未通过，可以再试一次"
        }
        if ok {
            withAnimationIfPossible()
        }
    }

    private func withAnimationIfPossible() {
        isLocked = false
        lastErrorText = nil
    }
}
