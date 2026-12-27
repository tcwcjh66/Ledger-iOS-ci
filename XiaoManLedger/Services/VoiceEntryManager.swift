import Foundation
import Speech
import AVFoundation
import Combine

// MARK: - v3.4 语音记账：系统 Speech 框架本地识别，转成文字后交给 QuickParser
// 仅使用设备端识别（supportsOnDeviceRecognition），不上传音频；首次使用需授权麦克风与语音识别。

@MainActor
final class VoiceEntryManager: NSObject, ObservableObject {
    @Published var transcript: String = ""
    @Published var isRecording: Bool = false
    @Published var statusText: String = "点麦克风开始说话"
    @Published var errorText: String?

    private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "zh-CN"))
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private let audioEngine = AVAudioEngine()

    var onTranscript: ((String) -> Void)?

    func requestAuthorization() async -> Bool {
        let speechStatus: SFSpeechRecognizerAuthorizationStatus = await withCheckedContinuation { cont in
            SFSpeechRecognizer.requestAuthorization { cont.resume(returning: $0) }
        }
        let micGranted: Bool = await withCheckedContinuation { cont in
            AVAudioApplication.requestRecordPermission { cont.resume(returning: $0) }
        }
        let ok = speechStatus == .authorized && micGranted
        if !ok {
            errorText = speechStatus == .denied || speechStatus == .restricted
                ? "语音识别权限被关闭了，去 设置 → Ledger 打开「语音识别」和「麦克风」"
                : "麦克风权限被关闭了，去 设置 → Ledger 打开「麦克风」"
        }
        return ok
    }

    func toggle() async {
        if isRecording { stop() } else { await start() }
    }

    func start() async {
        errorText = nil
        guard await requestAuthorization() else { return }
        guard let recognizer = speechRecognizer, recognizer.isAvailable else {
            errorText = "这台设备暂时无法使用中文语音识别"
            return
        }
        cancelTask()
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: [.duckOthers])
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let request = SFSpeechAudioBufferRecognitionRequest()
            request.shouldReportPartialResults = true
            if recognizer.supportsOnDeviceRecognition { request.requiresOnDeviceRecognition = true }
            recognitionRequest = request

            let input = audioEngine.inputNode
            let format = input.outputFormat(forBus: 0)
            input.removeTap(onBus: 0)
            input.installTap(onBus: 0, bufferSize: 1024, format: format) { [weak request] buffer, _ in
                request?.append(buffer)
            }
            audioEngine.prepare()
            try audioEngine.start()

            recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
                Task { @MainActor in
                    guard let self else { return }
                    if let result {
                        let text = result.bestTranscription.formattedString
                        self.transcript = text
                        self.onTranscript?(text)
                        self.statusText = result.isFinal ? "识别完成，确认一下就能记账" : "正在听…说完再点一次结束"
                    }
                    if error != nil, self.isRecording {
                        self.statusText = self.transcript.isEmpty ? "没听清，再试一次" : "已停止，确认一下文字"
                    }
                }
            }
            transcript = ""
            isRecording = true
            statusText = "正在听…比如「昨天打车 32 块微信」"
        } catch {
            errorText = "麦克风启动失败：\(error.localizedDescription)"
            stop()
        }
    }

    func stop() {
        if audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        recognitionRequest = nil
        recognitionTask = nil
        isRecording = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        if statusText.hasPrefix("正在听") { statusText = transcript.isEmpty ? "点麦克风开始说话" : "已停止，确认一下文字" }
    }

    private func cancelTask() {
        recognitionTask?.cancel()
        recognitionTask = nil
        recognitionRequest = nil
        if audioEngine.isRunning {
            audioEngine.stop()
            audioEngine.inputNode.removeTap(onBus: 0)
        }
    }

    deinit {
        if audioEngine.isRunning { audioEngine.stop() }
    }
}