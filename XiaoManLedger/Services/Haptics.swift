import Foundation
#if canImport(UIKit)
import UIKit
#endif
#if canImport(AudioToolbox)
import AudioToolbox
#endif

// MARK: - 触感反馈 + 可选本地系统音效（不引第三方、无版权素材）

enum Haptics {
    static let soundKey = "xm.sound.enabled"

    static var soundEnabled: Bool {
        if UserDefaults.standard.object(forKey: soundKey) == nil { return true }
        return UserDefaults.standard.bool(forKey: soundKey)
    }

    static func tap() {
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        #endif
    }

    static func soft() {
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
        #endif
    }

    static func success() {
        #if canImport(UIKit)
        UINotificationFeedbackGenerator().notificationOccurred(.success)
        #endif
        if soundEnabled { play(1057) }
    }

    static func warning() {
        #if canImport(UIKit)
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
        #endif
    }

    static func coin() {
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        #endif
        if soundEnabled { play(1104) }
    }

    static func doubleTap() {
        #if canImport(UIKit)
        UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        }
        #endif
        if soundEnabled { play(1105) }
    }

    static func play(_ id: SystemSoundID) {
        #if canImport(AudioToolbox) && os(iOS)
        AudioServicesPlaySystemSound(id)
        #endif
    }
}
