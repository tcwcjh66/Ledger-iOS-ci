import Foundation
import UIKit
import Vision

// MARK: - 拍照 / 截图识别：用系统 Vision 在设备本地识别文字（不联网、不上传）

@MainActor
enum ReceiptOCRService {

    /// 识别图片中的全部文字行（简体中文 + 英文，accurate 级别）
    static func recognizeText(in image: UIImage) async -> [String] {
        guard let cgImage = image.cgImage else { return [] }
        return await Task.detached(priority: .userInitiated) { () -> [String] in
            let request = VNRecognizeTextRequest()
            request.recognitionLevel = .accurate
            request.recognitionLanguages = ["zh-Hans", "en-US"]
            request.usesLanguageCorrection = true
            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
            } catch {
                return []
            }
            let observations = request.results ?? []
            return observations.compactMap { $0.topCandidates(1).first?.string }
        }.value
    }
}
