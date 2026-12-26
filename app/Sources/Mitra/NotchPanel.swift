// The see-through window around the notch, with room for the island and its halo (GlowView). It sits above the menu bar and full-screen apps, never
// takes clicks or typing, and is completely hidden while nothing is happening.

import AppKit
import MitraCore
import Observation
import SwiftUI

/// Where the glow is drawn, shared with GlowView.
@MainActor @Observable
final class NotchLayout {
  var size = CGSize(width: 180, height: 32)
  var hasNotch = true
  var isShowing = false
}

@MainActor
final class NotchPanel: NSPanel {
  /// Space around the notch for the glow and the message.
  static let sideRoom: CGFloat = 160
  static let bottomRoom: CGFloat = 130

  private let controller: AppController
  private let layout = NotchLayout()
  private var hiding: Task<Void, Never>?
  /// "✕ Clear" under the notch while widgets or pen marks are on screen.
  private let focus: FocusPanel
  private let clearPill: ClearPill
  /// "Step 2 · Stop" under the notch while a walkthrough is on.
  private let walkPill: WalkPill
  /// The notch of the display in use, in screen coordinates.
  private var notchRect: CGRect = .zero

  init(controller: AppController) {
    self.controller = controller
    focus = FocusPanel(timer: controller.focusTimer)
    clearPill = ClearPill(clear: { [weak controller] in controller?.clearScreen() })
    walkPill = WalkPill(stop: { [weak controller] in controller?.stopWalk(.button) })
    super.init(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 3)
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    isOpaque = false
    backgroundColor = .clear
    hasShadow = false
    ignoresMouseEvents = true
    hidesOnDeactivate = false
    // macOS would otherwise zoom the window in and out, pulling the glow away from the notch.
    animationBehavior = .none
    contentView = NSHostingView(rootView: GlowView(controller: controller, layout: layout))
    controller.onTurnStarted = { [weak self] in self?.moveToCurrentDisplay() }
    moveToCurrentDisplay()
    watch()
    NotificationCenter.default.addObserver(self, selector: #selector(displaysChanged),
      name:NSApplication.didChangeScreenParametersNotification, object:nil)
  }

  @objc private func displaysChanged() {
    moveToCurrentDisplay()
    controller.focusTimer.apply(nil)
    refresh()
  }

  /// macOS normally pushes windows below the menu bar. This one belongs on top of it.
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

  private func moveToCurrentDisplay() {
    let mouse = NSEvent.mouseLocation
    guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main
    else { return }
    let place = notchPlace(
      frame: screen.frame, safeTop: screen.safeAreaInsets.top,
      left: screen.auxiliaryTopLeftArea, right: screen.auxiliaryTopRightArea)
    layout.size = place.rect.size
    layout.hasNotch = place.hasNotch
    notchRect = place.rect
    controller.islandMoved(to: screen)
    setFrame(
      CGRect(
        x: place.rect.minX - Self.sideRoom, y: place.rect.minY - Self.bottomRoom,
        width: place.rect.width + Self.sideRoom * 2, height: place.rect.height + Self.bottomRoom),
      display: true)
  }

  /// Runs `refresh` now and again each time the state or message changes. Observation reports only
  /// the next change, so it has to be asked again every time.
  private func watch() {
    withObservationTracking {
      _ = controller.islandState
      _ = controller.message
      _ = controller.waitingRobot
      _ = controller.busyRobots
      _ = controller.canClear
      _ = controller.dictating
      _ = controller.operatingMac
      _ = controller.focusTimer.session
      _ = controller.stage
      _ = controller.walk
    } onChange: { [weak self] in
      DispatchQueue.main.async { self?.watch() }
    }
    refresh()
  }

