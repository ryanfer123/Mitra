// Everything about the screen during one question: red marks go in, snapshots come out.
//
//   keys down ─▶ start()    a MarkerPanel on every display
//   each mark ─▶ capture    the display it was drawn on, straight away, with the mark drawn onto it
//   keys up   ─▶ release()  drawing ends at once, and one last capture starts
//   then      ─▶ finish()   gathers the pictures, waiting a moment for any that are still running
//   cancelled ─▶ discard()  forget everything
//
// Pictures only ever live in memory. They are never saved to disk, and never logged.

import AppKit
import MitraCore
import Vision

@MainActor
final class ScreenWatcher {
  /// What one capture gave us.
  private typealias Capture = Result<Snapshot, ScreenCapturer.Failure>

  /// The windows of Mitra's own widgets on screen: drawings, the video and build cards. The user may
  /// circle or ask about any of them, so they are in the pictures. Our other windows never are.
  var ownWidgets: () -> Set<CGWindowID> = { [] }
  /// The display most recently captured for a mark or final snapshot.
  private(set) var lastCapturedDisplay: CGDirectDisplayID?
  /// Bounding boxes of the user's red marks in global AppKit screen coordinates.
  private(set) var lastMarkRects: [CGRect] = []

  /// The `NSScreen` matching `lastCapturedDisplay`, falling back to the screen under the pointer or main screen.
  var lastCapturedScreen: NSScreen? {
    if let id = lastCapturedDisplay,
      let match = NSScreen.screens.first(where: { $0.displayID == id })
    {
      return match
    }
    let pointer = NSEvent.mouseLocation
    return NSScreen.screens.first { NSMouseInRect(pointer, $0.frame, false) } ?? NSScreen.main
  }

  /// The helper waits 2 seconds for the pictures, so send what we have before that.
  private static let patience = Duration.seconds(1.5)

  private let settings: SettingsStore
  private var panels: [CGDirectDisplayID: MarkerPanel] = [:]

  // ---- facts about the current question ----
  /// Whether the windows for drawing are up. False when the user or macOS doesn't allow snapshots.
  private var watching = false
  private var startedAt = ContinuousClock.now
  private var app: String?
  /// One running or finished capture per mark, in the order they were drawn.
  private var marks: [Task<Capture, Never>] = []
  /// The capture from when the keys went up.
  private var last: Task<Capture, Never>?
  /// The windows on the display of the last picture, front-most first, read when the keys went up.
  private var windows: [ScreenWindow] = []
  /// How the screen looked when the walkthrough's circle was drawn, to notice that a click changed it.
  private var circledLook: ScreenLook?
  /// Goes up with every question, so an old one can't clear the pictures of a new one.
  private var question = 0

  init(settings: SettingsStore) {
    self.settings = settings
  }

  func start() {
    discard()
    lastMarkRects = []
    startedAt = .now
    app = nameOfAppInFront()
    watching = settings.canShareScreen && ScreenCapturer.isAllowed
    guard watching else { return }
    updatePanels()
    for panel in panels.values { panel.show() }
  }

  /// The keys went up. Clicks reach other apps again from this moment.
  func release() {
    guard watching else { return }
    // Ends a mark that is still being drawn, which adds one more capture to `marks`.
    for panel in panels.values { panel.finish() }
    watching = false
    captureLast()
    windows = windowsOnCapturedDisplay()
  }

  /// Everything that must happen now happens before this returns. Only the pictures come later, so a
  /// new question can start in the meantime without the two getting mixed up.
  func finish() -> Task<Screen, Never> {
    release()
    guard settings.canShareScreen else { return Task { Screen(status: .off) } }
    guard ScreenCapturer.isAllowed else {
      // Asked in the background, so the app never waits for macOS's window.
      Task.detached { ScreenCapturer.askOnce() }
      return Task { Screen(status: .notAllowed) }
    }
    // Nil if the permission was given while the keys were down.
    if last == nil { captureLast() }
    if windows.isEmpty { windows = windowsOnCapturedDisplay() }
    return Task { [marks, last, app, question, windows] in
      let drawn = await results(of: marks + (last.map { [$0] } ?? []), within: Self.patience)
      // The pictures are on their way to the helper, so don't keep a copy here.
      if question == self.question { self.forgetPictures() }
      var screen = Self.screen(app: app, marks: drawn.prefix(marks.count), last: drawn.dropFirst(marks.count))
      if screen.status == .shown, !windows.isEmpty { screen.windows = windows }
      return screen
    }
  }

