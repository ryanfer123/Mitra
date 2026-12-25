// Small window parts that DrawingPanel and VideoPanel share.
//
// Mitra is never the active app, and macOS normally uses up the first click on such a window just
// to select it. These small classes make the first click count.

import AppKit
import WebKit

final class PanelWebView: WKWebView {
  /// Forward macOS trackpad pinch gestures as wheel events so 3D figures zoom smoothly.
  var forwardPinchZoom = false

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func magnify(with event: NSEvent) {
    guard forwardPinchZoom else {
      super.magnify(with: event)
      return
    }
    let point = convert(event.locationInWindow, from: nil)
    handlePinchZoom(magnification: Double(event.magnification), at: point)
  }

  /// Hands a pinch to the page as a wheel event over the 3D figure, at this point of the web view.
  ///
  /// `magnification` is how much the fingers spread since the last event: 0.03 means 3% bigger. The
  /// page gets it as percent with `ctrlKey` on, which is how browsers report a pinch, and turns it
  /// into a zoom with limits (panel/src/zoom.ts). Up is negative, as with every wheel event.
  func handlePinchZoom(magnification: Double, at point: CGPoint) {
    guard forwardPinchZoom else { return }
    let deltaY = -magnification * 100
    guard deltaY.isFinite, deltaY != 0 else { return }
    guard bounds.contains(point) else { return }
    let clientX = Double(point.x)
    let clientY = Double(isFlipped ? point.y : bounds.height - point.y)
    let script = """
      const target = document.elementFromPoint(x, y);
      const viewport = (target && target.closest ? target.closest('.oui3-figure-viewport') : null)
        || document.querySelector('.oui3-figure-viewport');
      if (viewport) {
        viewport.dispatchEvent(new WheelEvent('wheel', {
          clientX: x,
          clientY: y,
          deltaY: dy,
          deltaMode: 0,
          ctrlKey: true,
          bubbles: true,
          cancelable: true
        }));
      }
      """
    callAsyncJavaScript(script, arguments: ["x": clientX, "y": clientY, "dy": deltaY], in: nil, in: .page)
  }
}

final class FirstClickButton: NSButton {
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// The strip along the top that moves the window.
final class DragBar: NSView {
  var onMoved: () -> Void = {}
  var onDoubleClick: (() -> Void)?

  override func hitTest(_ point: NSPoint) -> NSView? {
    guard let hit = super.hitTest(point) else { return nil }
    return hit is NSButton ? hit : self
  }

  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

  override func mouseDown(with event: NSEvent) {
    if event.clickCount == 2, let onDoubleClick { onDoubleClick(); return }
    let before = window?.frame.origin
    window?.performDrag(with: event)  // returns when the user lets go
    if window?.frame.origin != before { onMoved() }
  }
}

extension FirstClickButton {
  /// The ✕ in the corner of a panel, with a subtle pill backing so it stays readable on any wallpaper.
  static func close(_ label: String, target: AnyObject, action: Selector) -> FirstClickButton {
    let config = NSImage.SymbolConfiguration(pointSize: 16, weight: .semibold)
    let button = FirstClickButton(
      image: NSImage(systemSymbolName: "xmark.circle.fill", accessibilityDescription: label)?
        .withSymbolConfiguration(config) ?? NSImage(),
      target: target, action: action)
    button.isBordered = false
    button.wantsLayer = true
    button.layer?.cornerRadius = 11
    button.layer?.backgroundColor = NSColor.black.withAlphaComponent(0.32).cgColor
    button.contentTintColor = .white.withAlphaComponent(0.92)
    button.toolTip = "Close"
    button.frame = CGRect(x: 6, y: 4, width: 22, height: 22)
    return button
  }
}

/// Live bottom-right resize, keeping the top-left corner under the user's control.
final class WidgetGrip: NSView {
  var onResize: () -> Void = {}
  private var initial: (CGRect, CGPoint)?
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func mouseDown(with event: NSEvent) {
    guard let window else { return }
    initial = (window.frame, window.convertPoint(toScreen: event.locationInWindow))
  }
  override func mouseDragged(with event: NSEvent) {
    guard let window, let (base, start) = initial else { return }
    let mouse = window.convertPoint(toScreen: event.locationInWindow)
    let room = window.screen?.visibleFrame ?? base
    let width = min(max(300, base.width + mouse.x - start.x), max(300, room.maxX - base.minX))
    let height = min(max(160, base.height + start.y - mouse.y), max(160, base.maxY - room.minY))
    onResize()
    window.setFrame(CGRect(x: base.minX, y: base.maxY - height, width: width, height: height), display: true)
  }
  override func mouseUp(with event: NSEvent) { initial = nil }
  override func draw(_ dirtyRect: NSRect) {
    NSColor(white: 0.10, alpha: 0.9).setFill()
    NSBezierPath(ovalIn: bounds.insetBy(dx: 1, dy: 1)).fill()
    NSColor.white.withAlphaComponent(0.85).setStroke()
    for size in [CGFloat(6), 11] {
      let path = NSBezierPath()
      path.move(to: CGPoint(x: bounds.maxX-8-size, y: 8))
      path.line(to: CGPoint(x: bounds.maxX-8, y: 8+size))
      path.lineWidth = 1.6
      path.lineCapStyle = .round
      path.stroke()
    }
  }
}
