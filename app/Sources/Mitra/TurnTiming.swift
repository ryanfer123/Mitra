import Foundation

/// Monotonic timings only. No prompt, audio, image, location, or device identifier.
@MainActor final class TurnTiming {
  private let writer = DispatchQueue(label: "app.mitra.timing")
  private var start: ContinuousClock.Instant?
  private var seen = Set<String>()
  private var mode = ""
  private(set) var serial = 0

  func begin(voice: Bool) { begin(mode: voice ? "voice" : "typed") }

  func beginHosted() { begin(mode: "hosted") }

  private func begin(mode: String) {
    serial += 1
    start = .now
    seen.removeAll()
    self.mode = mode
    mark("request")
  }

  func cancel() { start = nil }

  func mark(_ event: String) {
    guard let start, seen.insert(event).inserted else { return }
    record("\(serial) \(mode) \(event)", since: start)
  }

  func launcherReady(since launch: ContinuousClock.Instant) {
    record("0 startup launcher_ready", since: launch)
  }

  func screenLookup(found: Bool, since launch: ContinuousClock.Instant) {
    record(found ? "0 screen matched" : "0 screen no_match", since: launch)
  }

  func accountsReady(since start: ContinuousClock.Instant) {
    record("0 startup accounts_ready", since: start)
  }

  func helperReady(since launch: ContinuousClock.Instant) {
    record("0 startup helper_ready", since: launch)
  }

  func cowork(_ step: Int, action: String, since start: ContinuousClock.Instant) {
    record("\(step) cowork \(action)", since: start)
  }

  private func record(_ label: String, since start: ContinuousClock.Instant) {
    let elapsed = start.duration(to: .now).components
    let ms = elapsed.seconds * 1000 + elapsed.attoseconds / 1_000_000_000_000_000
    let line = Data("\(label) \(ms) ms\n".utf8)
    writer.async {
      let folder = URL.libraryDirectory.appending(path: "Logs/Mitra")
      try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      let file = folder.appending(path: "timing.log")
      guard let out = try? FileHandle(forWritingTo: file) else {
        try? line.write(to: file, options: .withoutOverwriting)
        return
      }
      defer { try? out.close() }
      guard let n = try? out.seekToEnd() else { return }
      if n > 256_000 { try? out.truncate(atOffset: 0); try? out.seek(toOffset: 0) }
      try? out.write(contentsOf: line)
    }
  }
}
