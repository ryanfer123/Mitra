// The see-through window the user draws on: hold Control + Option, press and drag, and a red line
// follows. There is one per display, just below the notch window. While the keys are held it takes
// every click, so the app underneath never notices the drawing. Each finished line goes to `onMark`.

import AppKit
import MitraCore

@MainActor
final class MarkerPanel: NSPanel {
  /// A finished mark. Points are in this display's own space: 0,0 is the top left, y grows downward.
  var onMark: (_ points: [CGPoint]) -> Void = { _ in }

  /// How long a finished mark stays: solid first, then fading.
  private static let solidTime = Duration.seconds(2)
  private static let fadeTime = Duration.milliseconds(500)

  /// A finished line that is still on screen, and the task that will fade and remove it.
  private struct Mark {
    let line: CAShapeLayer
    let removal: Task<Void, Never>
  }

  /// True from show() until finish() or discard().
  private var isOpen = false
  /// True from a press on this window until its release, even if the keys went up in between.
  private var isButtonDown = false
  /// The line being drawn. `line` stays nil until the stroke is long enough to be a mark, so a
  /// plain click never shows a dot.
  private var stroke: Stroke?
  private var line: CAShapeLayer?
  private var marks: [Mark] = []
  private var buttonWatch: Task<Void, Never>?

  /// Holds all the lines.
  private let canvas = CALayer()

  init(screen: NSScreen) {
    super.init(
      contentRect: screen.frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    // One below NotchPanel, so the glow stays on top of the drawing.
    level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 2)
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    isOpaque = false
    backgroundColor = .clear
    hasShadow = false
    hidesOnDeactivate = false
    animationBehavior = .none
    // Swift already frees the window. Without this, close() would free it a second time and crash.
    isReleasedWhenClosed = false

    let view = NSView(frame: CGRect(origin: .zero, size: screen.frame.size))
    view.layer = CALayer()  // setting the layer before wantsLayer tells AppKit the layer is ours to manage
    view.wantsLayer = true
    // Layers normally count y upward. Flipping the canvas lets lines use the same top-left points
    // that onMark reports. It must be a layer inside the view's own one, because AppKit switches
    // the flip off again on a view's own layer, and every line would be drawn upside down.
    canvas.isGeometryFlipped = true
    canvas.frame = view.bounds
    canvas.contentsScale = screen.backingScaleFactor
    view.layer?.addSublayer(canvas)
    contentView = view
  }

