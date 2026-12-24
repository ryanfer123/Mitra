import Foundation
import Testing

@testable import MitraCore

// Shorthand for the pair that starts listening.
private let both: Modifiers = [.control, .option]

@Test func holdingCtrlOptionForALongTimeStartsThenCommits() {
  var tracker = HotkeyTracker()
  #expect(tracker.modifiersChanged([.control], at: 0) == nil)
  #expect(tracker.modifiersChanged(both, at: 0.1) == .start)
  #expect(tracker.modifiersChanged([], at: 1.1) == .commit)
}

@Test func aQuickTapCancels() {
  var tracker = HotkeyTracker()
  #expect(tracker.modifiersChanged(both, at: 0) == .start)
  #expect(tracker.modifiersChanged([], at: 0.2) == .cancel)
}

@Test func releasingOneKeyAtATimeStillCommitsOnce() {
  var tracker = HotkeyTracker()
  #expect(tracker.modifiersChanged(both, at: 0) == .start)
  #expect(tracker.modifiersChanged([.control], at: 1) == .commit)
  #expect(tracker.modifiersChanged([], at: 1.1) == nil)
}

@Test func exactlyTheMinimumHoldCommits() {
  var tracker = HotkeyTracker(minimumHold: 0.3)
  #expect(tracker.modifiersChanged(both, at: 10) == .start)
  #expect(tracker.modifiersChanged([], at: 10.3) == .commit)
}

@Test func anotherKeyWhileHeldCancelsAndReleaseDoesNothing() {
  var tracker = HotkeyTracker()
  #expect(tracker.modifiersChanged(both, at: 0) == .start)
  #expect(tracker.keyPressed() == .cancel)
  #expect(tracker.modifiersChanged([], at: 2) == nil)
}

@Test func keyPressedWithNothingHeldIsIgnored() {
  var tracker = HotkeyTracker()
  #expect(tracker.keyPressed() == nil)
  // ...and it must not stop a later hold from working.
  #expect(tracker.modifiersChanged(both, at: 0) == .start)
}

@Test func addingCommandCancels() {
  var tracker = HotkeyTracker()
  #expect(tracker.modifiersChanged(both, at: 0) == .start)
  #expect(tracker.modifiersChanged([.control, .option, .command], at: 0.5) == .cancel)
  #expect(tracker.modifiersChanged(both, at: 0.6) == nil)  // Command let go: still blocked
  #expect(tracker.modifiersChanged([], at: 0.7) == nil)
}

@Test func ctrlOptionCommandFromTheStartDoesNothing() {
  var tracker = HotkeyTracker()
  #expect(tracker.modifiersChanged([.control, .option, .command], at: 0) == nil)
  #expect(tracker.modifiersChanged(both, at: 0.5) == nil)
  #expect(tracker.modifiersChanged([], at: 1) == nil)
}

@Test func afterACancelNothingStartsUntilEveryKeyIsReleased() {
  var tracker = HotkeyTracker()
  #expect(tracker.modifiersChanged(both, at: 0) == .start)
  #expect(tracker.keyPressed() == .cancel)
  #expect(tracker.modifiersChanged([.control], at: 1) == nil)  // Option released
  #expect(tracker.modifiersChanged(both, at: 1.2) == nil)  // Option pressed again, Ctrl still down
  #expect(tracker.modifiersChanged([], at: 2) == nil)  // everything up
  #expect(tracker.modifiersChanged(both, at: 3) == .start)  // fresh start works
}

@Test func afterACommitAGripOnOneKeyDoesNotRestart() {
  var tracker = HotkeyTracker()
  #expect(tracker.modifiersChanged(both, at: 0) == .start)
  #expect(tracker.modifiersChanged([.control], at: 1) == .commit)
  #expect(tracker.modifiersChanged(both, at: 1.1) == nil)
}

@Test func aShortcutKeyWhileOnlyCtrlIsHeldBlocksTheStart() {
  var tracker = HotkeyTracker()
  #expect(tracker.modifiersChanged([.control], at: 0) == nil)
  #expect(tracker.keyPressed() == nil)  // Ctrl+C or similar
  #expect(tracker.modifiersChanged(both, at: 0.5) == nil)
  #expect(tracker.modifiersChanged([], at: 1) == nil)
}

@Test func shiftOrCommandAloneNeverStarts() {
  var tracker = HotkeyTracker()
  #expect(tracker.modifiersChanged([.shift], at: 0) == nil)
  #expect(tracker.modifiersChanged([.command], at: 1) == nil)
  #expect(tracker.modifiersChanged([], at: 2) == nil)
}
