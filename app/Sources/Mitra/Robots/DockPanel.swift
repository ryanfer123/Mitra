// The window that hangs from the notch, and the clickable spot over the notch itself.
//
//        ▐████████ notch ████████▌   ◀── NotchHotspot: point at it or click it, and the home opens
//   ╭──────────────────────────────────────╮
//   │  home, question, arriving robot or    │   ◀── DockPanel: one black card. NotchStage (MitraCore)
//   │  finished robot                       │       says which of them, and StageView draws it
//   ╰──────────────────────────────────────╯
//
// NotchPanel, the island with the moving bars, lets every click through to the menu bar. So everything
// that can be clicked lives here, in windows of its own, just above the island.
//
// Typing goes to this window only after the user clicks a text field. Until then the keyboard stays
// with the app in front.

import AppKit
import MitraCore
import Observation
import SwiftUI

/// Everything the card shows. DockPanel and AppController change it, the views only read it.
@MainActor @Observable
final class DockModel {
  var local: LocalCommands?
  var stage: NotchStage = .hidden
  // These take the place of the composer inside the same nonactivating window.
  var macTask: MacTaskView?
  var dictation: DraftView?
  var showingTask: Bool { macTask != nil || dictation != nil }
  /// When this stage began, for the docking animation.
  var since = Date()
  /// Set when an arrived robot leaves its card and moves up into the notch.
  var leaving: Date?
  /// The size of the notch on the display in use, so the card can grow out of it.
  var notch = CGSize(width: 180, height: 32)

  var headerInset: CGFloat = 0
  var dashboardDrop: CGFloat = 0
  var jobs: [JobView] = []
  var codingApps: [CodingApp] = []
  var selected: String?
  /// True once the user closes the open row, so no row opens by itself until the home reopens.
  var allClosed = false
  var entries: [ConversationEntry] = []
  /// The 3D answers among them, which can be saved as clips.
  var clips: ClipLibrary?
  /// The exchange whose every word shows.
  var openEntry: String?
  /// Only for the snapshot pictures: this row looks as if the pointer is on it.
  var pointedEntry: String?
  /// Mitra's own question, which the home shows too.
  var question: OpenQuestion?
  var draft = ""
  /// The size of the card as it is drawn now.
  var cardSize = CGSize.zero

  var homeIsOpen: Bool { stage == .home }

  /// The robot whose row is open: the one picked, else the one that needs the user.
  var focus: JobView? {
    if allClosed { return nil }
    return jobs.first { $0.id == selected } ?? jobs.first { $0.state == .question }
  }

  /// The newest news of a robot that the stage shows.
  func now(_ job: JobView) -> JobView { jobs.first { $0.id == job.id } ?? job }
}

/// What the user can do in the card. AppController fills these in.
@MainActor
final class DockActions {
  var activateCodingApp: (CodingApp) -> Bool = { _ in false }
  var press: (String, JobButton) -> Void = { _, _ in }
  var answerRobot: (String, String) -> Void = { _, _ in }
  /// An answer to Mitra's own question.
  var reply: (String) -> Void = { _ in }
  /// The ✕ on a question.
  var closeQuestion: () -> Void = {}
  var openSettings: () -> Void = {}
  var clearHistory: () -> Void = {}
  var newSession: () -> Void = {}
  /// Open the home, with this robot's row open.
  var open: (String?) -> Void = { _ in }
}

@MainActor
final class DockPanel: NSPanel {
  let actions = DockActions()
  /// The home opened or closed, so the controller picks the stage again.
  var onHomeChanged: () -> Void = {}
  /// The home may not open by pointing at the notch right now, because the user is talking.
  var ignoresHover: () -> Bool = { false }
  /// Where the island is. Questions and robots appear on the same display.
  var display: NSScreen?

  let model = DockModel()
  private(set) var homeIsOpen = false
  /// Opened by a click, so it stays until the user clicks somewhere else.
  private var pinned = false
  private let hotspot = NotchHotspot()
  private let codingApps = CodingApps()
  private var outsideClicks: Any?
  private var watching: Task<Void, Never>?
  private var hiding: Task<Void, Never>?
  private static let width: CGFloat = 640