  private func refresh() {
    hiding?.cancel()
    focus.refresh(place: notchRect, visible: !controller.operatingMac && !controller.dictating && controller.stage == .hidden &&
      controller.islandState == .idle && controller.message == nil && controller.waitingRobot == nil &&
      controller.walk == nil && (layout.hasNotch || !controller.canClear), hasNotch: layout.hasNotch)
    if controller.dictating || controller.operatingMac {
      controller.islandOpened(true)
      clearPill.hide()
      walkPill.hide()
      layout.isShowing = false
      orderOut(nil)
      return
    }
    let quiet = controller.islandState == .idle && controller.message == nil && controller.waitingRobot == nil
    let open = !quiet || !controller.busyRobots.isEmpty
    controller.islandOpened(open)
    // A walkthrough's pill stays the whole way, under the island when it is open, so the user always
    // sees the step and the Stop. Its Stop also clears the circles, so the Clear pill steps aside.
    // Only a card hanging from the notch covers that spot: then the pill waits, and Esc still stops.
    if let walk = controller.walk, controller.stage == .hidden {
      clearPill.hide()
      walkPill.show(step: walk.step, below: notchRect, gap: quiet ? (controller.busyRobots.isEmpty ? 8 : 12) : 40)
    } else {
      walkPill.hide()
    }
    // The pill sits under the island only while it has no text row, so the two never overlap.
    if controller.walk == nil && quiet && controller.canClear && controller.stage == .hidden {
      clearPill.show(below: notchRect, gap: controller.busyRobots.isEmpty ? 8 : 12)
    } else {
      clearPill.hide()
    }
    if open {
      layout.isShowing = true
      orderFrontRegardless()
      return
    }
    // Leave time for the glow to fade, then hide the window so it costs nothing.
    hiding = Task { [weak self] in
      try? await Task.sleep(for: .milliseconds(700))
      guard !Task.isCancelled else { return }
      self?.layout.isShowing = false
      self?.orderOut(nil)
    }
  }
}

/// A small black pill under the notch that wipes every widget and pen mark off the screen. It takes
/// a click without making Mitra the active app, so the user's typing stays where it was.
@MainActor
private final class ClearPill: NSPanel {
  private static let size = CGSize(width: 84, height: 26)

  init(clear: @escaping @MainActor () -> Void) {
    super.init(
      contentRect: CGRect(origin: .zero, size: Self.size), styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 2)
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    isOpaque = false
    backgroundColor = .clear
    hasShadow = false
    hidesOnDeactivate = false
    isReleasedWhenClosed = false
    animationBehavior = .none
    title = "Clear"  // for VoiceOver; it isn't shown
    contentView = FirstClickHostingView(rootView: ClearPillView(clear: clear))
  }

  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

  func show(below notch: CGRect, gap: CGFloat) {
    guard notch.width > 0 else { return }
    setFrame(
      CGRect(
        x: notch.midX - Self.size.width / 2, y: notch.minY - gap - Self.size.height,
        width: Self.size.width, height: Self.size.height),
      display: true)
    guard !isVisible else { return }
    alphaValue = 0
    orderFrontRegardless()
    NSAnimationContext.runAnimationGroup { context in
      context.duration = 0.22
      animator().alphaValue = 1
    }
  }

  func hide() {
    guard isVisible else { return }
    NSAnimationContext.runAnimationGroup { context in
      context.duration = 0.18
      animator().alphaValue = 0
    } completionHandler: { [weak self] in
      Task { @MainActor in
        guard let self, self.alphaValue == 0 else { return }
        self.orderOut(nil)
      }
    }
  }
}

/// Internal, not private, only so Snapshots.swift can draw it.
struct ClearPillView: View {
  let clear: @MainActor () -> Void
  @State private var hovering = false

  var body: some View {
    Button(action: clear) {
      HStack(spacing: 5) {
        Image(systemName: "xmark").font(.system(size: 9, weight: .bold))
        Text("Clear").font(.system(size: 12, weight: .semibold))
      }
      .foregroundStyle(.white.opacity(hovering ? 1 : 0.82))
      .frame(maxWidth: .infinity, maxHeight: .infinity)
      .background(.black, in: Capsule())
      .overlay(Capsule().strokeBorder(.white.opacity(hovering ? 0.22 : 0.12), lineWidth: 1))
      .contentShape(Capsule())
    }
    .buttonStyle(.plain)
    .onHover { hovering = $0 }
    .animation(.easeOut(duration: 0.15), value: hovering)
    .accessibilityLabel("Clear the screen")
  }
}
