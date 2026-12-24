// Writes the clip's mp4: the pictures from ClipStudio, already coded as H.264, and Mitra's voice as AAC.
// H.264 with AAC is what X, WhatsApp, LinkedIn and every phone can play.
//
//   picture 0, 1, 2 …  ─┐
//                       ├──▶ AVAssetWriter ──▶ Rocket engine.mp4
//   voice, 1 s a piece ─┘    both a little at a time, because the file keeps them side by side

import AVFoundation
import MitraCore

/// Mitra's voice of one answer as a small sound file.
enum VoiceFile {
  static let rate = 24_000.0

  /// 16-bit samples in, an AAC file out: about 6 KB a second instead of 48.
  static func write(_ pcm: Data, to url: URL) throws {
    let settings: [String: Any] = [
      AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: rate, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 48_000,
    ]
    let file = try AVAudioFile(forWriting: url, settings: settings, commonFormat: .pcmFormatInt16, interleaved: true)
    let count = pcm.count / 2
    guard count > 0, let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(count)),
      let samples = buffer.int16ChannelData?[0]
    else { throw CocoaError(.fileWriteUnknown) }
    buffer.frameLength = AVAudioFrameCount(count)
    _ = pcm.withUnsafeBytes { memcpy(samples, $0.baseAddress!, count * 2) }
    try file.write(from: buffer)
    file.close()
  }

  static func read(_ url: URL) throws -> [Int16] {
    let file = try AVAudioFile(forReading: url, commonFormat: .pcmFormatInt16, interleaved: true)
    guard file.length > 0, let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: AVAudioFrameCount(file.length))
    else { return [] }
    try file.read(into: buffer)
    guard let samples = buffer.int16ChannelData?[0] else { return [] }
    return Array(UnsafeBufferPointer(start: samples, count: Int(buffer.frameLength)))
  }

  /// The sound of the whole clip: silence, with each sentence where the plan says it goes.
  static func soundtrack(voice: [Int16], lines: [Take.Line], plan: ClipStudio.Plan) -> [Int16] {
    var track = [Int16](repeating: 0, count: Int((plan.seconds * rate).rounded()))
    let places = Dictionary(plan.voice.map { ($0.line, $0.at) }, uniquingKeysWith: { first, _ in first })
    var from = 0
    for line in lines {
      let length = Int((line.seconds * rate).rounded())
      defer { from += length }
      guard let at = places[line.line] else { continue }
      let to = Int((at * rate).rounded())
      let count = min(length, voice.count - from, track.count - to)
      if count > 0 { track.replaceSubrange(to..<(to + count), with: voice[from..<(from + count)]) }
    }
    return track
  }
}

@MainActor
final class ClipFile {
  struct Failed: Error {}

  private let writer: AVAssetWriter
  private let sound: AVAssetWriterInput
  private let track: [Int16]
  private let plan: ClipStudio.Plan
  private let soundFormat: CMFormatDescription
  /// Both are made when the first pictures come, because they say how the video is coded.
  private var pictures: AVAssetWriterInput?
  private var pictureFormat: CMFormatDescription?
  private var soundWritten = 0

