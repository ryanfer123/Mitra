import Observation

/// The tour borrows the usual shortcuts. A practice hold never starts a turn.
@MainActor @Observable
public final class WelcomePractice {
  public enum Step: Sendable { case open, talk, tasks }
  public private(set) var step: Step = .open
  public private(set) var holding = false
  public private(set) var quickTap = false
  public enum Activity: CaseIterable, Sendable { case lesson, type, folder, capture }
  public var activity = Activity.lesson
  public var hindi = false
  public var topic = "Saturn"

  public init() {}

  public func next() {
    holding = false
    quickTap = false
    switch step {
    case .open: step = .talk
    case .talk: step = .tasks
    case .tasks: break
    }
  }

  public func back() {
    holding = false
    quickTap = false
    step = step == .tasks ? .talk : .open
  }

  public func practice(_ action: HotkeyAction) {
    guard step == .talk else { return }
    switch action {
    case .start:
      holding = true
      quickTap = false
    case .commit:
      if holding { next() }
    case .cancel:
      quickTap = holding
      holding = false
    }
  }
}
