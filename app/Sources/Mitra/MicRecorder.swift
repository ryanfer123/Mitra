// Records the microphone while the keys are held, as 16 kHz, 16-bit, mono sound for Sarvam.
//
//   microphone ─▶ tap (audio thread) ─▶ SoundBox ─▶ onAudio (main thread), 100 ms at a time
//
// The audio thread must never wait for the main thread, so they meet in SoundBox, a small locked
// box. A new engine is made for every recording, so it always uses the current microphone.

import AVFoundation
import MitraCore

@MainActor
final class MicRecorder {
  nonisolated static let pieceBytes = 3_200  // 100 ms: 16,000 samples a second, 2 bytes each
  static let deniedMessage = "Allow the microphone for Mitra in System Settings."

  var onAudio: (Data) -> Void = { _ in }
  var onLevel: (Float) -> Void = { _ in }
  var onFailed: (String) -> Void = { _ in }

  private var engine: AVAudioEngine?
  private var box = SoundBox()
  private var deviceWatcher: (any NSObjectProtocol)?
  /// Goes up each time an engine starts, so news about an older one is ignored.
  private var generation = 0

  /// Ask on the first real voice action. A permission dialog can outlast the
  /// shortcut, so never start recording automatically after the user responds.
  func requestIfNeeded(_ done: @escaping (Bool) -> Void) -> Bool {
    guard AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined else { return false }
    Task { done(await AVCaptureDevice.requestAccess(for: .audio)) }
    return true
  }

  // If the user has already paused, the tap has delivered the tail.
  // Preserve the full grace period when speech runs up to key release.
  private var quietSince: ContinuousClock.Instant?
  var releaseDelay: Duration {
    guard let quietSince, quietSince.duration(to: .now) >= .milliseconds(150) else { return .milliseconds(120) }
    return .milliseconds(35)
  }

  func start() {
    quietSince = nil
    stop()
    guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
      onFailed(Self.deniedMessage)
      return
    }
    box = SoundBox()
    startEngine()
  }

  /// Stop, then hand over the last bit of sound. Returns nothing if it wasn't recording.
  func finish() -> [Data] {
    guard engine != nil else { return [] }
    stopEngine()
    return box.take(everything: true)
  }

  func stop() {
    stopEngine()
    _ = box.take(everything: true)
    onLevel(0)
  }

  private func startEngine() {
    let engine = AVAudioEngine()
    let input = engine.inputNode
    let format = input.outputFormat(forBus: 0)
    // With no microphone at all, macOS reports a format of 0 Hz, and installing a tap would crash.
    guard format.sampleRate > 0, format.channelCount > 0, let converter = SoundConverter(from: format) else {
      onFailed("No microphone found.")
      return
    }
    let box = self.box
    input.installTap(
      onBus: 0, bufferSize: 1_024, format: format,
      block: Self.tap(converter, into: box) { [weak self] in self?.deliver(from: box) })
    do {
      engine.prepare()
      try engine.start()
    } catch {
      input.removeTap(onBus: 0)
      onFailed("The microphone couldn't start. Try again.")
      return
    }
    self.engine = engine
    generation += 1
    // Plugging in headphones mid-sentence stops the engine. Carry on with the new microphone.
    // Replacing the engine while it is still sending this news can freeze the app, so the handler
    // only leaves a note for the main thread and returns.
    deviceWatcher = NotificationCenter.default.addObserver(
      forName: .AVAudioEngineConfigurationChange, object: engine, queue: nil
    ) { [weak self, generation] _ in
      DispatchQueue.main.async { self?.deviceChanged(generation: generation) }
    }
  }

  private func deviceChanged(generation: Int) {
    guard engine != nil, generation == self.generation else { return }
    stopEngine()
    startEngine()
  }

  private func stopEngine() {
    if let deviceWatcher { NotificationCenter.default.removeObserver(deviceWatcher) }
    deviceWatcher = nil
    engine?.inputNode.removeTap(onBus: 0)
    engine?.stop()
    engine = nil
  }

  private func deliver(from source: SoundBox) {
    guard engine != nil, source === box else { return }
    for piece in box.take(everything: false) { onAudio(piece) }
    let level = box.level
    if level > 0.045 { quietSince = nil }
    else if quietSince == nil { quietSince = .now }
    onLevel(level)
  }

  /// Built outside the main actor on purpose: macOS calls this from its audio thread, and Swift
  /// would stop the app if a main-thread-only block ran there.
  private nonisolated static func tap(
    _ converter: SoundConverter, into box: SoundBox, wake: @escaping @MainActor @Sendable () -> Void
  ) -> AVAudioNodeTapBlock {
    { buffer, _ in
      box.add(converter.convert(buffer))
      DispatchQueue.main.async { wake() }
    }
  }
}

