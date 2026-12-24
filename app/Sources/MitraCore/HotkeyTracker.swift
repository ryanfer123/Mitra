// Decides what the Ctrl+Option push-to-talk hotkey means, from the stream of modifier-key changes.
//
// Where it fits: the app's real keyboard listener (AppKit, outside MitraCore) feeds it
//   - modifiersChanged(...)  whenever Ctrl/Option/Command/Shift go down or up
//   - keyPressed()           whenever any ordinary key goes down (Esc is sent separately)
// and gets back a HotkeyAction (start, commit or cancel) for TurnMachine, or nil for "nothing".
//
// The tricky part: Ctrl+Option is also used by VoiceOver and many app shortcuts, so we must back off
// quickly when the user is clearly doing something else. The tracker has three phases:
//
//   idle ──(exactly Ctrl+Option)──▶ active ──(released)──▶ commit or cancel ──▶ blocked/idle
//     ▲                               │
//     │                               └─(another key, or Cmd/Shift added)──▶ cancel ──▶ blocked
//     └────────(every key released)──────────────── blocked
//
// "blocked" means: ignore everything until every modifier key is up. That stops a half-released
// chord (Ctrl still down, Option pressed again) from starting a new recording by accident.

import Foundation

/// The modifier keys we care about. An OptionSet is a small bit-field: [.control, .option] means both.
public struct Modifiers: OptionSet, Sendable {
  public let rawValue: Int
  public init(rawValue: Int) { self.rawValue = rawValue }

  public static let control = Modifiers(rawValue: 1 << 0)
  public static let option = Modifiers(rawValue: 1 << 1)
  public static let command = Modifiers(rawValue: 1 << 2)
  public static let shift = Modifiers(rawValue: 1 << 3)
}

/// What the hotkey wants the conversation to do.
public enum HotkeyAction: Equatable, Sendable {
  /// Ctrl+Option went down: begin listening.
  case start
  /// Released after a real hold: the user finished speaking.
  case commit
  /// Released too quickly, or something else was pressed: throw the recording away.
  case cancel
}

public struct HotkeyTracker: Sendable {
  private enum Phase: Sendable {
    case idle
    /// Ctrl+Option went down at this time.
    case active(since: TimeInterval)
    /// Ignore everything until all modifier keys are released.
    case blocked
  }

  /// The chord that starts listening.
  private static let chord: Modifiers = [.control, .option]

  private let minimumHold: TimeInterval
  private var phase: Phase = .idle
  /// The modifiers that were down after the latest change (used to spot "a key pressed while Ctrl is held").
  private var held: Modifiers = []

  /// minimumHold: a hold shorter than this (seconds) counts as an accidental tap and is cancelled.
  public init(minimumHold: TimeInterval = 0.3) {
    self.minimumHold = minimumHold
  }

  /// Call when the set of held modifier keys changes. `m` is everything held right now.
  public mutating func modifiersChanged(_ m: Modifiers, at time: TimeInterval) -> HotkeyAction? {
    held = m
    // Anything besides Ctrl and Option (Command, Shift) makes this "some other shortcut".
    let hasExtras = !m.subtracting(Self.chord).isEmpty

    switch phase {
    case .idle:
      if hasExtras {
        phase = .blocked  // e.g. Ctrl+Option+Command from the start: not ours
        return nil
      }
      if m == Self.chord {
        phase = .active(since: time)
        return .start
      }
      return nil  // just Ctrl, just Option or nothing: keep waiting

    case .active(let since):
      if m == Self.chord { return nil }  // still holding
      // After this point the hold is over, one way or another. Wait for all keys up before restarting.
      phase = m.isEmpty ? .idle : .blocked
      if hasExtras { return .cancel }  // Command or Shift joined in
      // Ctrl or Option (or both) let go: a long enough hold is a finished question.
      return time - since >= minimumHold ? .commit : .cancel

    case .blocked:
      if m.isEmpty { phase = .idle }
      return nil
    }
  }

  /// Call when any ordinary key (not Esc, which the app sends separately) goes down.
  public mutating func keyPressed() -> HotkeyAction? {
    switch phase {
    case .active:
      phase = .blocked  // e.g. an arrow key: the user is using a shortcut, not talking
      return .cancel
    case .idle:
      // A shortcut such as Ctrl+C is in progress: don't let adding Option start recording.
      if !held.isEmpty { phase = .blocked }
      return nil
    case .blocked:
      return nil
    }
  }
}
