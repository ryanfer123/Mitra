import AVFoundation
import Speech

@MainActor
final class Voice: NSObject, AVSpeechSynthesizerDelegate {
    private let engine = AVAudioEngine()
    private var request: SFSpeechAudioBufferRecognitionRequest?
    private var hasTap = false
    private var recognition: SFSpeechRecognitionTask?
    private var session = UUID()
    private let speaker = AVSpeechSynthesizer()

    private var cues: [ObjectIdentifier: String] = [:]
    var highlight: ((String?) -> Void)?

    func speak(_ lines: [(id: String, text: String)], language: String? = nil) {
        speaker.stopSpeaking(at: .immediate)
        cues.removeAll()
        enqueue(lines, language: language)
    }

    // Keep previously queued sentences playing while the gateway sends the rest.
    func enqueue(_ lines: [(id: String, text: String)], language: String? = nil) {
        speaker.delegate = self
        for line in lines {
            let utterance = AVSpeechUtterance(string: line.text)
            if let language { utterance.voice = AVSpeechSynthesisVoice(language: language) }
            cues[ObjectIdentifier(utterance)] = line.id
            speaker.speak(utterance)
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        let key = ObjectIdentifier(utterance)
        Task { @MainActor in
            if let id = cues[key] { highlight?(id) }
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        let key = ObjectIdentifier(utterance)
        Task { @MainActor in
            if cues.removeValue(forKey: key) != nil && cues.isEmpty { highlight?(nil) }
        }
    }

    func stop() {
        cues.removeAll()
        highlight?(nil)
        session = UUID()
        endInput()
        recognition?.cancel()
        recognition = nil
        speaker.stopSpeaking(at: .immediate)
    }

    func endInput() {
        if engine.isRunning { engine.stop() }
        if hasTap {
            engine.inputNode.removeTap(onBus: 0)
            hasTap = false
        }
        request?.endAudio()
        request = nil
    }

    enum Phase {
        case speechPermission, micPermission, ready
        var prompt: String {
            switch self {
            case .speechPermission: "Allow Speech Recognition for Mitra"
            case .micPermission: "Allow microphone access for Mitra"
            case .ready: "Speak a command"
            }
        }
    }

    static var canDictate: Bool {
        SFSpeechRecognizer.authorizationStatus() == .authorized &&
        AVCaptureDevice.authorizationStatus(for: .audio) == .authorized &&
        SFSpeechRecognizer(locale: Locale(identifier: "en-US"))?.supportsOnDeviceRecognition == true
    }

    func listen(status: (Phase) -> Void, level: @escaping @MainActor @Sendable (Float) -> Void, update: @escaping @MainActor (String?, Bool, String?) -> Void) async {
        let current = session
        var permission = SFSpeechRecognizer.authorizationStatus()
        if permission == .notDetermined {
            status(.speechPermission)
            permission = await withCheckedContinuation { continuation in
                SFSpeechRecognizer.requestAuthorization { @Sendable permission in continuation.resume(returning: permission) }
            }
        }
        guard current == session else { return }
        var allowed = permission == .authorized && AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
        if permission == .authorized && AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined {
            status(.micPermission)
            allowed = await AVCaptureDevice.requestAccess(for: .audio)
        }
        guard current == session else { return }
        guard allowed else {
            update(nil, true, "Allow microphone and speech recognition in System Settings to dictate.")
            return
        }
        guard current == session else { return }
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US")),
              recognizer.isAvailable, recognizer.supportsOnDeviceRecognition else {
            update(nil, true, "On-device English recognition is unavailable. Type a command instead.")
            return
        }
        let request = SFSpeechAudioBufferRecognitionRequest()
        request.requiresOnDeviceRecognition = true
        request.shouldReportPartialResults = true
        request.contextualStrings = ["Saturn", "Saturn in Hindi", "Scan downloads", "Read clipboard", "Capture text"]
        self.request = request
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            update(nil, true, "No microphone available.")
            return
        }
        // The audio callback runs off the main actor.
        input.installTap(onBus: 0, bufferSize: 1024, format: format, block: Self.tap(request) { [weak self] value in
            guard self?.session == current else { return }
            level(value)
        })
        hasTap = true
        do { try engine.start() } catch {
            update(nil, true, error.localizedDescription)
            return
        }
        status(.ready)
        recognition = recognizer.recognitionTask(with: request) { @Sendable [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let done = result?.isFinal == true || error != nil
            let failure = error?.localizedDescription
            Task { @MainActor in
                guard current == self?.session else { return }
                update(text, done, failure)
            }
        }
        try? await Task.sleep(for: .seconds(30))
        if current == session { update(nil, true, nil) }
    }

    nonisolated private static func tap(_ request: SFSpeechAudioBufferRecognitionRequest,
                                        meter: @escaping @MainActor @Sendable (Float) -> Void) -> AVAudioNodeTapBlock {
        { buffer, _ in
            request.append(buffer)
            guard let samples = buffer.floatChannelData?[0] else { return }
            var peak: Float = 0
            for i in stride(from: 0, to: Int(buffer.frameLength), by: 4) {
                peak = max(peak, abs(samples[i]))
            }
            let value = min(1, peak * 6)
            Task { @MainActor in meter(value) }
        }
    }
}