  init() {
    super.init(
      contentRect: CGRect(x: 0, y: 0, width: Self.width, height: 300),
      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 4)
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    isOpaque = false
    backgroundColor = .clear
    hasShadow = false
    hidesOnDeactivate = false
    isReleasedWhenClosed = false
    becomesKeyOnlyIfNeeded = true
    animationBehavior = .none
    title = "Mitra"
    actions.open = { [weak self] id in self?.openHome(selecting: id) }
    contentView = FirstClickHostingView(rootView: StageView(model: model, actions: actions))
    hotspot.onClick = { [weak self] in self?.notchClicked() }
    hotspot.onHover = { [weak self] in
      // A question or a robot is already there, and the pointer may be on its way to it.
      guard let self, self.model.stage == .hidden, !self.ignoresHover() else { return }
      NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
      Task { @MainActor in
        try? await Task.sleep(for: .milliseconds(60))
        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
      }
      self.openHome(pinned: false)
    }
    hotspot.place(heads: [])
    for event in [NSApplication.didChangeScreenParametersNotification, DashboardDisplay.changed] {
      NotificationCenter.default.addObserver(forName: event, object: nil, queue: .main) { [weak self] _ in
        MainActor.assumeIsolated {
          guard let self, self.model.stage == .home else { return }
          self.place(for: .home)
        }
      }
    }
  }

  func observeCodingApps(_ settings: SettingsStore) {
    codingApps.changed = { [weak self] apps in
      guard let self, self.model.codingApps != apps else { return }
      self.model.codingApps = apps
      self.hotspot.updateApps(apps)
    }
    actions.activateCodingApp = { [weak self, weak settings] app in
      guard let self, let settings, settings.showCodingApps,
        CodingStatus.appName(bundleID: app.id, excluding: settings.blockedIDs) != nil,
        self.model.codingApps.contains(app) else { return false }
      guard app.activate() else {
        self.codingApps.refresh()
        return false
      }
      self.closeHome()
      return true
    }
    codingApps.observe(settings)
  }

  /// Only so a text field can take typing, once the user clicks it.
  override var canBecomeKey: Bool { !model.showingTask }
  override var canBecomeMain: Bool { false }
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

  /// The robot whose question is in front of the user, so holding the keys answers it by voice.
  var answering: RobotAnswer? {
    let job: JobView? =
      switch model.stage {
      case .question(let question): question.robot
      // With Mitra's own question in the home too, only a row the user opened counts.
      case .home: model.question == nil || model.selected != nil ? model.focus : nil
      default: nil
      }
    guard let job, job.state == .question else { return nil }
    return RobotAnswer(id: job.id, robot: job.robot)
  }

  /// The pointer is on the card, so it must not close by itself now.
  var isPointedAt: Bool { cardContains(NSEvent.mouseLocation) }

  /// Is this spot on the card itself, and not on the see-through part of the window around it?
  func cardContains(_ point: CGPoint) -> Bool { isVisible && cardFrame.contains(point) }

  func updateFocus(_ session: FocusSession) { hotspot.updateFocus(session) }

  func update(_ ordered: [JobView]) {
    // The helper sends the list up to four times a second, often unchanged. Setting it anyway would
    // redraw the open home each time.
    guard ordered != model.jobs else { return }
    model.jobs = ordered
    if let selected = model.selected, !ordered.contains(where: { $0.id == selected }) { model.selected = nil }
    hotspot.place(heads: ordered)
  }

  /// While the island or a card is open it shows the robots itself, so the faces beside the notch step aside.
  func islandOpened(_ open: Bool) {
    islandIsOpen = open
    hotspot.hideFaces(open || model.stage != .hidden)
  }
  private var islandIsOpen = false

  /// Show this stage, or hide the window when there is nothing to show.
  func show(_ stage: NotchStage) {
    guard stage != model.stage else { return }
    let isNew = !isSameCard(stage, model.stage)
    hiding?.cancel()
    if stage != .hidden { place(for: stage) }
    if isNew {
      model.since = Date()
      model.leaving = nil
      model.draft = ""
    }
    model.stage = stage
    hotspot.hideFaces(islandIsOpen || stage != .hidden)
    if stage != .hidden { return orderFrontRegardless() }
    // The card shrinks back into the notch first. Then the window goes, so it costs nothing.
    hiding = Task { [weak self] in
      try? await Task.sleep(for: .milliseconds(450))
      if !Task.isCancelled { self?.orderOut(nil) }
    }
  }

