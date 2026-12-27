import Foundation

// MARK: - v3.8 安全 2.0：后台自动锁定策略（纯函数，可单测）

enum AutoLockPolicy {
    static let options: [Int] = [0, 30, 60, 300]

    static func label(seconds: Int, lang: String) -> String {
        let en = lang == AppLanguage.en.rawValue
        switch seconds {
        case 0: return en ? "Immediately" : "立即"
        case 30: return en ? "After 30 seconds" : "30 秒后"
        case 60: return en ? "After 1 minute" : "1 分钟后"
        case 300: return en ? "After 5 minutes" : "5 分钟后"
        default: return "\(seconds)s"
        }
    }

    /// 进入后台的时间为 backgroundedAt；回到前台 now；超时（或 0 秒立即）返回 true
    static func shouldLock(backgroundedAt: Date?, now: Date, timeoutSeconds: Int) -> Bool {
        let timeout = max(0, timeoutSeconds)
        // 只有真正进入过后台才谈得上自动锁定；冷启动 / 前台刷新时 backgroundedAt 为空
        guard let start = backgroundedAt else { return false }
        if timeout == 0 { return true }
        return now.timeIntervalSince(start) >= Double(timeout)
    }
}
