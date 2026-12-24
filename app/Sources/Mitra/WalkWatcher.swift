// Watches what the user does while a walkthrough step is circled, and reports it once the screen
// has settled. It only notices that something happened. It never records the screen, never reads
// what was typed, and never clicks.
//
//   a click (on the circle or elsewhere)     NSEvent global monitor
//   typing                                   NSEvent global monitor, counting keys only
//   scrolling                                NSEvent global monitor, counting how far
//   a menu opening                           the system's menu tracking notice, and menu windows
//   a new window or sheet, a new page title  the window list, looked at four times a second
//   another app in front                     NSWorkspace
//
// The timing rules (how long to wait for the page to settle, what counts on a typing step) are in
// MitraCore/Walkthrough.swift, where they are tested.

import AppKit
import MitraCore

@MainActor
final class WalkWatcher {
  /// The screen has settled after the user did something.
  var onReport: (WalkReport) -> Void = { _ in }
  /// The page moved under the circle: true when scrolling starts, false when it has stopped.
  var onPageMoving: (Bool) -> Void = { _ in }
  /// A minute went by with nothing done.
  var onIdle: () -> Void = {}
  /// Clicks on Mitra's own windows (the notch, the Stop pill) aren't the user's step.
  var isOwnWindow: (CGPoint) -> Bool = { _ in false }
  /// Bundle IDs the user hid from Mitra in Settings. Such an app is never named or described.
  var hiddenApps: () -> Set<String> = { [] }

  private(set) var step: WalkStep?
  private var targets: [CGRect] = []
  private var screen: NSScreen?
  private var tracker = WalkTracker(waitFor: .click, startedAt: 0)
  private var monitors: [Any] = []
  private var observers: [(NotificationCenter, any NSObjectProtocol)] = []
  private var ticker: Task<Void, Never>?
  private var baseline: WindowState?
  /// When the page last moved on a click step, until it has held still for a moment.
  private var movedAt: Double?
  private static let holdsStill = 0.35

