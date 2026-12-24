import Foundation
import Testing

@testable import MitraCore

private let id = VideoID("abc_DEF-123")!

@Test func onlyElevenSafeCharactersAreAVideo() {
  for bad in ["", "short", "abc_DEF-1234", "abc\"DEF-123", "abc_DEF-12\n", "абв_DEF-123"] { #expect(VideoID(bad) == nil) }
  #expect(id.page.absoluteString == "https://www.youtube.com/watch?v=abc_DEF-123")
  #expect(throws: (any Error).self) { try JSONDecoder().decode([VideoID].self, from: Data(#"["<script>"]"#.utf8)) }
}

@Test func aCardIsAVideoOnlyWithAnExactYouTubeLink() throws {
  func video(_ link: String) throws -> VideoID? { VideoID(link: try #require(URL(string: link))) }
  #expect(try video("https://www.youtube.com/watch?v=abc_DEF-123") == id)
  #expect(try video("https://www.youtube.com/watch?t=5&v=abc_DEF-123") == id)
  #expect(try video("https://m.youtube.com/watch?v=abc_DEF-123") == id)
  for other in [
    "http://www.youtube.com/watch?v=abc_DEF-123", "https://www.youtube.com.example.com/watch?v=abc_DEF-123",
    "https://www.youtube.com/@someone", "https://www.youtube.com/watch?v=abc", "https://example.com/watch?v=abc_DEF-123",
  ] { #expect(try video(other) == nil) }
}

@Test func itPausesForMitraAndThenCarriesOn() {
  var rules = VideoRules()
  rules.mitra(isBusy: true)
  rules.opened()
  #expect(!rules.shouldPlay)  // Mitra is still speaking
  rules.mitra(isBusy: false)
  #expect(rules.shouldPlay)
  rules.playerChanged(isPlaying: true)
  rules.mitra(isBusy: true)  // the keys went down
  #expect(!rules.shouldPlay)
  rules.playerChanged(isPlaying: false)  // the player reports our own pause
  rules.mitra(isBusy: false)
  #expect(rules.shouldPlay)
}

@Test func aVideoHeldForMitraStillCountsAsPlaying() {
  var rules = VideoRules()
  rules.opened()
  rules.mitra(isBusy: true)
  #expect(!rules.shouldPlay)
  #expect(rules.isPlayingForUser)
  rules.asked(for: .pause)
  #expect(!rules.isPlayingForUser)
}

@Test func aVideoTheUserPausedStaysPaused() {
  var byHand = VideoRules()
  byHand.opened()
  byHand.playerChanged(isPlaying: false)
  byHand.mitra(isBusy: true)
  byHand.mitra(isBusy: false)
  #expect(!byHand.shouldPlay)

  var byVoice = VideoRules()
  byVoice.opened()
  byVoice.mitra(isBusy: true)
  byVoice.asked(for: .pause)
  byVoice.mitra(isBusy: false)
  #expect(!byVoice.shouldPlay)
  byVoice.asked(for: .resume)
  #expect(byVoice.shouldPlay)
}

@Test func videosThatMayOnlyPlayOnYouTubeAreToldApart() {
  for code in [101, 150, 153] { #expect(VideoProblem(code: code) == .onlyOnYouTube) }
  for code in [2, 5, 100, 999] { #expect(VideoProblem(code: code) == .cannotPlay) }
}

// ---- together with the turn ----

private func thinking() -> TurnMachine {
  var m = TurnMachine(makeId: { "t1" })
  _ = m.handle(.hotkey(.start))
  _ = m.handle(.hotkey(.commit))
  return m
}

@Test func aVideoStartsWhenTheAnswerHasBeenHeard() {
  var m = thinking()
  #expect(m.handle(.helper(.videoPlay(turnId: "t1", VideoID("zzzzzzzzzzz")!, title: "First"))).isEmpty)
  #expect(m.handle(.helper(.videoPlay(turnId: "t1", id, title: "Second"))).isEmpty)  // replaces the first
  _ = m.handle(.helper(.turnSpeech(turnId: "t1", line: 0, pcm: Data([1, 2]))))
  _ = m.handle(.playbackStarted)
  #expect(m.handle(.helper(.turnDone(turnId: "t1"))).isEmpty)
  #expect(m.handle(.playbackFinished) == [.playVideo(id, title: "Second")])
  #expect(m.handle(.playbackFinished).isEmpty)  // only once
}

@Test func anInterruptedAnswerPlaysNothing() {
  for interruption in [TurnEvent.escape, .hotkey(.start), .helper(.turnFailed(turnId: "t1", message: "x")), .helperStopped] {
    var m = thinking()
    _ = m.handle(.helper(.videoPlay(turnId: "t1", id, title: "")))
    var effects = m.handle(interruption)
    effects += m.handle(.helper(.turnDone(turnId: "t1")))
    effects += m.handle(.playbackFinished)
    #expect(!effects.contains(.playVideo(id, title: "")))
  }
}

@Test func oldTurnsCannotPlayAVideo() {
  var m = thinking()
  _ = m.handle(.helper(.videoPlay(turnId: "old", id, title: "")))
  #expect(m.handle(.helper(.turnDone(turnId: "t1"))).isEmpty)
}
