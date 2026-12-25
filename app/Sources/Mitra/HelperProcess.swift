// Starts the helper (a Node program inside the app) and carries messages to and from it.
//
//   AppController ── send(AppMessage) ──▶ helper's stdin
//   AppController ◀── onMessage ──────── helper's stdout, one JSON message per line
//   ~/Library/Logs/Mitra/helper.log ◀── helper's stderr (timings and error codes only)
//
// If the helper stops, it is started again after a second. Three stops within a minute means
// something is really broken, so it waits: it tries once more 30 seconds later, and again whenever
// the user presses the keys (wakeIfStopped).

import MitraCore
import Foundation

@MainActor
final class HelperProcess {
  /// The helper is running and can be sent messages. Called again after every restart.
  var onReady: (ContinuousClock.Instant) -> Void = { _ in }
  var onStarted: () -> Void = {}
  var onMessage: (HelperMessage) -> Void = { _ in }
  /// The helper stopped without being asked to. `givingUp` is true after too many stops.
  var onStopped: (_ givingUp: Bool) -> Void = { _ in }

  private var process: Process?
  var isRunning: Bool { process?.isRunning == true }
  private var input: FileHandle?
  private var stops: [Date] = []
  /// It stopped three times in a minute and is waiting to be tried again.
  private var resting = false
  private var shutting = false
  /// Counts starts. Anything still arriving from an older process has an older number.
  private var generation = 0
  private var idleStartup: Task<Void, Never>?
  private var retriedStartup = false
  private var retryOrigin: ContinuousClock.Instant?
  private let writeQueue = DispatchQueue(label: "app.mitra.helper-input", qos: .userInitiated)

  func start() {
    resting = false
    generation += 1
    let current = generation
    let launched = retryOrigin ?? ContinuousClock.now
    retryOrigin = nil
    // Distribution builds carry their own runtime. Only a local development
    // build has a MitraNodePath entry.
    let embedded = Bundle.main.bundleURL.appending(path: "Contents/Helpers/node")
    let node = FileManager.default.isExecutableFile(atPath: embedded.path)
      ? embedded.path : Bundle.main.object(forInfoDictionaryKey: "MitraNodePath") as? String
    guard let node,
      let script = Bundle.main.resourceURL?.appending(path: "helper/src/main.mjs")
    else {
      onStopped(true)
      return
    }
    let process = Process()
    process.executableURL = URL(filePath: node)
    process.arguments = [script.path]
    // A short list of our own, so the helper doesn't inherit unrelated settings or secrets.
    var environment = ["HOME": NSHomeDirectory(), "PATH": "/usr/bin:/bin"]
    environment["MITRA_ENV_FILE"] = SettingsStore.envFile
    environment["MITRA_NARRATION_MODEL"] = VoiceChoice.narrationModel
    process.environment = environment

    let stdin = Pipe()
    let stdout = Pipe()
    process.standardInput = stdin
    process.standardOutput = stdout
    process.standardError = Self.openLog()
    stdout.fileHandleForReading.readabilityHandler = Self.reader { [weak self] message in
      guard let self, self.generation == current else { return }
      if case .ready = message {
        self.idleStartup?.cancel()
        self.onReady(launched)
      }
      self.onMessage(message)
    }
    process.terminationHandler = Self.onMain { [weak self] in self?.stopped(generation: current) }

    do {
      try process.run()
      self.process = process
      input = stdin.fileHandleForWriting
      // One retry for an idle launch stalled in a file open on an external drive.
      // Once any request is queued the process owns it and must not be interrupted.
      if !retriedStartup {
        idleStartup = Task { [weak self, weak process] in
          try? await Task.sleep(for: .seconds(12))
          guard !Task.isCancelled, let self, !self.shutting, self.generation == current,
                let process, process.isRunning else { return }
          self.retriedStartup = true
          self.retryOrigin = launched
          self.input = nil
          process.terminate()
        }
      }
      onStarted()
    } catch {
      stopped(generation: current)
    }
  }

  /// The user pressed the keys, or 30 seconds passed: a helper that was resting gets another try.
  func wakeIfStopped() {
    guard resting, !shutting, process == nil else { return }
    start()
  }

  /// Returns false if the helper isn't running, so the message went nowhere.
  @discardableResult
  func send(_ message: AppMessage) -> Bool {
    guard let input else { return false }
    if case .configure = message {
      // The app resends its current settings whenever a process starts.
    } else {
      idleStartup?.cancel()
    }
    // Encoded and written on its own queue, in order. A turn's screenshots are several MB of base64,
    // and a busy helper can be slow to read, so neither may freeze the notch at the end of a question.
    writeQueue.async {
      guard var line = try? JSONEncoder().encode(message) else { return }
      line.append(UInt8(ascii: "\n"))
      try? input.write(contentsOf: line)
    }
    return true
  }

  /// Stop for good, when the app quits.
  func shutDown() {
    idleStartup?.cancel()
    shutting = true
    generation += 1
    process?.terminate()
  }

  private func stopped(generation: Int) {
    guard generation == self.generation else { return }
    idleStartup?.cancel()
    input = nil
    process = nil
    if retryOrigin != nil && !shutting {
      start()
      return
    }
    let now = Date()
    stops = stops.filter { now.timeIntervalSince($0) < 60 } + [now]
    let givingUp = stops.count >= 3
    onStopped(givingUp)
    if givingUp {
      resting = true
      stops = []
      DispatchQueue.main.asyncAfter(deadline: .now() + 30) { [weak self] in self?.wakeIfStopped() }
      return
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
      guard let self, generation == self.generation else { return }
      self.start()
    }
  }

  /// Wraps work so that it always runs on the main thread, in the order it was asked for.
  private nonisolated static func onMain(_ work: @escaping @MainActor () -> Void) -> @Sendable (Process) -> Void {
    { _ in DispatchQueue.main.async { work() } }
  }

  /// Turns the helper's raw output into messages and delivers them on the main thread, in order.
  private nonisolated static func reader(
    _ deliver: @escaping @MainActor (HelperMessage) -> Void
  ) -> @Sendable (FileHandle) -> Void {
    let lines = LineBox()
    return { handle in
      let data = handle.availableData
      if data.isEmpty {  // the helper closed its output
        handle.readabilityHandler = nil
        return
      }
      for line in lines.append(data) {
        guard let message = try? JSONDecoder().decode(HelperMessage.self, from: line) else { continue }
        DispatchQueue.main.async { deliver(message) }
      }
    }
  }

  private static func openLog() -> FileHandle {
    let folder = URL.libraryDirectory.appending(path: "Logs/Mitra")
    let file = folder.appending(path: "helper.log")
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let size = (try? FileManager.default.attributesOfItem(atPath: file.path)[.size] as? Int) ?? 0
    // Start afresh when there is no log yet, or when it has grown past 1 MB.
    if size == 0 || size > 1_000_000 { try? Data().write(to: file) }
    guard let handle = try? FileHandle(forWritingTo: file) else { return .nullDevice }
    _ = try? handle.seekToEnd()
    return handle
  }
}

/// Holds the LineBuffer for one helper. macOS calls the reader one chunk at a time, but from
/// different threads, so a lock keeps it safe.
private final class LineBox: @unchecked Sendable {
  private var buffer = LineBuffer()
  private let lock = NSLock()

  func append(_ data: Data) -> [Data] {
    lock.withLock { buffer.append(data) }
  }
}