  /// Watch for the user doing `step`, whose circles are `targets` (AppKit global points) on `screen`.
  func watch(_ step: WalkStep, targets: [CGRect], on screen: NSScreen) {
    stop()
    self.step = step
    self.targets = targets
    self.screen = screen
    tracker = WalkTracker(waitFor: step.waitFor, startedAt: Self.now)
    baseline = WindowState.read()

    if let clicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown], handler: { [weak self] _ in
      let point = NSEvent.mouseLocation
      Task { @MainActor [weak self] in self?.clicked(at: point) }
    }) {
      monitors.append(clicks)
    }
    // Only that a key went down, never which one. Esc belongs to Mitra (it stops the walkthrough).
    if let keys = NSEvent.addGlobalMonitorForEvents(matching: .keyDown, handler: { [weak self] event in
      guard event.keyCode != 53 else { return }
      Task { @MainActor [weak self] in self?.note(.typed) }
    }) {
      monitors.append(keys)
    }
    // On a scroll step, scrolling is the step. On any other, the circle has to follow the page.
    // Includes the glide after the fingers lift.
    if let scrolls = NSEvent.addGlobalMonitorForEvents(matching: .scrollWheel, handler: { [weak self] event in
        // A mouse wheel reports lines, a trackpad points. About 10 points make a line.
        let points = event.scrollingDeltaY * (event.hasPreciseScrollingDeltas ? 1 : 10)
        Task { @MainActor [weak self] in self?.scrolled(by: points) }
      })
    {
      monitors.append(scrolls)
    }
    let menus: NotificationCenter = DistributedNotificationCenter.default()
    observers.append(
      (
        menus,
        menus.addObserver(
          forName: NSNotification.Name("com.apple.HIToolbox.beginMenuTrackingNotification"), object: nil, queue: .main
        ) { [weak self] _ in Task { @MainActor [weak self] in self?.note(.menu) } }
      ))
    let workspace: NotificationCenter = NSWorkspace.shared.notificationCenter
    observers.append(
      (
        workspace,
        workspace.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) {
          [weak self] _ in Task { @MainActor [weak self] in self?.note(.app) }
        }
      ))
    ticker = Task { [weak self] in
      while !Task.isCancelled {
        try? await Task.sleep(for: .milliseconds(250))
        self?.tick()
      }
    }
  }

  /// The circle moved onto the button itself, so clicks are compared with that spot from now on.
  func move(to targets: [CGRect]) {
    self.targets = targets
  }

  /// Stop watching, keep nothing. The circles are the controller's to clear.
  func stop() {
    step = nil
    for monitor in monitors { NSEvent.removeMonitor(monitor) }
    monitors = []
    for (center, observer) in observers { center.removeObserver(observer) }
    observers = []
    ticker?.cancel()
    ticker = nil
    baseline = nil
    movedAt = nil
  }

  private static var now: Double { ProcessInfo.processInfo.systemUptime }

  private func clicked(at point: CGPoint) {
    guard step != nil, !isOwnWindow(point) else { return }
    if walkClickHits(point, targets: targets) {
      note(.clickedTarget)
    } else {
      note(.clickedElsewhere, point: spot(of: point))
    }
  }

  private func scrolled(by points: Double) {
    guard let step, abs(points) > 0 else { return }
    if step.waitFor.isScroll { return tracker.scroll(by: points, at: Self.now) }
    if movedAt == nil { onPageMoving(true) }
    movedAt = Self.now
  }

  /// The circled words aren't on the screen, so the step was chosen from a page that is gone. Report
  /// it as a page change, and the helper looks again.
  func lookAgain() {
    guard let step else { return }
    let report = WalkReport(walkId: step.walkId, step: step.step, happened: [.page], front: front())
    stop()
    onReport(report)
  }

  private func note(_ what: WalkHappening, point: WalkPoint? = nil) {
    guard step != nil else { return }
    tracker.note(what, at: Self.now, point: point)
  }

  /// Four times a second: has a window or a page changed, has the screen settled, is the user gone?
  private func tick() {
    guard let step else { return }
    let now = Self.now
    if let moved = movedAt, now - moved >= Self.holdsStill {
      movedAt = nil
      onPageMoving(false)
    }
    if let before = baseline {
      let after = WindowState.read()
      if after.app != before.app { note(.app) }
      if !after.windows.isSubset(of: before.windows), after.app == before.app { note(.window) }
      if after.title != before.title, after.app == before.app { note(.page) }
      if after.menuOpen && !before.menuOpen { note(.menu) }
      baseline = after
    }
    if tracker.isIdle(at: now) {
      stop()
      onIdle()
      return
    }
    guard let due = tracker.due, now >= due else { return }
    let report = tracker.report(walkId: step.walkId, step: step.step, front: front())
    stop()
    onReport(report)
  }

  /// A click's spot as 0..1000 of the walkthrough's display, top left, as the model reads snapshots.
  private func spot(of point: CGPoint) -> WalkPoint? {
    guard let frame = screen?.frame, frame.width > 0, frame.height > 0 else { return nil }
    let x = (point.x - frame.minX) / frame.width * 1000
    let y = (frame.maxY - point.y) / frame.height * 1000
    return WalkPoint(x: min(max(x, 0), 1000), y: min(max(y, 0), 1000))
  }

  /// The window in front, for the helper to tell whether a remembered step fits. Nothing for a hidden app.
  private func front() -> WalkFront? {
    guard let app = NSWorkspace.shared.frontmostApplication, let name = app.localizedName else { return nil }
    let id = app.bundleIdentifier?.lowercased() ?? ""
    if hiddenApps().contains(where: { id == $0.lowercased() || id.hasPrefix($0.lowercased() + ".") }) { return nil }
    let state = WindowState.read()
    return WalkFront(
      app: String(decoding: name.utf16.prefix(100), as: UTF16.self),
      title: state.title.map { String(decoding: $0.utf16.prefix(200), as: UTF16.self) },
      frame: state.frame.map { WalkFrame(x: $0.minX, y: $0.minY, width: $0.width, height: $0.height) })
  }
}

/// The front app's windows as the window list shows them. Titles need Screen Recording, which a
/// walkthrough has anyway, because it looks at the screen.
private struct WindowState {
  var app: pid_t?
  /// The front app's ordinary windows and sheets.
  var windows: Set<CGWindowID> = []
  /// The title of its biggest window, such as the page in a browser. Not the frontmost: a browser in
  /// full screen puts its toolbar in a small window with no title in front of the page.
  var title: String?
  /// That window's frame, top left of the main display.
  var frame: CGRect?
  /// A menu or pop-up list is open, in any app but Mitra.
  var menuOpen = false

  static func read() -> WindowState {
    var state = WindowState()
    let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier
    state.app = pid
    let own = ProcessInfo.processInfo.processIdentifier
    guard
      let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        as? [[String: Any]]
    else { return state }
    // The list runs from front to back.
    for info in list {
      let owner = info[kCGWindowOwnerPID as String] as? pid_t
      let layer = info[kCGWindowLayer as String] as? Int ?? 0
      guard owner != own else { continue }
      if layer == Int(CGWindowLevelForKey(.popUpMenuWindow)) { state.menuOpen = true }
      guard owner == pid, layer == 0, let number = info[kCGWindowNumber as String] as? CGWindowID else { continue }
      state.windows.insert(number)
      let bounds = (info[kCGWindowBounds as String] as? NSDictionary).flatMap { CGRect(dictionaryRepresentation: $0 as CFDictionary) } ?? .zero
      let biggest = state.frame ?? .zero
      if state.frame == nil || bounds.width * bounds.height > biggest.width * biggest.height {
        state.title = info[kCGWindowName as String] as? String
        state.frame = bounds
      }
    }
    return state
  }
}
