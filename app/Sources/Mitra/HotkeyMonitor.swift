// Watches the keyboard, in every app, for Ctrl+Option and Esc. What the keys mean is decided by
// HotkeyTracker; this file only passes key events on.
//
// The talk chord only needs modifier state. With Accessibility, we also receive
// Escape and can cancel a hold when an ordinary shortcut key is pressed elsewhere.

import AppKit
import ApplicationServices
import MitraCore

@MainActor
final class HotkeyMonitor {
  var onAction: (HotkeyAction) -> Void = { _ in }
  var onEscape: () -> Void = {}

  private var tracker = HotkeyTracker()
  private var monitors: [Any] = []
  private var waitingForPermission: Timer?
  private var releaseCheck: Timer?
  private var chordCheck: Timer?

  var isMonitoring: Bool { chordCheck?.isValid == true || monitors.count >= 2 }

  func start() {
    // "Local" sees keys typed in our own windows. It needs no permission.
    if let local = NSEvent.addLocalMonitorForEvents(
      matching: [.flagsChanged, .keyDown],
      handler: { [weak self] event in
        self?.handle(event)
        return event
      })
    {
      monitors.append(local)
    }
    if AXIsProcessTrusted() {
      watchOtherApps()
      return
    }
    watchChord()
    waitingForPermission = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
      MainActor.assumeIsolated {
        guard let self, AXIsProcessTrusted() else { return }
        self.waitingForPermission?.invalidate()
        self.waitingForPermission = nil
        self.watchOtherApps()
      }
    }
  }

  /// Without global key events, sample only the four modifier flags used by HotkeyTracker.
  /// Brief chords (e.g. Option-Space or Ctrl-Option plus an arrow) should not open the mic.
  private func watchChord() {
    let mask: NSEvent.ModifierFlags = [.control, .option, .command, .shift]
    let chord: NSEvent.ModifierFlags = [.control, .option]
    var pending: TimeInterval?
    var previous: NSEvent.ModifierFlags = []
    let timer = Timer(timeInterval: 0.04, repeats: true) { [weak self] _ in
      MainActor.assumeIsolated {
        guard let self else { return }
        let flags = NSEvent.modifierFlags.intersection(mask)
        let now = ProcessInfo.processInfo.systemUptime
        if flags != previous {
          previous = flags
          pending = flags == chord ? now : nil
          if flags != chord { self.modifiersChanged(flags, at: now) }
        }
        if let since = pending, now - since >= 0.15 {
          pending = nil
          self.modifiersChanged(chord, at: since)
        }
      }
    }
    timer.tolerance = 0.008
    RunLoop.main.add(timer, forMode: .common)
    chordCheck = timer
  }

  /// "Global" sees keys typed in every other app, and can never change or block them.
  private func watchOtherApps() {
    if let global = NSEvent.addGlobalMonitorForEvents(
      matching: [.flagsChanged, .keyDown], handler: { [weak self] event in self?.handle(event) })
    {
      chordCheck?.invalidate()
      chordCheck = nil
      monitors.append(global)
    } else if chordCheck == nil {
      watchChord()
    }
  }

  private func handle(_ event: NSEvent) {
    if event.type == .flagsChanged {
      modifiersChanged(event.modifierFlags, at: event.timestamp)
      return
    }
    let escapeKey: UInt16 = 53
    if event.keyCode == escapeKey { onEscape() }
    // Esc counts as a pressed key too, so letting go afterwards doesn't send anything.
    if let action = tracker.keyPressed() { report(action) }
  }

  private func modifiersChanged(_ flags: NSEvent.ModifierFlags, at time: TimeInterval) {
    var held: Modifiers = []
    if flags.contains(.control) { held.insert(.control) }
    if flags.contains(.option) { held.insert(.option) }
    if flags.contains(.command) { held.insert(.command) }
    if flags.contains(.shift) { held.insert(.shift) }
    if let action = tracker.modifiersChanged(held, at: time) { report(action) }
  }

  private func report(_ action: HotkeyAction) {
    releaseCheck?.invalidate()
    releaseCheck = nil
    if action == .start { watchForMissedRelease() }
    onAction(action)
  }

  /// macOS sends us no key events while one of our own menus is open, so we could miss the moment
  /// the keys are let go and leave the microphone on. While listening, also look for ourselves.
  private func watchForMissedRelease() {
    let timer = Timer(timeInterval: 0.25, repeats: true) { [weak self] _ in
      MainActor.assumeIsolated {
        let flags = NSEvent.modifierFlags
        guard !flags.contains([.control, .option]) else { return }
        // Key events count time from when the Mac started, and so does systemUptime.
        self?.modifiersChanged(flags, at: ProcessInfo.processInfo.systemUptime)
      }
    }
    // "common" keeps the timer running while a menu is open.
    RunLoop.main.add(timer, forMode: .common)
    releaseCheck = timer
  }
}