  /// The arrived robot flies from its card up into the notch. Show the next stage half a second later.
  func robotLeaves() { model.leaving = Date() }

  private func isSameCard(_ a: NotchStage, _ b: NotchStage) -> Bool {
    switch (a, b) {
    case (.arrival(let a), .arrival(let b)), (.news(let a), .news(let b)): a.id == b.id
    case (.question(let a), .question(let b)): a.text == b.text && a.robot?.id == b.robot?.id
    default: a == b
    }
  }

  // ---- the home ----

  private func notchClicked() {
    if let task = model.macTask { task.stop(); return }
    if let draft = model.dictation { draft.cancel(); return }
    // A click on a home that opened by pointing keeps it open. Another click closes it.
    if homeIsOpen, !pinned { return pin() }
    homeIsOpen ? closeHome() : openHome()
  }

  func openHome(selecting id: String? = nil, pinned: Bool = true) {
    if let id {
      model.selected = id
      model.allClosed = false
    }
    homeIsOpen = true
    onHomeChanged()
    if pinned { pin() } else { closeWhenPointerLeaves() }
  }

  /// Stay open until the user clicks outside or presses Esc.
  private func pin() {
    pinned = true
    watching?.cancel()
    if let outsideClicks { NSEvent.removeMonitor(outsideClicks) }
    outsideClicks = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
      Task { @MainActor in self?.closeHome() }
    }
  }

  private func closeWhenPointerLeaves() {
    watching?.cancel()
    watching = Task { [weak self] in
      var away = 0
      while !Task.isCancelled {
        try? await Task.sleep(for: .milliseconds(120))
        guard let self, self.homeIsOpen, !self.pinned else { return }
        let mouse = NSEvent.mouseLocation
        // Keep the dashboard open while the pointer crosses a custom gap below the camera.
        let path = self.cardFrame.union(self.hotspot.frame)
        let isNear = path.insetBy(dx: -14, dy: -14).contains(mouse)
        away = isNear ? 0 : away + 1
        // A moment's grace, so cutting a corner with the pointer doesn't close it.
        if away >= 3 { return self.closeHome() }
      }
    }
  }

  func closeHome() {
    watching?.cancel()
    if let outsideClicks { NSEvent.removeMonitor(outsideClicks) }
    outsideClicks = nil
    pinned = false
    guard homeIsOpen else { return }
    homeIsOpen = false
    model.local?.homeClosed()
    model.selected = nil
    model.openEntry = nil
    model.allClosed = false
    onHomeChanged()
  }

  override func cancelOperation(_ sender: Any?) { closeHome() }

  /// A click inside a home that opened by pointing means the user is using it, so it stays.
  override func sendEvent(_ event: NSEvent) {
    if event.type == .leftMouseDown, homeIsOpen, !pinned { pin() }
    super.sendEvent(event)
  }

  func shutDown() {
    codingApps.stop()
    closeHome()
    show(.hidden)
    orderOut(nil)
    hotspot.orderOut(nil)
  }

  // ---- where it stands ----

  /// Hangs from the top of the screen, centred on the notch. The window is bigger than the card, because
  /// a robot flies in from below it. Clicks on the see-through part go to whatever is behind.
  private func place(for stage: NotchStage) {
    guard let screen = (stage == .home ? NotchHotspot.home() : display) ?? NotchHotspot.home() else { return }
    let notch = NotchHotspot.notch(of: screen)
    model.notch = notch.rect.size
    let layout = stage == .home ? DashboardDisplay(screen: screen).placement : nil
    model.headerInset = layout?.headerInset ?? 0
    model.dashboardDrop = layout?.drop ?? 0
    let height: CGFloat =
      switch stage {
      case .home: min(screen.frame.height - model.dashboardDrop - 60, 860)
      case .arrival: 420
      default: 330
      }
    setFrame(
      CGRect(x: (layout?.centerX ?? notch.rect.midX) - Self.width / 2,
             y: screen.frame.maxY - model.dashboardDrop - height, width: Self.width, height: height),
      display: true)
  }

  /// The card itself on the screen, without the see-through part around it.
  private var cardFrame: CGRect {
    let size = model.cardSize
    return CGRect(x: frame.midX - size.width / 2, y: frame.maxY - size.height, width: size.width, height: size.height)
  }
}

