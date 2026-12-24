// Plays a voice when the user presses play beside it in Settings.
//
// The helper makes the sound (helper/src/settings/voiceSample.ts). It is kept until Mitra quits, so
// hearing the same voice again is instant and costs nothing.

import MitraCore
import Foundation
import Observation

@MainActor @Observable
final class VoicePreview {
  /// The voice whose sound is on its way, or playing.
  private(set) var loading: String?
  private(set) var playing: String?
  /// What went wrong with the last one, in a sentence.
  private(set) var problem: (voiceId: String, message: String)?

  @ObservationIgnored var send: (AppMessage) -> Bool = { _ in false }
  /// Made at the first press, so opening Settings doesn't wake the speaker.
  @ObservationIgnored private lazy var player = makePlayer()
  @ObservationIgnored private var sounds: [String: Data] = [:]
  /// The sample being made: its message id and what has arrived.
  @ObservationIgnored private var current: (id: String, voiceId: String, sound: Data)?

  /// Play this voice, or stop it if it is the one playing.
  func toggle(_ voiceId: String) {
    let wasOn = loading == voiceId || playing == voiceId
    stop()
    guard !wasOn else { return }
    problem = nil
    if let sound = sounds[voiceId] {
      playing = voiceId
      player.play(line: 0, pcm: sound)
      player.endLine(0)
      return
    }
    let id = UUID().uuidString
    current = (id, voiceId, Data())
    loading = voiceId
    guard send(.voiceTry(id: id, voiceId: voiceId)) else {
      fail(voiceId, "Mitra's helper isn't running. Try again in a moment.")
      return
    }
    Task {
      try? await Task.sleep(for: .seconds(15))
      if current?.id == id, loading == voiceId { fail(voiceId, "No sound came. Try again.") }
    }
  }

  /// Also when the window closes, or when the user starts to talk.
  func stop() {
    guard loading != nil || playing != nil else { return }
    current = nil
    loading = nil
    playing = nil
    player.stop()
  }

  func received(id: String, pcm: Data) {
    guard current?.id == id else { return }
    current?.sound.append(pcm)
    player.play(line: 0, pcm: pcm)
  }

  func ended(id: String, message: String?) {
    guard let done = current, done.id == id else { return }
    if let message { return fail(done.voiceId, message) }
    guard !done.sound.isEmpty else { return fail(done.voiceId, "No sound came. Try again.") }
    sounds[done.voiceId] = done.sound
    player.endLine(0)
  }

  private func fail(_ voiceId: String, _ message: String) {
    stop()
    problem = (voiceId, message)
  }

  private func makePlayer() -> VoicePlayer {
    let player = VoicePlayer()
    player.onStarted = { [weak self] in
      guard let self, let voiceId = self.loading else { return }
      self.loading = nil
      self.playing = voiceId
    }
    player.onLinePlayed = { [weak self] _ in self?.stop() }
    player.onFailed = { [weak self] message in
      guard let self, let voiceId = self.playing ?? self.loading else { return }
      self.fail(voiceId, message)
    }
    return player
  }

  /// Only for the snapshot pictures.
  func showForSnapshot(playing: String?) { self.playing = playing }
}
