import AppKit
import SwiftUI
import MitraCore

/// A visual cue only. It cannot receive input or move the user's own mouse.
@MainActor final class MitraPointer: NSPanel {
  static let shared = MitraPointer()
  private var hideTask: Task<Void, Never>?
  private var ticket = UUID()

  private init() {
    super.init(contentRect: CGRect(origin: .zero, size: CursorPlacement.size),
               styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    isOpaque = false
    backgroundColor = .clear
    hasShadow = false
    ignoresMouseEvents = true
    hidesOnDeactivate = false
    animationBehavior = .none
    isReleasedWhenClosed = false
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
    level = NSWindow.Level(rawValue: NSWindow.Level.popUpMenu.rawValue + 1)
  }
  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

  /// Brief downstroke at the tip, only after an acknowledged action.
  func didPress() {
    guard isVisible, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion,
          let layer = contentView?.layer else { return }
    let motion = CAKeyframeAnimation(keyPath:"transform.scale")
    motion.values = [1.0,0.88,1.0]
    motion.duration = 0.18
    layer.add(motion,forKey:"press")
  }

  func hide() {
    ticket = UUID()
    hideTask?.cancel()
    hideTask = nil
    orderOut(nil)
  }

  func showWindow(_ window: CGRect) async {
    // Aim at the title area, away from the close and minimize controls.
    let bar = CGRect(x: window.minX, y: window.minY, width: window.width, height: min(44, window.height))
    await show(bar)
  }

  func show(_ rect: CGRect) async {
    guard !Task.isCancelled, let primary = NSScreen.screens.first else { return }
    let target = appKitRect(rect, mainHeight: primary.frame.height)
    guard let screen = NSScreen.screens.first(where: { $0.frame.contains(CGPoint(x:target.midX,y:target.midY)) }),
          let place = CursorPlacement(control: target, display: screen.frame) else { return }
    hideTask?.cancel()
    let id = UUID()
    ticket = id
    let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    let view = NSHostingView(rootView: PointerMark(left:place.left, above:place.above))
    view.wantsLayer = true
    view.setAccessibilityElement(false)
    contentView = view
    // The first movement starts just below the camera. Subsequent movements
    // continue from the last on-screen position, even in a different app.
    let origin = CGPoint(x: screen.frame.midX, y: screen.visibleFrame.maxY - 74)
    let start = isVisible && screen.frame.contains(frame) ? frame.origin : origin
    setFrame(CGRect(origin: reduce ? place.frame.origin : start, size: CursorPlacement.size), display:true)
    orderFrontRegardless()
    if !reduce {
      let began = ProcessInfo.processInfo.systemUptime
      let distance = hypot(start.x - place.frame.minX, start.y - place.frame.minY)
      let duration = CursorPlacement.travelTime(distance:distance)
      while ticket == id && !Task.isCancelled {
        let elapsed = ProcessInfo.processInfo.systemUptime - began
        setFrameOrigin(place.origin(from: start, progress: elapsed / duration))
        if elapsed >= duration { break }
        try? await Task.sleep(for: .milliseconds(16))
      }
    }
    guard ticket == id else { return }
    guard !Task.isCancelled else { hide(); return }
    hideTask = Task { [weak self] in
      try? await Task.sleep(for:.milliseconds(1100))
      guard !Task.isCancelled, self?.ticket == id else { return }
      self?.hide()
    }
    try? await Task.sleep(for: .milliseconds(130))
    if Task.isCancelled && ticket == id { hide() }
  }
}

struct PointerMark: View {
  var left = false
  var above = false
  var body: some View {
    ZStack(alignment: .topLeading) {
      Path { path in
        path.move(to: CGPoint(x: 2, y: 2))
        path.addLine(to: CGPoint(x: 10, y: 25))
        path.addLine(to: CGPoint(x: 14, y: 14))
        path.addLine(to: CGPoint(x: 25, y: 10))
        path.closeSubpath()
      }
      .fill(Color(red:0.16,green:0.31,blue:0.87))
      .stroke(Color.white, style: StrokeStyle(lineWidth: 2, lineJoin: .round))
      Text("Mitra").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
        .padding(.horizontal, 9).frame(height: 21)
        .background(Color(red:0.16,green:0.31,blue:0.87), in: Capsule())
        .scaleEffect(x: left ? -1 : 1, y: above ? -1 : 1)
        .offset(x: 17, y: 19)
    }
    .frame(width: CursorPlacement.size.width, height: CursorPlacement.size.height)
    .scaleEffect(x: left ? -1 : 1, y: above ? -1 : 1)
    .accessibilityHidden(true).allowsHitTesting(false)
  }
}
