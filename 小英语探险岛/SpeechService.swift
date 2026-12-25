import Foundation
import AVFoundation
import Speech

enum SpeechError: LocalizedError {
    case unsupported
    case notAuthorized
    case noResult
    case busy

    var errorDescription: String? {
        switch self {
        case .unsupported: return "当前设备或系统语言不支持语音识别"
        case .notAuthorized: return "需要允许麦克风与语音识别权限"
        case .noResult: return "没有听清，再读一次试试"
        case .busy: return "正在听，请稍等"
        }
    }
}

// iOS 原生语音：AVSpeechSynthesizer 领读 + SFSpeechRecognizer 录音辨识
// 这是网页版做不到的部分（iOS Safari 不支持 Web Speech Recognition）
@MainActor
final class SpeechService: NSObject, ObservableObject, AVSpeechSynthesizerDelegate {
    static let shared = SpeechService()

    @Published var isSpeaking = false
    @Published var isListening = false
    @Published var permissionMessage = ""

    private let synth = AVSpeechSynthesizer()
    private var speakContinuation: CheckedContinuation<Void, Never>?
    private var audioEngine = AVAudioEngine()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var recognizeContinuation: CheckedContinuation<[String], Error>?
    private var collected: [String] = []
    private var didResume = false
    private var timeoutTask: Task<Void, Never>?

    override init() {
        super.init()
        synth.delegate = self
    }

    // MARK: - 领读（语音合成）

    func speak(_ text: String, kind: WordKind, rate: Float = 0.85) async {
        guard !text.isEmpty else { return }
        stopRecognition(silent: true)
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)
        } catch { return }

        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: kind.locale)
        u.rate = rate
        u.volume = 1.0
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in
            speakContinuation = c
            isSpeaking = true
            synth.speak(u)
        }
    }

    /// 教读：先读英文，再读中文
    func teach(en: String, zh: String) async {
        await speak(en, kind: .en, rate: 0.78)
        await speak(zh, kind: .zh, rate: 0.86)
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in self.finishSpeak() }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didCancel utterance: AVSpeechUtterance) {
        Task { @MainActor in self.finishSpeak() }
    }

    private func finishSpeak() {
        isSpeaking = false
        let c = speakContinuation
        speakContinuation = nil
        c?.resume()
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // MARK: - 权限

    func requestPermissions() async -> Bool {
        let speech = await withCheckedContinuation { (c: CheckedContinuation<SFSpeechRecognizerAuthorizationStatus, Never>) in
            SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) }
        }
        guard speech == .authorized else {
            permissionMessage = "请在「设置 → 小英语探险岛」中打开语音识别"
            return false
        }
        let mic: Bool
        if #available(iOS 17.0, *) {
            mic = await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
                AVAudioApplication.requestRecordPermission { c.resume(returning: $0) }
            }
        } else {
            mic = await withCheckedContinuation { (c: CheckedContinuation<Bool, Never>) in
                AVAudioSession.sharedInstance().requestRecordPermission { c.resume(returning: $0) }
            }
        }
        guard mic else {
            permissionMessage = "请在「设置 → 小英语探险岛」中打开麦克风"
            return false
        }
        permissionMessage = ""
        return true
    }

    // MARK: - 跟读辨识（语音识别）

    func recognize(kind: WordKind) async throws -> [String] {
        guard recognitionTask == nil, recognizeContinuation == nil else { throw SpeechError.busy }
        guard await requestPermissions() else { throw SpeechError.notAuthorized }
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: kind.locale)),
              recognizer.isAvailable else { throw SpeechError.unsupported }

        synth.stopSpeaking(at: .immediate)
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)
        } catch { throw SpeechError.unsupported }

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = false
        request.taskHint = .dictation
        recognitionRequest = request
        collected = []
        didResume = false

        let engine = audioEngine
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }
        engine.prepare()
        do { try engine.start() } catch {
            stopRecognition(silent: true)
            throw SpeechError.unsupported
        }
        isListening = true

        return try await withCheckedThrowingContinuation { (c: CheckedContinuation<[String], Error>) in
            recognizeContinuation = c
            recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
                guard let self else { return }
                Task { @MainActor in
                    if let result {
                        let alts = result.transcriptions.map { $0.formattedString }
                        if !alts.isEmpty { self.collected = alts }
                        if result.isFinal { self.finishRecognition(error: nil) }
                    }
                    if let error { self.finishRecognition(error: error) }
                }
            }
            timeoutTask = Task { @MainActor [weak self] in
                try? await Task.sleep(nanoseconds: 6_000_000_000)
                self?.finishRecognition(error: nil)
            }
        }
    }

    private func finishRecognition(error: Error?) {
        guard !didResume else { return }
        didResume = true
        timeoutTask?.cancel()
        timeoutTask = nil
        audioEngine.stop()
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        recognitionRequest = nil
        recognitionTask = nil
        isListening = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)

        let c = recognizeContinuation
        recognizeContinuation = nil
        let alts = collected.filter { !$0.isEmpty }
        if alts.isEmpty { c?.resume(throwing: error ?? SpeechError.noResult) }
        else { c?.resume(returning: alts) }
    }

    /// 静默取消（不回调自评兜底），用于切换页面
    func stopRecognition(silent: Bool) {
        guard recognitionTask != nil || recognizeContinuation != nil else { return }
        didResume = true
        timeoutTask?.cancel(); timeoutTask = nil
        if audioEngine.isRunning { audioEngine.stop() }
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionTask?.cancel()
        recognitionRequest = nil
        recognitionTask = nil
        isListening = false
        let c = recognizeContinuation
        recognizeContinuation = nil
        if silent { c?.resume(throwing: SpeechError.noResult) }
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }
}
