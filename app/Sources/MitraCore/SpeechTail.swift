/// Keep the last syllable when the user releases the shortcut while speaking.
/// A recent, continuous stretch of quiet audio lets us flush recognition sooner.
public struct SpeechTail: Sendable {
  private var quietSince: ContinuousClock.Instant?
  private var last: ContinuousClock.Instant?

  public init() {}

  public mutating func observe(level: Float, at now: ContinuousClock.Instant = .now) {
    if let last, now - last > .milliseconds(80) { quietSince = nil }
    last = now
    if level < 0.03 { quietSince = quietSince ?? now }
    else { quietSince = nil }
  }

  public func delay(hasTranscript: Bool, at now: ContinuousClock.Instant = .now) -> Duration {
    guard hasTranscript, let last, let quietSince, now - last <= .milliseconds(80),
          last - quietSince >= .milliseconds(180) else { return .milliseconds(120) }
    return .milliseconds(35)
  }
}