/// Where the audio thread leaves sound and the main thread picks it up.
private final class SoundBox: @unchecked Sendable {
  private let lock = NSLock()
  private var sound = Data()
  private var loudness: Float = 0

  /// How loud the latest sound was, from 0 to 1.
  var level: Float { lock.withLock { loudness } }

  func add(_ data: Data) {
    let newLevel = Self.loudness(of: data)
    lock.withLock {
      sound.append(data)
      loudness = newLevel
    }
  }

  /// Whole pieces only, unless `everything` is true.
  func take(everything: Bool) -> [Data] {
    lock.withLock {
      var pieces: [Data] = []
      while sound.count >= MicRecorder.pieceBytes || (everything && !sound.isEmpty) {
        pieces.append(Data(sound.prefix(MicRecorder.pieceBytes)))
        sound = Data(sound.dropFirst(MicRecorder.pieceBytes))
      }
      return pieces
    }
  }

  private static func loudness(of data: Data) -> Float {
    data.withUnsafeBytes { raw in
      let samples = raw.bindMemory(to: Int16.self)
      guard !samples.isEmpty else { return 0 }
      let sum = samples.reduce(Float(0)) { $0 + pow(Float($1) / 32_768, 2) }
      // Ordinary speech averages around 0.05 to 0.15, so stretch that to fill 0 to 1.
      return min(1, (sum / Float(samples.count)).squareRoot() * 7)
    }
  }
}

/// Changes the microphone's own format (often 48 kHz) to 16 kHz, 16-bit, mono. Only the audio
/// thread uses it, one buffer at a time.
///
///   1. Mix every channel into one. Audio interfaces can have many, and the voice may be on any.
///   2. Let Apple's converter change the number of samples a second.
private final class SoundConverter: @unchecked Sendable {
  private let converter: AVAudioConverter
  private let mono: AVAudioFormat
  private let output: AVAudioFormat

  init?(from input: AVAudioFormat) {
    guard let mono = AVAudioFormat(standardFormatWithSampleRate: input.sampleRate, channels: 1),
      let output = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1, interleaved: true),
      let converter = AVAudioConverter(from: mono, to: output)
    else { return nil }
    self.mono = mono
    self.output = output
    self.converter = converter
  }

  func convert(_ buffer: AVAudioPCMBuffer) -> Data {
    let ratio = output.sampleRate / buffer.format.sampleRate
    let room = AVAudioFrameCount(Double(buffer.frameLength) * ratio) + 64
    guard let mixed = mix(buffer), let result = AVAudioPCMBuffer(pcmFormat: output, frameCapacity: room)
    else { return Data() }
    // The converter asks for input until we say there is no more for now.
    nonisolated(unsafe) var waiting: AVAudioPCMBuffer? = mixed
    converter.convert(to: result, error: nil) { _, status in
      defer { waiting = nil }
      status.pointee = waiting == nil ? .noDataNow : .haveData
      return waiting
    }
    guard let samples = result.int16ChannelData, result.frameLength > 0 else { return Data() }
    return Data(bytes: samples[0], count: Int(result.frameLength) * 2)
  }

  /// The average of all channels.
  private func mix(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
    guard let input = buffer.floatChannelData,
      let mixed = AVAudioPCMBuffer(pcmFormat: mono, frameCapacity: max(buffer.frameLength, 1)),
      let output = mixed.floatChannelData?[0]
    else { return nil }
    mixed.frameLength = buffer.frameLength
    let channels = Int(buffer.format.channelCount)
    for i in 0..<Int(buffer.frameLength) {
      var sum: Float = 0
      for channel in 0..<channels { sum += input[channel][i * buffer.stride] }
      output[i] = sum / Float(channels)
    }
    return mixed
  }
}
