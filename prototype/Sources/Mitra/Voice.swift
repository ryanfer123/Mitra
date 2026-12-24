import AVFoundation
import Speech

@MainActor
final class Voice: NSObject, AVSpeechSynthesizerDelegate {
    private let engine = AVAudioEngine()
    private var hasTap = false
    private var recognition: SFSpeechRecognitionTask?
    private var session = UUID()
    private let speaker = AVSpeechSynthesizer()

    private var cues: [ObjectIdentifier: String] = [:]
    var highlight: ((String?) -> Void)?

    func speak(_ lines: [(id: String, text: String)]) {
        stop()
        speaker.delegate = self
        for line in lines {
            let utterance = AVSpeechUtterance(string: line.text)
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
        if engine.isRunning { engine.stop() }
        if hasTap {
            engine.inputNode.removeTap(onBus: 0)
            hasTap = false
        }
        recognition?.cancel()
        recognition = nil
        speaker.stopSpeaking(at: .immediate)
    }

    func listen(update: @escaping (String?, Bool, String?) -> Void) async {
        let current = session
        let permission = await withCheckedContinuation { continuation in
            SFSpeechRecognizer.requestAuthorization { continuation.resume(returning: $0) }
        }
        guard current == session else { return }
        guard permission == .authorized, await AVCaptureDevice.requestAccess(for: .audio) else {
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
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            update(nil, true, "No microphone available.")
            return
        }
        input.installTap(onBus: 0, bufferSize: 1024, format: format) { buffer, _ in
            request.append(buffer)
        }
        hasTap = true
        do { try engine.start() } catch {
            update(nil, true, error.localizedDescription)
            return
        }
        recognition = recognizer.recognitionTask(with: request) { result, error in
            Task { @MainActor in
                guard current == self.session else { return }
                update(result?.bestTranscription.formattedString, result?.isFinal == true || error != nil,
                       error?.localizedDescription)
            }
        }
        try? await Task.sleep(for: .seconds(15))
        if current == session { update(nil, true, nil) }
    }
}
