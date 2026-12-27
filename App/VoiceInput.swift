import AVFoundation
import Observation
import Speech

/// Recunoaștere vocală în română. Folosește modelul de pe telefon dacă iOS îl oferă pentru ro-RO,
/// altfel serverele Apple (gratuit, dar cere internet).
@MainActor
@Observable
final class VoiceInput {
    private(set) var isListening = false
    private(set) var transcript = ""
    private(set) var onDevice = false
    var error: String?

    @ObservationIgnored private let engine = AVAudioEngine()
    @ObservationIgnored private let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "ro-RO"))
    @ObservationIgnored private var request: SFSpeechAudioBufferRecognitionRequest?
    @ObservationIgnored private var task: SFSpeechRecognitionTask?

    func start() async {
        error = nil
        transcript = ""
        guard await Self.authorize(), let recognizer, recognizer.isAvailable else {
            error = "Recunoașterea vocală în română nu e disponibilă sau nu e permisă."
            return
        }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.record, mode: .measurement, options: .duckOthers)
            try session.setActive(true, options: .notifyOthersOnDeactivation)

            let request = SFSpeechAudioBufferRecognitionRequest()
            onDevice = recognizer.supportsOnDeviceRecognition
            request.requiresOnDeviceRecognition = onDevice
            request.contextualStrings = ["Netflix", "YouTube", "televizorul", "volumul", "canalul"]
            self.request = request

            Self.installTap(on: engine, request: request)
            engine.prepare()
            try engine.start()
            task = Self.recognize(with: recognizer, request: request) { [weak self] text in
                guard let self else { return }
                Task { @MainActor in self.transcript = text }
            }
            isListening = true
        } catch {
            self.error = error.localizedDescription
            tearDown()
        }
    }

    /// Oprește microfonul și întoarce ce s-a înțeles.
    func stop() async -> String {
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        request?.endAudio()
        try? await Task.sleep(for: .milliseconds(700))
        let result = transcript
        tearDown()
        return result
    }

    private func tearDown() {
        task?.cancel()
        task = nil
        request = nil
        isListening = false
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    // Callback-urile audio vin pe alte fire, deci sunt create în afara MainActor.
    private nonisolated static func installTap(on engine: AVAudioEngine, request: SFSpeechAudioBufferRecognitionRequest) {
        let node = engine.inputNode
        node.installTap(onBus: 0, bufferSize: 1024, format: node.outputFormat(forBus: 0)) { buffer, _ in
            request.append(buffer)
        }
    }

    private nonisolated static func recognize(with recognizer: SFSpeechRecognizer,
                                              request: SFSpeechAudioBufferRecognitionRequest,
                                              onText: @escaping @Sendable (String) -> Void) -> SFSpeechRecognitionTask {
        recognizer.recognitionTask(with: request) { result, _ in
            if let result { onText(result.bestTranscription.formattedString) }
        }
    }

    private nonisolated static func authorize() async -> Bool {
        let speech = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0 == .authorized) }
        }
        guard speech else { return false }
        return await AVAudioApplication.requestRecordPermission()
    }
}