  /// Typing must keep going to the app the user is in.
  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }

  /// macOS normally pushes windows below the menu bar. This one covers the whole display.
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

  // MARK: - Opening and closing

  /// The keys went down: start clean and catch the mouse.
  func show() {
    clear()
    buttonWatch?.cancel()
    buttonWatch = nil
    isOpen = true
    // Saying false explicitly matters: by default, clicks fall through a window's see-through parts.
    ignoresMouseEvents = false
    orderFrontRegardless()
  }

  /// The keys went up: end any open mark now. Finished marks keep fading, then the window hides.
  func finish() {
    guard isOpen else { return }
    isOpen = false
    let points = endStroke()
    closeWhenPossible()
    // Always last, so the receiver may safely call show() or discard() from inside onMark.
    if let points { onMark(points) }
  }

  /// Throw everything away at once, without calling onMark.
  func discard() {
    isOpen = false
    clear()
    closeWhenPossible()
  }

  /// Steps aside once the keys are up. Two things can delay it:
  ///   - the button is still down: keep catching the mouse, or the app below would get half a drag
  ///   - marks are still fading: stay visible, but let clicks through
  private func closeWhenPossible() {
    guard !isOpen else { return }
    if isButtonDown {
      watchButton()
      return
    }
    buttonWatch?.cancel()
    buttonWatch = nil
    ignoresMouseEvents = true
    if marks.isEmpty { orderOut(nil) }
  }

  /// A safety net: if the release event never arrives, the window would block every click forever.
  /// So ask macOS every 0.1 seconds whether the button is really still down.
  private func watchButton() {
    guard buttonWatch == nil else { return }
    // `weak self`: the waiting task doesn't keep the panel alive.
    buttonWatch = Task { [weak self] in
      while true {
        try? await Task.sleep(for: .milliseconds(100))
        if Task.isCancelled || self == nil { return }
        if NSEvent.pressedMouseButtons == 0 { break }
      }
      self?.isButtonDown = false
      self?.closeWhenPossible()
    }
  }

  // MARK: - The mouse

  /// Every event for this window arrives here first. With Control held, macOS may call a normal
  /// press a right-click, so both buttons draw. Mouse events never go on to `super`, so no menu opens.
  override func sendEvent(_ event: NSEvent) {
    switch event.type {
    case .leftMouseDown, .rightMouseDown: press(at: point(of: event))
    case .leftMouseDragged, .rightMouseDragged: extendStroke(to: point(of: event))
    case .leftMouseUp, .rightMouseUp: release(at: point(of: event))
    case .otherMouseDown, .otherMouseDragged, .otherMouseUp, .mouseMoved, .scrollWheel: break
    default: super.sendEvent(event)
    }
  }

  /// AppKit measures from the bottom left. Marks are measured from the top left.
  private func point(of event: NSEvent) -> CGPoint {
    CGPoint(x: event.locationInWindow.x, y: frame.height - event.locationInWindow.y)
  }

  private func press(at point: CGPoint) {
    isButtonDown = true
    guard isOpen else { return }
    // Normally nil. If a release got lost, the old line ends here instead of joining the new one.
    let lostPoints = endStroke()
    stroke = Stroke()
    stroke?.add(point)
    if let lostPoints { onMark(lostPoints) }
  }

  private func release(at point: CGPoint) {
    extendStroke(to: point)
    isButtonDown = false
    let points = endStroke()
    closeWhenPossible()
    if let points { onMark(points) }
  }

  // MARK: - The line

  /// Does nothing when no stroke is open, for example when the keys went up during the drag.
  private func extendStroke(to point: CGPoint) {
    stroke?.add(point)
    guard let stroke, line != nil || stroke.isMark else { return }
    let path = CGMutablePath()
    path.addLines(between: stroke.points)
    withoutAnimation {
      let line = self.line ?? addLine()
      line.path = path
      self.line = line
    }
  }

  private func addLine() -> CAShapeLayer {
    let red = CGColor(srgbRed: 1, green: 59 / 255, blue: 48 / 255, alpha: 1)  // #FF3B30
    let line = CAShapeLayer()
    line.frame = canvas.bounds
    line.contentsScale = canvas.contentsScale  // sharp on Retina displays
    line.strokeColor = red
    line.fillColor = nil  // otherwise a circle would be filled in
    line.lineWidth = 5
    line.lineCap = .round
    line.lineJoin = .round
    // A soft shadow in the same red, right behind the line, is the glow.
    line.shadowColor = red
    line.shadowOpacity = 0.9
    line.shadowRadius = 8
    line.shadowOffset = .zero
    canvas.addSublayer(line)
    return line
  }

  /// Ends the open stroke. Returns its points if it was a mark, or nil if it was only a click.
  private func endStroke() -> [CGPoint]? {
    guard let points = stroke?.points else { return nil }
    stroke = nil
    guard let line else { return nil }
    self.line = nil
    let removal = Task { [weak self] in
      try? await Task.sleep(for: Self.solidTime)
      if Task.isCancelled { return }
      self?.fade(line)
      try? await Task.sleep(for: Self.fadeTime)
      if Task.isCancelled { return }
      self?.remove(line)
    }
    marks.append(Mark(line: line, removal: removal))
    return points
  }

  /// Changing a layer's opacity animates by itself, so no timer has to draw each frame.
  private func fade(_ line: CAShapeLayer) {
    // With Reduce Motion on, the line stays solid and then simply disappears.
    if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { return }
    CATransaction.begin()
    CATransaction.setAnimationDuration(Self.fadeTime / .seconds(1))
    line.opacity = 0
    CATransaction.commit()
  }

  private func remove(_ line: CAShapeLayer) {
    withoutAnimation { line.removeFromSuperlayer() }
    marks.removeAll { $0.line === line }
    closeWhenPossible()
  }

  /// Removes every line at once, finished or not.
  private func clear() {
    stroke = nil
    withoutAnimation {
      line?.removeFromSuperlayer()
      for mark in marks {
        mark.removal.cancel()
        mark.line.removeFromSuperlayer()
      }
    }
    line = nil
    marks = []
  }

  /// Layers animate most changes by default. The line has to follow the finger without delay.
  private func withoutAnimation(_ change: () -> Void) {
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    change()
    CATransaction.commit()
  }
}
