// Background robots as the dock shows them. The helper decides everything (state, status line,
// which buttons); the app only shows the rows, sends presses and answers back, and glows when a
// robot finishes or needs the user.
//
// Where it fits: Messages.swift reads the helper's "jobs" message into [JobView]. JobList keeps them in
// the order the dock shows and works out what the notch should show. Robots/ draws them.

import Foundation

public enum JobState: String, Codable, Equatable, Sendable {
  case queued, running, question, done, failed, stopped
}

public enum JobKind: String, Codable, Equatable, Sendable {
  /// files: tidying a folder such as the Desktop. It shows its plan first and can be undone.
  case coding, research, files
}

public enum JobButton: String, Codable, Equatable, Sendable, CaseIterable {
  /// view: open what the robot made. open: its code in VS Code. reveal: show it in Finder.
  case stop, retry, merge, view, open, reveal, undo, dismiss
}

public struct JobQuestion: Codable, Equatable, Sendable {
  public var text: String
  public var options: [String]

  public init(text: String, options: [String] = []) {
    self.text = text
    self.options = options
  }
}

public struct JobView: Codable, Equatable, Sendable, Identifiable {
  public var id: String
  /// The robot's own name, such as Mochi.
  public var robot: String
  /// What it does, such as "Fix the login bug".
  public var name: String
  public var kind: JobKind
  public var state: JobState
  /// 0 to 7: which of the robots' colours.
  public var color: Int
  public var line: String
  public var question: JobQuestion?
  public var summary: String?
  /// Where it works or saves, such as "Desktop › Toothbrush".
  public var place: String?
  public var buttons: [JobButton]

  public init(
    id: String, robot: String, name: String, kind: JobKind, state: JobState, color: Int, line: String,
    question: JobQuestion? = nil, summary: String? = nil, place: String? = nil, buttons: [JobButton] = []
  ) {
    self.id = id
    self.robot = robot
    self.name = name
    self.kind = kind
    self.state = state
    self.color = color
    self.line = line
    self.question = question
    self.summary = summary
    self.place = place
    self.buttons = buttons
  }

  /// At work, or about to be.
  public var isWorking: Bool { state == .running || state == .queued }

  /// "Claude Code" for coding jobs, so the user knows who is working.
  public var tool: String { kind == .coding ? "Claude Code" : "Mitra" }
}

/// Something about a robot that just changed, so the notch shows it.
public enum Pulse: Equatable, Sendable {
  /// A new robot: it flies up and docks in the notch.
  case started(JobView)
  case finished(JobView)
  case failed(JobView)
  case needsYou(JobView)
}

public struct JobList: Equatable, Sendable {
  public private(set) var jobs: [JobView] = []
  private var started = false

  public init() {}

  /// The ones that wait for the user come first, then failures, then finished ones, then the rest.
  public var ordered: [JobView] {
    func rank(_ state: JobState) -> Int {
      switch state {
      case .question: 0
      case .failed: 1
      case .done: 2
      case .running: 3
      case .queued: 4
      case .stopped: 5
      }
    }
    return jobs.enumerated().sorted { a, b in
      rank(a.element.state) != rank(b.element.state) ? rank(a.element.state) < rank(b.element.state) : a.offset < b.offset
    }.map(\.element)
  }

  /// The robot that waits for the user, if any. The notch glows in its colour.
  public var waiting: JobView? { jobs.first { $0.state == .question } }

  /// Take the helper's newest list. Gives what the notch should show: only changes, never the first list.
  public mutating func update(_ new: [JobView]) -> [Pulse] {
    let old = Dictionary(jobs.map { ($0.id, $0.state) }, uniquingKeysWith: { first, _ in first })
    jobs = new
    guard started else {
      started = true
      return []
    }
    return new.compactMap { job in
      let before = old[job.id]
      guard before != job.state else { return nil }
      switch job.state {
      case .question: return .needsYou(job)
      case .done: return .finished(job)
      case .failed: return .failed(job)
      case .queued, .running: return before == nil ? .started(job) : nil
      case .stopped: return nil
      }
    }
  }
}