// ---- the clickable spot: the notch itself, and a strip of tiny faces beside it ----

@MainActor
final class NotchHotspot: NSPanel {
  var onClick: () -> Void = {}
  /// The pointer rested on the notch for a moment.
  var onHover: () -> Void = {}
  private let heads = HeadsModel()
  /// Room on the left of the notch for up to three faces.
  private static let strip: CGFloat = 92

  init() {
    super.init(
      contentRect: CGRect(x: 0, y: 0, width: 300, height: 34), styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 5)
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    isOpaque = false
    backgroundColor = .clear
    hasShadow = false
    hidesOnDeactivate = false
    animationBehavior = .none
    // Said out loud, this also makes the see-through part over the notch take clicks.
    ignoresMouseEvents = false
    let view = HotspotView(frame: .zero)
    view.onClick = { [weak self] in self?.onClick() }
    view.onHover = { [weak self] in self?.onHover() }
    let faces = NSHostingView(rootView: Heads(model: heads))
    faces.frame = view.bounds
    faces.autoresizingMask = [.width, .height]
    view.addSubview(faces)
    contentView = view
    // A display was plugged in or rearranged.
    NotificationCenter.default.addObserver(
      forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main
    ) { [weak self] _ in
      MainActor.assumeIsolated {
        guard let self else { return }
        self.place(heads: self.heads.jobs)
      }
    }
  }

  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

  /// The display with the notch, or else the one with the menu bar. Not `NSScreen.main`, which is
  /// whichever display holds the key window and so moves with the user's clicks.
  static func home() -> NSScreen? {
    NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.screens.first
  }

  static func notch(of screen: NSScreen) -> NotchPlace {
    notchPlace(
      frame: screen.frame, safeTop: screen.safeAreaInsets.top, left: screen.auxiliaryTopLeftArea,
      right: screen.auxiliaryTopRightArea)
  }

  func hideFaces(_ hidden: Bool) {
    guard heads.hidden != hidden else { return }
    heads.hidden = hidden
    place(heads: heads.jobs)
  }

  func updateFocus(_ session: FocusSession) {
    heads.session = session
    place(heads: heads.jobs)
  }

  func updateApps(_ apps: [CodingApp]) {
    heads.apps = apps
    place(heads: heads.jobs)
  }

  /// Always there, so the home opens any time. It covers the menu bar only where there are faces.
  func place(heads jobs: [JobView]) {
    if heads.jobs != jobs { heads.jobs = jobs }
    guard let screen = Self.home() else { return orderOut(nil) }
    let notch = Self.notch(of: screen)
    var spot = notch.rect
    // Without a real notch, that spot belongs to the menu bar: only its very top edge opens the home.
    let showsApps = notch.hasNotch && !heads.hidden && jobs.isEmpty && !heads.apps.isEmpty
    if heads.showsApps != showsApps { heads.showsApps = showsApps }
    let showsJobs = !jobs.isEmpty && !heads.hidden
    let showsTimer = heads.session != .idle && !heads.hidden
    heads.notched = notch.hasNotch
    if !notch.hasNotch, !showsJobs, !showsTimer { spot = CGRect(x: spot.minX, y: spot.maxY - 4, width: spot.width, height: 4) }
    let strip = showsJobs ? Self.strip : showsApps ? CGFloat(min(3, heads.apps.count) * 22 + 14) : 0
    if showsTimer && !notch.hasNotch {
      // The external display's menu bar has no physical camera gap.
      spot = CGRect(x: spot.midX - 40, y: screen.visibleFrame.maxY - spot.height,
                    width: 80, height: spot.height)
    }
    let extra: CGFloat = showsTimer && notch.hasNotch ? 76 : 0
    let spotFrame = CGRect(x: spot.minX - strip, y: spot.minY, width: spot.width + strip + extra, height: spot.height)
    if frame != spotFrame { setFrame(spotFrame, display: true) }
    let hint = showsApps ? "Running apps: " + heads.apps.map(\.name).joined(separator: ", ") : CodingStatus.summary(jobs)
    let timerHint = showsTimer ? (heads.session == .finished ? "Focus complete" : "Focus timer controls") : ""
    contentView?.setAccessibilityLabel(["Open Mitra", timerHint, hint].filter { !$0.isEmpty }.joined(separator: ". "))
    orderFrontRegardless()
  }
}