  /// One picture of `screen` for a walkthrough step: no marks, no keys held. The red pen circles
  /// of the step before are already gone, so the model sees the screen as the user does.
  ///
  /// It waits until the page holds still. With `afterClick` it first waits for the page to look
  /// different from when the circle was drawn, because a slow site shows the old page for a while.
  func snapshot(of target: NSScreen, afterClick: Bool) -> Task<Screen, Never> {
    guard settings.canShareScreen else { return Task { Screen(status: .off) } }
    guard ScreenCapturer.isAllowed else {
      Task.detached { ScreenCapturer.askOnce() }
      return Task { Screen(status: .notAllowed) }
    }
    guard let id = target.displayID else { return Task { Screen(status: .failed) } }
    lastCapturedDisplay = id
    let app = nameOfAppInFront()
    let hidden = settings.blockedIDs
    let size = target.frame.size
    let before = afterClick ? circledLook : nil
    return Task {
      await Self.untilStill(id, hiding: hidden, changedFrom: before)
      let shot = capture(id, size: size, mark: nil, menuBar: app != nil, grid: true)
      switch await shot.value {
      case .success(let picture): return Screen(status: .shown, app: app, images: [picture])
      case .failure(.notAllowed): return Screen(status: .notAllowed)
      case .failure: return Screen(status: .failed)
      }
    }
  }

  /// Where `words` are written on `target` right now, for a walkthrough's circle. Read on this Mac from
  /// a picture that is never kept or sent.
  func find(_ words: String, on target: NSScreen) -> Task<[FoundWords], Never> {
    guard settings.canShareScreen, let id = target.displayID else { return Task { [] } }
    let hidden = settings.blockedIDs
    let menuBar = nameOfAppInFront() != nil
    return Task {
      let (found, look) = await Self.read(words, on: id, hiding: hidden, menuBar: menuBar)
      circledLook = look
      return found
    }
  }

  // A one-shot local request. These pixels and OCR results never enter the helper.
  @concurrent
  nonisolated static func localRead(_ request: LocalScreen, display: CGDirectDisplayID, hidden: Set<String>) async throws -> (String, [FoundWords]) {
    let image = try await ScreenCapturer().capture(display: display, hiding: hidden, showing: [], explicitLocal: true)
    return try await recognize(request, in: image)
  }

