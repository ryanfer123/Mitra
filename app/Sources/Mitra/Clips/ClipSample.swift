// Makes a real clip from a saved reply, without a microphone, a model or a key. The GitHub build runs it on
// a Mac to prove the whole way works: hidden page, coded pictures, voice, mp4. Nothing here runs in normal use.
//
//   MITRA_CLIP=out MITRA_PANEL=../panel/dist MITRA_REPLIES=../protocol/replies/rocket.txt swift run Mitra
//
// The first reply becomes a whole clip. The others only get their little picture, to keep the build short.
// The voice is macOS's own `say`, standing in for Sarvam. Several replies can be given with ":" between.

import AVFoundation
import AppKit
import MitraCore

@MainActor
enum ClipSample {
  static func run(to folder: URL) async -> Bool {
    let env = ProcessInfo.processInfo.environment
    let page = URL(filePath: env["MITRA_PANEL"] ?? "../panel/dist").appending(path: "clip.html").absoluteURL
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    var good = true
    for (index, path) in (env["MITRA_REPLIES"] ?? "").split(separator: ":").enumerated() {
      let reply = URL(filePath: String(path))
      let name = reply.deletingPathExtension().lastPathComponent
      do {
        try await make(name, from: String(contentsOf: reply, encoding: .utf8), dark: index % 2 == 0, whole: index < (Int(env["MITRA_WHOLE"] ?? "") ?? 1), page: page, into: folder)
      } catch {
        print("CLIP-FAILED \(name): \(error)")
        good = false
      }
    }
    return good
  }

  private static func make(_ name: String, from text: String, dark: Bool, whole: Bool, page: URL, into folder: URL) async throws {
    let (take, voice) = try parse(text, id: name, dark: dark)
    let store = TakeStore(folder: folder.appending(path: "takes"))
    let library = ClipLibrary(store: store, studio: ClipStudio(page: page), made: folder.appending(path: "made"))
    library.keep(take, voice: voice)
    let item = library.items[name]!
    try await wait("a thumbnail", 60) { item.thumbnail != nil }
    Snapshots.write(try Data(contentsOf: store.thumbnail(of: name)), "clip-\(name)-thumb.jpg", in: folder)
    guard whole else { return }

    let clock = ContinuousClock()
    let began = clock.now
    library.prepare(item)
    var told = -1
    try await wait("the clip", 150) {
      let tenth = Int((item.progress ?? 0) * 10)
      if tenth != told {
        told = tenth
        print("CLIP \(name): \(tenth * 10)% after \(String(format: "%.0f", began.duration(to: clock.now) / .seconds(1))) s")
      }
      return item.file != nil || item.failed
    }
    guard let file = item.file else { throw ClipFile.Failed() }
    let took = began.duration(to: clock.now) / .seconds(1)

    // Read the file back as any player would.
    let asset = AVURLAsset(url: file)
    let seconds = try await asset.load(.duration).seconds
    let pictures = try await asset.loadTracks(withMediaType: .video)
    let sounds = try await asset.loadTracks(withMediaType: .audio)
    let size = try await pictures.first?.load(.naturalSize) ?? .zero
    let rate = try await pictures.first?.load(.nominalFrameRate) ?? 0
    let data = try Data(contentsOf: file)
    let sound = try VoiceFile.read(store.voice(of: name)).count
    print(
      "CLIP \(name): \"\(file.lastPathComponent)\" \(String(format: "%.1f", seconds)) s, \(Int(size.width))x\(Int(size.height)), "
        + "\(rate) fps, \(data.count / 1000) KB, \(sounds.count) sound track, made in \(String(format: "%.1f", took)) s; "
        + "take \(folderSize(folder.appending(path: "takes/\(name)")) / 1000) KB, voice \(sound) samples")
    guard sounds.count == 1, pictures.count == 1, size.width == 1080, abs(seconds - item.seconds) < 0.2 else { throw ClipFile.Failed() }
    Snapshots.write(data, "clip-\(name).mp4", in: folder)
    if let tiff = item.poster?.tiffRepresentation, let bitmap = NSBitmapImageRep(data: tiff),
      let jpeg = bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.9])
    {
      Snapshots.write(jpeg, "clip-\(name)-poster.jpg", in: folder)
    }
  }

  /// Sentences and drawing statements, as in panel/dev/replies.ts.
  private static func parse(_ text: String, id: String, dark: Bool) throws -> (Take, Data) {
    var recorder = TakeRecorder()
    var line = -1
    var last = ""
    let isDrawing = /^\$?\w+\s*=\s*[A-Z]\w*\(.*/
    for row in text.split(separator: "\n").map({ $0.trimmingCharacters(in: .whitespaces) }) where !row.isEmpty && !row.hasPrefix("@") {
      if row.wholeMatch(of: isDrawing) != nil {
        recorder.hear(.turnDrawing(turnId: id, line: max(0, line), code: row))
        continue
      }
      line += 1
      last = row
      recorder.hear(.turnSpeech(turnId: id, line: line, pcm: try say(last)))
      recorder.hear(.turnSpeechEnd(turnId: id, line: line, text: last))
      recorder.lineStarted(line)
    }
    guard let (take, voice) = recorder.finish(dark: dark) else { throw ClipFile.Failed() }
    return (take, voice)
  }

  private static func say(_ words: String) throws -> Data {
    let file = FileManager.default.temporaryDirectory.appending(path: "say-\(UUID().uuidString).wav")
    defer { try? FileManager.default.removeItem(at: file) }
    let say = Process()
    say.executableURL = URL(filePath: "/usr/bin/say")
    say.arguments = ["-o", file.path(percentEncoded: false), "--data-format=LEI16@24000", words]
    try say.run()
    say.waitUntilExit()
    return try VoiceFile.read(file).withUnsafeBytes { Data($0) }
  }

  private static func wait(_ what: String, _ seconds: Int, for isTrue: () -> Bool) async throws {
    for _ in 0..<(seconds * 10) {
      if isTrue() { return }
      try await Task.sleep(for: .milliseconds(100))
    }
    print("CLIP waited too long for \(what)")
    throw ClipFile.Failed()
  }

  private static func folderSize(_ folder: URL) -> Int {
    let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []
    return files.reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
  }
}
