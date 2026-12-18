import Foundation
import AVFoundation
import Speech

/// Listens briefly for a spoken "yes" or "no".
@MainActor
final class VoiceAnswerListener {
    enum Answer: Equatable { case yes, no, none }

    private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private var engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var task: SFSpeechRecognitionTask?
    private var continuation: CheckedContinuation<Answer, Never>?
    private var tapInstalled = false
    private var listenCount = 0

    static var isAuthorized: Bool {
        SFSpeechRecognizer.authorizationStatus() == .authorized
            && AVAudioApplication.shared.recordPermission == .granted
    }

    /// Asks for speech recognition and microphone permission. Returns true if both are allowed.
    static func requestPermissions() async -> Bool {
        let speechOK = await requestSpeechAuthorization()
        let micOK = await AVAudioApplication.requestRecordPermission()
        return speechOK && micOK
    }

    private nonisolated static func requestSpeechAuthorization() async -> Bool {
        await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { status in
                continuation.resume(returning: status == .authorized)
            }
        }
    }

    /// Listens until it hears an answer, the time runs out, or `cancel()` is called.
    func listen(timeout: TimeInterval) async -> Answer {
        guard let recognizer, recognizer.isAvailable, Self.isAuthorized else { return .none }
        listenCount += 1
        let thisListen = listenCount
        return await withCheckedContinuation { continuation in
            self.continuation = continuation
            do {
                try start(with: recognizer)
            } catch {
                print("Could not start listening: \(error)")
                finish(.none)
                return
            }
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(timeout))
                guard let self, self.listenCount == thisListen else { return }
                self.finish(.none)
            }
        }
    }

    func cancel() {
        finish(.none)
    }

    private func start(with recognizer: SFSpeechRecognizer) throws {
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }
        request.contextualStrings = ["yes", "no", "read it", "skip"]
        self.request = request

        // A fresh engine each time, so it picks up the current microphone and its format
        // after the audio has switched between speaking and listening.
        engine = AVAudioEngine()
        Self.installTap(on: engine.inputNode, feeding: request)
        tapInstalled = true
        engine.prepare()
        try engine.start()

        task = Self.startRecognition(recognizer: recognizer, request: request) { [weak self] text, ended in
            Task { @MainActor in
                guard let self else { return }
                if let text, let answer = Self.interpret(text) {
                    self.finish(answer)
                } else if ended {
                    self.finish(.none)
                }
            }
        }
    }

    // The audio tap and recognizer callbacks run on background threads, so they are
    // set up from nonisolated functions.
    private nonisolated static func installTap(on input: AVAudioInputNode, feeding request: SFSpeechAudioBufferRecognitionRequest) {
        let format = input.outputFormat(forBus: 0)
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }
    }

    private nonisolated static func startRecognition(
        recognizer: SFSpeechRecognizer,
        request: SFSpeechAudioBufferRecognitionRequest,
        handler: @escaping @Sendable (String?, Bool) -> Void
    ) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { result, error in
            handler(result?.bestTranscription.formattedString, error != nil || (result?.isFinal ?? false))
        }
    }

    private func finish(_ answer: Answer) {
        guard let continuation else { return }
        self.continuation = nil
        task?.cancel()
        task = nil
        request?.endAudio()
        request = nil
        if engine.isRunning { engine.stop() }
        if tapInstalled {
            engine.inputNode.removeTap(onBus: 0)
            tapInstalled = false
        }
        continuation.resume(returning: answer)
    }

    /// Turns what was heard into an answer, looking at whole words only.
    nonisolated static func interpret(_ text: String) -> Answer? {
        let words = text.lowercased()
            .components(separatedBy: CharacterSet.letters.inverted)
            .filter { !$0.isEmpty }
        let phrase = words.joined(separator: " ")
        let noWords: Set<String> = ["no", "nope", "nah", "skip", "pass", "cancel"]
        let yesWords: Set<String> = ["yes", "yeah", "yep", "yup", "sure", "ok", "okay", "please", "read"]
        if phrase.contains("not now") || phrase.contains("no thanks") || words.contains(where: noWords.contains) {
            return .no
        }
        if phrase.contains("go ahead") || words.contains(where: yesWords.contains) {
            return .yes
        }
        return nil
    }
}
