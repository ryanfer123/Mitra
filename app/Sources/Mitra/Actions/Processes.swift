// Starting a program and collecting what it prints, with a time limit. Used for AppleScripts, compiling
// them, and the terminal commands the user clicked Run on.
//
// Programs are always started with a list of arguments, never through a shell, so ; | > and $ in
// anything the AI wrote have no meaning.

import Foundation

struct ProcessOutput: Sendable {
  var status: Int32
  var out: String
  var err: String
}

enum ProcessRunner {
  /// Nil if it couldn't start or ran past the limit (then it is stopped).
  static func run(
    _ executable: URL, arguments: [String], folder: URL? = nil, environment: [String: String]? = nil, limit: Duration
  ) async -> ProcessOutput? {
    let process = Process()
    process.executableURL = executable
    process.arguments = arguments
    if let folder { process.currentDirectoryURL = folder }
    if let environment { process.environment = environment }
    let output = Pipe()
    let errors = Pipe()
    process.standardOutput = output
    process.standardError = errors
    process.standardInput = FileHandle.nullDevice
    // Read while it runs, so a program that prints a lot never blocks on a full pipe.
    let collected = Collected()
    // At the end of the output a handler gets empty data, over and over: it switches itself off then.
    output.fileHandleForReading.readabilityHandler = { handle in
      let data = handle.availableData
      if data.isEmpty {
        handle.readabilityHandler = nil
        collected.ended(out: true)
      } else {
        collected.add(out: data)
      }
    }
    errors.fileHandleForReading.readabilityHandler = { handle in
      let data = handle.availableData
      if data.isEmpty {
        handle.readabilityHandler = nil
        collected.ended(out: false)
      } else {
        collected.add(err: data)
      }
    }

    let finished: Int32? = await withCheckedContinuation { (done: CheckedContinuation<Int32?, Never>) in
      let once = Once(done)
      process.terminationHandler = { once.resume($0.terminationStatus) }
      do {
        try process.run()
      } catch {
        once.resume(nil)
        return
      }
      let running = Running(process)
      Task {
        try? await Task.sleep(for: limit)
        if running.process.isRunning {
          running.process.terminate()
          once.resume(nil)
          // A program that ignores SIGTERM is killed 2 seconds later.
          try? await Task.sleep(for: .seconds(2))
          if running.process.isRunning { kill(running.process.processIdentifier, SIGKILL) }
        }
      }
    }
    // The handlers pick up what is still in the pipes, until both reach the end. Waiting for that
    // without a limit would hang when a program left a child running that still holds them (a dev
    // server, say), so give it 300 ms. The pipes close themselves when they are let go.
    for _ in 0..<30 where !collected.bothEnded {
      try? await Task.sleep(for: .milliseconds(10))
    }
    output.fileHandleForReading.readabilityHandler = nil
    errors.fileHandleForReading.readabilityHandler = nil
    guard let finished else { return nil }
    let (out, err) = collected.text()
    return ProcessOutput(status: finished, out: out, err: err)
  }
}

/// What a program printed. At most 64 KB of each is kept.
private final class Collected: @unchecked Sendable {
  private var out = Data()
  private var err = Data()
  private let lock = NSLock()

  func add(out data: Data) {
    lock.lock()
    if out.count < 65_536 { out.append(data.prefix(65_536 - out.count)) }
    lock.unlock()
  }

  func add(err data: Data) {
    lock.lock()
    if err.count < 65_536 { err.append(data.prefix(65_536 - err.count)) }
    lock.unlock()
  }

  private var outEnded = false
  private var errEnded = false

  func ended(out: Bool) {
    lock.lock()
    if out { outEnded = true } else { errEnded = true }
    lock.unlock()
  }

  var bothEnded: Bool {
    lock.lock()
    defer { lock.unlock() }
    return outEnded && errEnded
  }

  func text() -> (String, String) {
    lock.lock()
    defer { lock.unlock() }
    return (String(decoding: out, as: UTF8.self), String(decoding: err, as: UTF8.self))
  }
}

/// Lets the timer reach the process. Process is safe to ask isRunning and terminate from any thread.
private final class Running: @unchecked Sendable {
  let process: Process
  init(_ process: Process) { self.process = process }
}

/// Resumes a continuation only the first time, whichever of the process or the timer finishes first.
private final class Once: @unchecked Sendable {
  private var continuation: CheckedContinuation<Int32?, Never>?
  private let lock = NSLock()

  init(_ continuation: CheckedContinuation<Int32?, Never>) {
    self.continuation = continuation
  }

  func resume(_ value: Int32?) {
    lock.lock()
    let waiting = continuation
    continuation = nil
    lock.unlock()
    waiting?.resume(returning: value)
  }
}
