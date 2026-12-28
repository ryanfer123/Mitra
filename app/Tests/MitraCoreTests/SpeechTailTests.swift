import Testing
import MitraCore

@Test func speechTailOnlyShortensAfterRecentContinuousQuiet() {
  let start = ContinuousClock.now
  var tail = SpeechTail()
  #expect(tail.delay(hasTranscript: true, at: start) == .milliseconds(120))
  for offset in [0, 60, 120, 180] {
    tail.observe(level: 0.001, at: start + .milliseconds(offset))
  }
  #expect(tail.delay(hasTranscript: false, at: start + .milliseconds(190)) == .milliseconds(120))
  #expect(tail.delay(hasTranscript: true, at: start + .milliseconds(190)) == .milliseconds(35))
  #expect(tail.delay(hasTranscript: true, at: start + .milliseconds(300)) == .milliseconds(120))
  tail.observe(level: 0, at: start + .milliseconds(320))
  #expect(tail.delay(hasTranscript: true, at: start + .milliseconds(321)) == .milliseconds(120))
  for offset in [380, 440, 500] {
    tail.observe(level: 0.002, at: start + .milliseconds(offset))
  }
  tail.observe(level: 0.04, at: start + .milliseconds(510))
  #expect(tail.delay(hasTranscript: true, at: start + .milliseconds(520)) == .milliseconds(120))
}