  init(url: URL, plan: ClipStudio.Plan, track: [Int16]) throws {
    try? FileManager.default.removeItem(at: url)
    writer = try AVAssetWriter(outputURL: url, fileType: .mp4)
    writer.shouldOptimizeForNetworkUse = true  // the start of the file says what is in it, as sites want
    let title = AVMutableMetadataItem()
    title.identifier = .commonIdentifierTitle
    title.value = plan.title as NSString
    title.extendedLanguageTag = "und"
    writer.metadata = [title]
    self.plan = plan
    self.track = track
    guard let format = AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: VoiceFile.rate, channels: 1, interleaved: true)
    else { throw Failed() }
    soundFormat = format.formatDescription
    sound = AVAssetWriterInput(
      mediaType: .audio,
      outputSettings: [
        AVFormatIDKey: kAudioFormatMPEG4AAC, AVSampleRateKey: 48_000, AVNumberOfChannelsKey: 1, AVEncoderBitRateKey: 96_000,
      ])
    writer.add(sound)
  }

  func add(_ batch: ClipStudio.Batch) async throws {
    if pictures == nil {
      guard let config = batch.config else {
        // The coder has not handed anything over yet.
        if batch.pieces.isEmpty { return }
        throw Failed()
      }
      try begin(config)
    }
    guard let pictures, let pictureFormat else { throw Failed() }
    for piece in batch.pieces {
      let at = Double(piece.frame) / Double(plan.fps)
      try await writeSound(until: at + 1)
      try await ready(pictures)
      let sample = try picture(piece, format: pictureFormat)
      guard pictures.append(sample) else { throw writer.error ?? Failed() }
    }
  }

  func finish() async throws {
    guard let pictures else { throw Failed() }
    pictures.markAsFinished()
    try await writeSound(until: plan.seconds)
    sound.markAsFinished()
    await withCheckedContinuation { done in writer.finishWriting { done.resume() } }
    guard writer.status == .completed else { throw writer.error ?? Failed() }
  }

  func cancel() {
    if writer.status == .writing { writer.cancelWriting() }
  }

  // ---- pieces ----

  private func begin(_ config: Data) throws {
    var format: CMFormatDescription?
    let atoms = [kCMFormatDescriptionExtension_SampleDescriptionExtensionAtoms: ["avcC": config]] as CFDictionary
    CMVideoFormatDescriptionCreate(
      allocator: nil, codecType: kCMVideoCodecType_H264, width: Int32(plan.size), height: Int32(plan.size), extensions: atoms,
      formatDescriptionOut: &format)
    guard let format else { throw Failed() }
    // No settings: the pictures are coded already and go in as they are.
    let input = AVAssetWriterInput(mediaType: .video, outputSettings: nil, sourceFormatHint: format)
    guard writer.canAdd(input) else { throw Failed() }
    writer.add(input)
    guard writer.startWriting() else { throw writer.error ?? Failed() }
    writer.startSession(atSourceTime: .zero)
    pictures = input
    pictureFormat = format
  }

  /// The file takes a little of each at a time. Wait until it wants more of this one.
  private func ready(_ input: AVAssetWriterInput) async throws {
    var waits = 0
    while !input.isReadyForMoreMediaData {
      waits += 1
      guard writer.status == .writing, waits < 5000 else { throw writer.error ?? Failed() }  // about 20 s
      try await Task.sleep(for: .milliseconds(4))
    }
  }

  private func writeSound(until seconds: Double) async throws {
    let end = min(track.count, Int(seconds * VoiceFile.rate))
    let most = Int(VoiceFile.rate / 2)
    while soundWritten < end {
      let count = min(most, end - soundWritten)
      try await ready(sound)
      let bytes = track[soundWritten..<(soundWritten + count)].withUnsafeBytes { Data($0) }
      var sample: CMSampleBuffer?
      CMAudioSampleBufferCreateReadyWithPacketDescriptions(
        allocator: nil, dataBuffer: try block(bytes), formatDescription: soundFormat, sampleCount: count,
        presentationTimeStamp: CMTime(value: CMTimeValue(soundWritten), timescale: CMTimeScale(VoiceFile.rate)),
        packetDescriptions: nil, sampleBufferOut: &sample)
      guard let sample, sound.append(sample) else { throw writer.error ?? Failed() }
      soundWritten += count
    }
  }

  private func picture(_ piece: ClipStudio.Batch.Piece, format: CMFormatDescription) throws -> CMSampleBuffer {
    let scale = CMTimeScale(plan.fps)
    var timing = CMSampleTimingInfo(
      duration: CMTime(value: 1, timescale: scale), presentationTimeStamp: CMTime(value: CMTimeValue(piece.frame), timescale: scale),
      decodeTimeStamp: .invalid)
    var size = piece.data.count
    var sample: CMSampleBuffer?
    CMSampleBufferCreateReady(
      allocator: nil, dataBuffer: try block(piece.data), formatDescription: format, sampleCount: 1, sampleTimingEntryCount: 1,
      sampleTimingArray: &timing, sampleSizeEntryCount: 1, sampleSizeArray: &size, sampleBufferOut: &sample)
    guard let sample else { throw Failed() }
    if !piece.key, let notes = CMSampleBufferGetSampleAttachmentsArray(sample, createIfNecessary: true), CFArrayGetCount(notes) > 0 {
      // This picture needs the ones before it, so a player can't jump straight to it.
      let note = unsafeBitCast(CFArrayGetValueAtIndex(notes, 0), to: CFMutableDictionary.self)
      CFDictionarySetValue(
        note, Unmanaged.passUnretained(kCMSampleAttachmentKey_NotSync).toOpaque(), Unmanaged.passUnretained(kCFBooleanTrue).toOpaque())
    }
    return sample
  }

  /// Core Media wants bytes in a block of its own.
  private func block(_ bytes: Data) throws -> CMBlockBuffer {
    var made: CMBlockBuffer?
    CMBlockBufferCreateWithMemoryBlock(
      allocator: nil, memoryBlock: nil, blockLength: bytes.count, blockAllocator: nil, customBlockSource: nil, offsetToData: 0,
      dataLength: bytes.count, flags: kCMBlockBufferAssureMemoryNowFlag, blockBufferOut: &made)
    guard let made else { throw Failed() }
    let status = bytes.withUnsafeBytes {
      CMBlockBufferReplaceDataBytes(with: $0.baseAddress!, blockBuffer: made, offsetIntoDestination: 0, dataLength: bytes.count)
    }
    guard status == noErr else { throw Failed() }
    return made
  }
}