/// Takes the click and notices a resting pointer, also while another app is in front.
private final class HotspotView: NSView {
  var onClick: () -> Void = {}
  var onHover: () -> Void = {}
  private var resting: Task<Void, Never>?

  override init(frame: NSRect) {
    super.init(frame: frame)
    setAccessibilityElement(true)
    setAccessibilityRole(.button)
    addTrackingArea(
      NSTrackingArea(rect: .zero, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self))
  }

  required init?(coder: NSCoder) { fatalError("made in code only") }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { self }
  override func mouseDown(with event: NSEvent) {
    resting?.cancel()
    onClick()
  }
  override func accessibilityPerformPress() -> Bool {
    onClick()
    return true
  }

  /// A third of a second, so passing over the notch on the way to a menu opens nothing.
  override func mouseEntered(with event: NSEvent) {
    resting?.cancel()
    resting = Task { [weak self] in
      try? await Task.sleep(for: .milliseconds(320))
      // With a mouse button down, the user is dragging something past.
      if !Task.isCancelled, NSEvent.pressedMouseButtons == 0 { self?.onHover() }
    }
  }
  override func mouseExited(with event: NSEvent) { resting?.cancel() }
}

@MainActor @Observable
private final class HeadsModel {
  var session = FocusSession.idle
  var notched = false
  var jobs: [JobView] = []
  var apps: [CodingApp] = []
  var showsApps = false
  /// The island or a card is open over this spot and shows the robots itself.
  var hidden = false
}

private struct Heads: View {
  let model: HeadsModel

  var body: some View {
    HStack(spacing: 0) {
      if model.showsApps {
        HStack(spacing: 2) {
          ForEach(model.apps.prefix(3)) { app in CodingAppIcon(app: app) }
        }
        .padding(.horizontal, 8)
        .frame(maxHeight: .infinity)
        .background(.black, in: UnevenRoundedRectangle(bottomLeadingRadius: 12, style: .continuous))
      } else if !model.jobs.isEmpty, !model.hidden {
        HStack(spacing: -5) {
          ForEach(model.jobs.prefix(3)) { job in
            // Hidden faces stand still, so they cost nothing while the island shows the robots instead.
            RobotFace(state: job.state, color: job.color, size: 18, still: model.hidden)
          }
          if model.jobs.count > 3 {
            Text("+\(model.jobs.count - 3)").font(.system(size: 10, weight: .semibold)).foregroundStyle(.white.opacity(0.8))
              .padding(.leading, 8)
          }
        }
        .padding(.horizontal, 10)
        .frame(maxHeight: .infinity)
        .background(.black, in: UnevenRoundedRectangle(bottomLeadingRadius: 12, style: .continuous))
        .frame(width: 92, alignment: .trailing)
        .opacity(model.hidden ? 0 : 1)
        .animation(.easeOut(duration: 0.2), value: model.hidden)
      }
      Spacer(minLength: 0)
      if model.session != .idle && !model.hidden {
        TimelineView(.periodic(from: Date(), by: 1)) { tick in
          FocusIndicator(session: model.session, date: tick.date)
        }
        .frame(width: 80).frame(maxHeight: .infinity)
        .background(.black, in: UnevenRoundedRectangle(bottomLeadingRadius: model.notched ? 0 : 12, bottomTrailingRadius: 12))
      }
    }
  }
}

/// Lets the first click on a window of an app that isn't in front do something.
final class FirstClickHostingView<Content: View>: NSHostingView<Content> {
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}