  @concurrent
  nonisolated static func recognize(_ request: LocalScreen, in image: CGImage) async throws -> (String, [FoundWords]) {
    try Task.checkCancellation()
    switch request {
    case .point(let words): return ("", findWords(words, in: image))
    case .explain:
      let ocr = VNRecognizeTextRequest()
      ocr.automaticallyDetectsLanguage = true
      try VNImageRequestHandler(cgImage: image).perform([ocr])
      return ((ocr.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n"), [])
    }
  }

  /// Off the main thread: reading a whole screen takes a moment.
  @concurrent
  private nonisolated static func read(
    _ words: String, on display: CGDirectDisplayID, hiding hidden: Set<String>, menuBar: Bool
  ) async -> ([FoundWords], ScreenLook?) {
    guard let image = try? await ScreenCapturer().capture(display: display, hiding: hidden, showing: [], menuBar: menuBar)
    else { return ([], nil) }
    return (findWords(words, in: image), ScreenLook(image))
  }

  /// Returns once two looks a moment apart are the same, and differ from `before` if there is one.
  /// Gives up after 2.5 seconds: a video never holds still, and some clicks change nothing. The
  /// helper waits 4 seconds for the picture.
  @concurrent
  private nonisolated static func untilStill(
    _ display: CGDirectDisplayID, hiding hidden: Set<String>, changedFrom before: ScreenLook?
  ) async {
    let start = ContinuousClock.now
    var last: ScreenLook?
    while start.duration(to: .now) < .seconds(2.5), !Task.isCancelled {
      guard let image = try? await ScreenCapturer().capture(display: display, hiding: hidden, showing: []),
        let look = ScreenLook(image)
      else { return }
      let isNew = before.map { look.differs(from: $0) } ?? true
      if isNew, let last, !look.differs(from: last) { return }
      last = look
      try? await Task.sleep(for: .milliseconds(200))
    }
  }

  func discard() {
    question += 1
    watching = false
    windows = []
    lastMarkRects = []
    forgetPictures()
    for panel in panels.values { panel.discard() }
  }

  /// Also stops captures that are still running.
  private func forgetPictures() {
    for task in marks { task.cancel() }
    marks = []
    last?.cancel()
    last = nil
  }

  /// A capture that failed or took too long is skipped. The others are still sent.
  private static func screen(app: String?, marks: ArraySlice<Capture?>, last: ArraySlice<Capture?>) -> Screen {
    let images = snapshotsToSend(
      marks: marks.compactMap { try? $0?.get() }, final: last.compactMap { try? $0?.get() }.first)
    if !images.isEmpty { return Screen(status: .shown, app: app, images: images) }
    let refused = (marks + last).contains { if case .failure(.notAllowed) = $0 { true } else { false } }
    return Screen(status: refused ? .notAllowed : .failed)
  }

  // ---- capturing ----

  private func markFinished(_ points: [CGPoint], on display: CGDirectDisplayID, frame: CGRect) {
    guard watching else { return }
    lastCapturedDisplay = display
    if let rect = Self.appKitRect(for: points, in: frame) {
      lastMarkRects.append(rect)
    }
    marks.append(capture(display, size: frame.size, mark: points))
  }

  private func captureLast() {
    guard let target = displayUnderPointer() else {
      last = nil
      return
    }
    lastCapturedDisplay = target.id
    last = capture(target.id, size: target.size, mark: nil)
  }

  /// Converts top-left display-local mark points into a global AppKit screen bounding box.
  private static func appKitRect(for points: [CGPoint], in displayFrame: CGRect) -> CGRect? {
    guard let first = points.first else { return nil }
    var minX = first.x
    var maxX = first.x
    var minY = first.y
    var maxY = first.y
    for p in points.dropFirst() {
      minX = min(minX, p.x)
      maxX = max(maxX, p.x)
      minY = min(minY, p.y)
      maxY = max(maxY, p.y)
    }
    return CGRect(
      x: displayFrame.minX + minX,
      y: displayFrame.maxY - maxY,
      width: maxX - minX,
      height: maxY - minY)
  }

  private func capture(
    _ display: CGDirectDisplayID, size: CGSize, mark: [CGPoint]?, menuBar: Bool = false, grid: Bool = false
  ) -> Task<Capture, Never> {
    let hidden = settings.blockedIDs
    let widgets = ownWidgets()
    let seconds = startedAt.duration(to: .now) / .seconds(1)
    // Only marks carry a time, so the AI can match them with what was said at that moment.
    let markedAt = mark == nil ? nil : (seconds * 10).rounded() / 10
    return Task {
      await Self.take(
        display, size: size, mark: mark, markedAt: markedAt, hiding: hidden, showing: widgets, menuBar: menuBar, grid: grid)
    }
  }

  /// "@concurrent" keeps this off the main thread, so making the picture never makes the red line
  /// stutter while the user draws the next mark.
  @concurrent
  private nonisolated static func take(
    _ display: CGDirectDisplayID, size: CGSize, mark: [CGPoint]?, markedAt: Double?, hiding hidden: Set<String>,
    showing widgets: Set<CGWindowID>, menuBar: Bool = false, grid: Bool = false
  ) async -> Capture {
    do throws(ScreenCapturer.Failure) {
      let image = try await ScreenCapturer().capture(display: display, hiding: hidden, showing: widgets, menuBar: menuBar)
      guard let jpeg = makeSnapshot(image, mark: mark, displaySize: size, grid: grid) else { return .failure(.failed) }
      return .success(Snapshot(jpeg: jpeg, markedAt: markedAt))
    } catch {
      return .failure(error)
    }
  }

  // ---- displays and apps ----

  /// One panel per display. Displays can be plugged in or rearranged at any time, so check each time.
  private func updatePanels() {
    var current: [CGDirectDisplayID: MarkerPanel] = [:]
    for screen in NSScreen.screens {
      guard let id = screen.displayID else { continue }
      if let panel = panels[id], panel.frame == screen.frame {
        current[id] = panel
        continue
      }
      let panel = MarkerPanel(screen: screen)
      let frame = screen.frame
      panel.onMark = { [weak self] points in self?.markFinished(points, on: id, frame: frame) }
      current[id] = panel
    }
    for (id, panel) in panels where current[id] !== panel { panel.orderOut(nil) }
    panels = current
  }

  private func displayUnderPointer() -> (id: CGDirectDisplayID, size: CGSize)? {
    let pointer = NSEvent.mouseLocation
    let screen = NSScreen.screens.first { NSMouseInRect(pointer, $0.frame, false) } ?? NSScreen.main
    guard let screen, let id = screen.displayID else { return nil }
    return (id, screen.frame.size)
  }

  /// Which app has which window where, so the AI can tell the page being read from an empty corner.
  /// Only app names and boxes, never window titles. Apps hidden in Settings, and Mitra's own
  /// windows, are left out.
  private func windowsOnCapturedDisplay() -> [ScreenWindow] {
    guard let display = lastCapturedScreen?.frame,
      let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        as? [[String: Any]]
    else { return [] }
    let me = ProcessInfo.processInfo.processIdentifier
    let frontPid = NSWorkspace.shared.frontmostApplication?.processIdentifier
    // Window boxes count from the top left of the main display; AppKit counts from its bottom left.
    let mainHeight = NSScreen.screens.first?.frame.height ?? display.height
    let blocked = settings.blockedIDs.map { $0.lowercased() }
    var frames: [(app: String, frame: CGRect, isFront: Bool)] = []
    for info in list {
      guard (info[kCGWindowLayer as String] as? Int) == 0,
        let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid != me,
        let bounds = info[kCGWindowBounds as String] as? NSDictionary,
        let box = CGRect(dictionaryRepresentation: bounds),
        (info[kCGWindowAlpha as String] as? Double ?? 1) > 0.05
      else { continue }
      let owner = NSRunningApplication(processIdentifier: pid)
      let id = owner?.bundleIdentifier?.lowercased() ?? ""
      if blocked.contains(where: { id == $0 || id.hasPrefix($0 + ".") }) { continue }
      guard let name = owner?.localizedName ?? info[kCGWindowOwnerName as String] as? String else { continue }
      let frame = CGRect(x: box.minX, y: mainHeight - box.maxY, width: box.width, height: box.height)
      frames.append((name, frame, pid == frontPid))
    }
    return screenWindows(frames, on: display)
  }

  /// Nil for a hidden app: even its name stays private.
  private func nameOfAppInFront() -> String? {
    guard let front = NSWorkspace.shared.frontmostApplication, let name = front.localizedName else { return nil }
    let id = front.bundleIdentifier?.lowercased() ?? ""
    if settings.blockedIDs.contains(where: { id == $0.lowercased() || id.hasPrefix($0.lowercased() + ".") }) {
      return nil
    }
    // The helper accepts at most 100 characters, counted the way JavaScript counts them.
    return String(decoding: name.utf16.prefix(100), as: UTF16.self)
  }
}

extension NSScreen {
  /// The number macOS's capture functions use for this display.
  var displayID: CGDirectDisplayID? {
    deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID
  }
}
