// Puts windows in place by voice: "Chrome on the left and Notion on the right".
//
// Where it fits: ActionRunner calls arrange() for a windows action. Each app's front window is moved
// with the Accessibility API on the screen it is already on, leaving out the menu bar and Dock. An app
// that isn't open is opened first. Some apps have a smallest size; they keep it, and the answer says so.

import AppKit
import ApplicationServices
import MitraCore

@MainActor
enum WindowMover {
  static func arrange(_ moves: [WindowMove]) async -> ActionResult {
    guard AXIsProcessTrusted() else {
      return ActionResult(
        .notAllowed, "Mitra isn't allowed to move windows yet. The user can allow it in System Settings, Privacy & Security, Accessibility.")
    }
    var done: [String] = []
    var problems: [String] = []
    for move in moves.prefix(4) {
      guard let app = await runningOrOpened(move.app) else {
        problems.append("\(move.app.prefix(60)) wasn't found")
        continue
      }
      let name = app.localizedName ?? move.app
      guard let window = await frontWindow(of: app) else {
        problems.append("\(name) has no window to move")
        continue
      }
      if move.spot == .minimize {
        AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
        done.append("\(name) minimised")
        continue
      }
      guard let screen = screen(of: window), let target = frame(for: move.spot, in: screen.visibleFrame) else { continue }
      let mainHeight = NSScreen.screens.first?.frame.height ?? screen.frame.height
      let wanted = accessibilityRect(target, mainHeight: mainHeight)
      AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
      // Position, then size, then position again: a window that can't shrink yet first has to move
      // somewhere it fits.
      set(window, position: wanted.origin)
      set(window, size: wanted.size)
      set(window, position: wanted.origin)
      if let now = size(of: window), now.width > wanted.width + 2 || now.height > wanted.height + 2 {
        problems.append("\(name) can't be made that small, so it kept a larger size")
      }
      done.append("\(name) \(words(for: move.spot))")
    }
    if done.isEmpty { return ActionResult(.notFound, problems.joined(separator: ". ") + ".") }
    let extra = problems.isEmpty ? "" : " But \(problems.joined(separator: ", "))."
    return ActionResult(.done, "Moved \(done.joined(separator: ", ")).\(extra)")
  }

  private static func runningOrOpened(_ spoken: String) async -> NSRunningApplication? {
    if case .found(let app) = AppControl.findRunning(spoken) { return app }
    guard case .found(let url) = AppControl.findInstalled(spoken) else { return nil }
    _ = await AppControl.open(url)
    for _ in 0..<25 {
      if case .found(let app) = AppControl.findRunning(spoken) { return app }
      try? await Task.sleep(for: .milliseconds(200))
    }
    return nil
  }

  /// The window in front, waiting up to 5 seconds for an app that is just starting.
  private static func frontWindow(of app: NSRunningApplication) async -> AXUIElement? {
    let element = AXUIElementCreateApplication(app.processIdentifier)
    for _ in 0..<25 {
      if let window: AXUIElement = value(element, kAXFocusedWindowAttribute) { return window }
      if let window: AXUIElement = value(element, kAXMainWindowAttribute) { return window }
      if let windows: [AXUIElement] = value(element, kAXWindowsAttribute), let first = windows.first { return first }
      try? await Task.sleep(for: .milliseconds(200))
    }
    return nil
  }

  /// The screen the window is on now, by its middle. The main screen if it can't tell.
  private static func screen(of window: AXUIElement) -> NSScreen? {
    guard let origin = point(of: window), let size = size(of: window) else { return NSScreen.main }
    let mainHeight = NSScreen.screens.first?.frame.height ?? 0
    let frame = appKitRect(CGRect(origin: origin, size: size), mainHeight: mainHeight)
    let middle = CGPoint(x: frame.midX, y: frame.midY)
    return NSScreen.screens.first { $0.frame.contains(middle) } ?? NSScreen.main
  }

  private static func words(for spot: WindowSpot) -> String {
    switch spot {
    case .left: "to the left"
    case .right: "to the right"
    case .top: "to the top"
    case .bottom: "to the bottom"
    case .full: "to fill the screen"
    case .center: "to the middle"
    case .topLeft: "to the top left"
    case .topRight: "to the top right"
    case .bottomLeft: "to the bottom left"
    case .bottomRight: "to the bottom right"
    case .minimize: "minimised"
    }
  }

  // ---- the Accessibility API ----

  private static func set(_ window: AXUIElement, position: CGPoint) {
    var point = position
    if let value = AXValueCreate(.cgPoint, &point) { AXUIElementSetAttributeValue(window, kAXPositionAttribute as CFString, value) }
  }

  private static func set(_ window: AXUIElement, size: CGSize) {
    var size = size
    if let value = AXValueCreate(.cgSize, &size) { AXUIElementSetAttributeValue(window, kAXSizeAttribute as CFString, value) }
  }

  private static func point(of window: AXUIElement) -> CGPoint? {
    guard let raw: AXValue = value(window, kAXPositionAttribute) else { return nil }
    var point = CGPoint.zero
    return AXValueGetValue(raw, .cgPoint, &point) ? point : nil
  }

  private static func size(of window: AXUIElement) -> CGSize? {
    guard let raw: AXValue = value(window, kAXSizeAttribute) else { return nil }
    var size = CGSize.zero
    return AXValueGetValue(raw, .cgSize, &size) ? size : nil
  }

  private static func value<T>(_ element: AXUIElement, _ name: String) -> T? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success, let value else { return nil }
    if T.self == AXUIElement.self {
      guard CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
      return (value as! T)
    }
    if T.self == AXValue.self {
      guard CFGetTypeID(value) == AXValueGetTypeID() else { return nil }
      return (value as! T)
    }
    return value as? T
  }
}
