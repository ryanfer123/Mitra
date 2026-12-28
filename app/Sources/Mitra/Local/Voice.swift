import AVFoundation
import MitraCore

/// Read-aloud for native cards. The streaming assistant uses the helper's
/// Sarvam voice. No speech is synthesized when the account is unavailable.
@MainActor final class Voice {
    weak var settings:SettingsStore?
    var highlight: ((String?) -> Void)?
    var failed: ((String) -> Void)?
    private var task: Task<Void,Never>?
    private var player: AVAudioPlayer?

    func speak(_ lines: [(id: String, text: String)], language: String? = nil) {
        stop()
        guard let settings, settings.hasSarvam else { failed?(SarvamClient.connect); return }
        let speaker = settings.voiceId == "narration" ? "ishita" : settings.voiceId
        task = Task { [weak self] in
            do {
                for line in lines where !line.text.isEmpty {
                    self?.highlight?(line.id)
                    var remaining = line.text[...]
                    while !remaining.isEmpty {
                        try Task.checkCancellation()
                        let part = String(remaining.prefix(450))
                        remaining = remaining.dropFirst(part.count)
                        let request = try SarvamService.speech(part,speaker:speaker,language:language)
                        let data = try await SarvamClient.send(request,using:settings)
                        struct Recording:Decodable { let audios:[Data] }
                        let audio = try JSONDecoder().decode(Recording.self,from:data)
                        guard !audio.audios.isEmpty else { throw SarvamClient.Failure.response }
                        for bytes in audio.audios {
                            try Task.checkCancellation()
                            let player = try AVAudioPlayer(data:bytes)
                            self?.player = player
                            guard player.play() else { throw SarvamClient.Failure.response }
                            while player.isPlaying { try await Task.sleep(for:.milliseconds(40)) }
                        }
                    }
                }
                if !Task.isCancelled { self?.stop() }
            } catch {
                guard !Task.isCancelled else { return }
                self?.stop()
                self?.failed?(SarvamClient.message(error))
            }
        }
    }

    func stop() {
        task?.cancel()
        task = nil
        player?.stop()
        player = nil
        highlight?(nil)
    }
}
