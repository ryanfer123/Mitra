// Plays the agent's voice as it arrives, and reports which lines were really heard.
//
// Sound comes in small pieces, sometimes slower than it plays. So it waits until a little is
// saved up before starting, which avoids a stutter on the first word.
//
// Every piece stays in `unheard` until it has really been heard. If the speaker changes halfway
// (headphones unplugged, say), macOS throws away what was queued, and we queue `unheard` again.

import AVFoundation

@MainActor
final class VoicePlayer {
  var onBufferPlayed: () -> Void = {}
  var onStarted: () -> Void = {}
  /// A line's first sound is playing. `seconds` is about how long the line lasts.
  var onLineStarted: (_ line: Int, _ seconds: Double) -> Void = { _, _ in }
  var onLinePlayed: (Int) -> Void = { _ in }
  /// Nothing is left to play right now. More may still arrive.
  var onFinished: () -> Void = {}
  /// The speaker doesn't work. The text is ready to show.
  var onFailed: (String) -> Void = { _ in }

  private let sampleRate:Double
  private static let headStart = 0.15  // seconds saved up before playing

  private let engine = AVAudioEngine()
  private let node = AVAudioPlayerNode()
  private let format:AVAudioFormat

  /// Pieces not heard yet, in order, and the lines whose last piece has arrived.
  private var unheard: [(line: Int, buffer: AVAudioPCMBuffer)] = []
  private var complete: Set<Int> = []
  private var savedSeconds = 0.0
  private var playing = false
  /// The newest line we reported as started, so each line is reported only once.
  private var startedLine: Int?
  /// Goes up on every stop, so reports about sound we threw away are ignored.
  private var generation = 0

  init(sampleRate: Double = 24_000) {
    self.sampleRate = sampleRate
    format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
    engine.attach(node)
    engine.connect(node, to: engine.mainMixerNode, format: format)
    // Changing the speaker or headphones stops the engine. Carry on with the new one.
    NotificationCenter.default.addObserver(
      forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
    ) { [weak self] _ in
      DispatchQueue.main.async { self?.outputChanged() }
    }
  }

  func play(line: Int, pcm: Data) {
    // Give the first 20 ms a separate playback callback for the latency
    // measurement. Queue both pieces before starting, keeping the same buffer.
    if line == 0 && startedLine == nil && unheard.isEmpty && pcm.count > 960 {
      enqueue(line, Data(pcm.prefix(960)))
      enqueue(line, Data(pcm.dropFirst(960)))
    } else { enqueue(line, pcm) }
    if savedSeconds >= Self.headStart { begin() }
  }

  private func enqueue(_ line: Int, _ pcm: Data) {
    guard let buffer = makeBuffer(pcm) else { return }
    unheard.append((line, buffer))
    savedSeconds += Double(buffer.frameLength) / sampleRate
    schedule(buffer)
  }

  /// The last piece of this line has arrived.
  func endLine(_ line: Int) {
    complete.insert(line)
    if unheard.contains(where: { $0.line == line }) { begin() } else { onLinePlayed(line) }
  }

  func stop() {
    generation += 1
    unheard = []
    complete = []
    savedSeconds = 0
    playing = false
    startedLine = nil
    node.stop()
    engine.pause()
  }

  private func schedule(_ buffer: AVAudioPCMBuffer) {
    node.scheduleBuffer(
      buffer, completionCallbackType: .dataPlayedBack,
      completionHandler: Self.heard { [weak self, generation] in self?.pieceHeard(generation: generation) })
  }

  private func begin() {
    guard !playing, startEngine() else { return }
    playing = true
    node.play()
    onStarted()
    reportLine()
  }

  /// The first unheard piece is the one playing now. If it belongs to a new line, say so.
  private func reportLine() {
    guard let line = unheard.first?.line, line != startedLine else { return }
    startedLine = line
    let received = unheard.filter { $0.line == line }.reduce(0) { $0 + Double($1.buffer.frameLength) }
    let seconds = received / sampleRate
    // Until all of its sound has arrived we can only guess. Most lines take 4 seconds or more.
    onLineStarted(line, complete.contains(line) ? seconds : max(seconds, 4))
  }

  private func startEngine() -> Bool {
    do {
      if !engine.isRunning { try engine.start() }
      return true
    } catch {
      stop()
      onFailed("Your speaker couldn't start. Check your sound output.")
      return false
    }
  }

  /// Pieces are heard in the order they were queued, so this is always the first one.
  private func pieceHeard(generation: Int) {
    // If the engine has stopped, the piece was thrown away, not heard. outputChanged() replays it.
    guard generation == self.generation, engine.isRunning, !unheard.isEmpty else { return }
    onBufferPlayed()
    let line = unheard.removeFirst().line
    if complete.contains(line), !unheard.contains(where: { $0.line == line }) { onLinePlayed(line) }
    if unheard.isEmpty {
      playing = false
      savedSeconds = 0
      node.pause()
      engine.pause()  // a running engine keeps the Mac awake
      onFinished()
    } else {
      reportLine()
    }
  }

  private func outputChanged() {
    guard !unheard.isEmpty else { return }
    generation += 1
    node.stop()
    for piece in unheard { schedule(piece.buffer) }
    if playing, startEngine() { node.play() }
  }

  /// Built outside the main actor because macOS calls it from an audio thread.
  private nonisolated static func heard(
    _ report: @escaping @MainActor @Sendable () -> Void
  ) -> @Sendable (AVAudioPlayerNodeCompletionCallbackType) -> Void {
    { _ in DispatchQueue.main.async { report() } }
  }

  /// The helper sends 16-bit whole numbers. The player wants decimals from -1 to 1.
  private func makeBuffer(_ pcm: Data) -> AVAudioPCMBuffer? {
    let count = pcm.count / 2
    guard count > 0, let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(count)),
      let output = buffer.floatChannelData?[0]
    else { return nil }
    buffer.frameLength = AVAudioFrameCount(count)
    pcm.withUnsafeBytes { raw in
      for i in 0..<count {
        output[i] = Float(raw.loadUnaligned(fromByteOffset: i * 2, as: Int16.self)) / 32_768
      }
    }
    return buffer
  }
}
