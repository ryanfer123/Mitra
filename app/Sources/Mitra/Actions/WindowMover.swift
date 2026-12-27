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
  /// Capture both original frames before touching either window. A failed
  /// split must not leave one app covering the other or start the timer.
  static func arrangePair(_ urls: [URL], hiddenApps: () -> Set<String>) async -> ActionResult {
    guard AXIsProcessTrusted() else { return ActionResult(.notAllowed, "Allow Accessibility for Mitra to move windows.") }
    guard urls.count == 2, let screen = NSScreen.main else { return ActionResult(.failed, "Choose two apps.") }
    let area = accessibilityRect(screen.visibleFrame, mainHeight: NSScreen.screens.first?.frame.height ?? screen.frame.height)
    guard var targets = workspaceFrames(in: area) else { return ActionResult(.failed, "Couldn’t measure the screen.") }

    var windows: [AXUIElement] = []
    var originals: [CGRect] = []
    var minimized: [Bool] = []
    var names: [String] = []
    for url in urls {
      guard !Task.isCancelled else { return ActionResult(.refused) }
      guard AppCatalog.permits(Bundle(url:url)?.bundleIdentifier, excluding:hiddenApps()),
            let app = try? await NSWorkspace.shared.openApplication(at: url, configuration: .init()),
            app.bundleURL?.resolvingSymlinksInPath().path == url.resolvingSymlinksInPath().path,
            let window = await frontWindow(of: app,hiddenApps:hiddenApps), let rect = bounds(window),
            let hidden: Bool = value(window, kAXMinimizedAttribute) else {
        return ActionResult(.failed, "Couldn’t access a window for \(url.deletingPathExtension().lastPathComponent).")
      }
      windows.append(window)
      originals.append(rect)
      minimized.append(hidden)
      names.append(app.localizedName ?? url.deletingPathExtension().lastPathComponent)
    }
    guard !Task.isCancelled else { return ActionResult(.refused) }
    guard urls.allSatisfy({ AppCatalog.permits(Bundle(url:$0)?.bundleIdentifier, excluding:hiddenApps()) }) else {
      return ActionResult(.refused)
    }
    func allowed() -> Bool {
      !Task.isCancelled && urls.allSatisfy { AppCatalog.permits(Bundle(url:$0)?.bundleIdentifier,excluding:hiddenApps()) }
    }
    var placed = false
    defer {
      if !placed {
        for i in windows.indices where AppCatalog.permits(Bundle(url:urls[i])?.bundleIdentifier,excluding:hiddenApps()) {
          apply(originals[i], to: windows[i])
          if minimized[i] { AXUIElementSetAttributeValue(windows[i], kAXMinimizedAttribute as CFString, kCFBooleanTrue) }
        }
      }
    }
    for window in windows {
      AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
    }
    for pass in 0..<2 {
      for attempt in 0..<5 {
        guard allowed() else { return ActionResult(.refused) }
        if attempt == 0 || attempt == 3 {
          for i in windows.indices { apply(targets[i], to: windows[i]) }
        }
        try? await Task.sleep(for: .milliseconds(85))
        guard allowed() else { return ActionResult(.refused) }
        let frames = windows.compactMap { bounds($0) }
        guard frames.count == 2 else { continue }
        if frames[0].maxX <= frames[1].minX + 1 && windows.indices.allSatisfy({ i in
          let hidden: Bool? = value(windows[i], kAXMinimizedAttribute)
          return hidden == false && windowFits(frames[i], target: targets[i])
        }) {
          // Show the real title areas only after both frames have settled,
          // including any adjustment for an app's minimum window size.
          for rect in frames {
            await MitraPointer.shared.showWindow(rect)
            guard allowed() else { return ActionResult(.refused) }
          }
          guard windows.indices.allSatisfy({ i in
            let hidden: Bool? = value(windows[i], kAXMinimizedAttribute)
            return hidden == false && bounds(windows[i]) == frames[i]
          }) else {
            // Respect a manual move during the indication instead of fighting it.
            placed = true
            return ActionResult(.failed, "The windows changed during placement.")
          }
          placed = true
          return ActionResult(.done, "Moved \(names[0]) to the left, \(names[1]) to the right.")
        }
      }
      guard pass == 0, let adjusted = workspaceFrames(in: area, measured: windows.compactMap({ size(of: $0) })),
            adjusted != targets else { break }
      targets = adjusted
    }
    return ActionResult(.failed, "\(names[0]) and \(names[1]) couldn’t fit side by side on this display.")
  }

  private static func bounds(_ window: AXUIElement) -> CGRect? {
    guard let point = point(of: window), let size = size(of: window) else { return nil }
    return CGRect(origin: point, size: size)
  }

  private static func apply(_ rect: CGRect, to window: AXUIElement) {
    set(window, position: rect.origin)
    set(window, size: rect.size)
    set(window, position: rect.origin)
  }

  static func arrange(_ moves: [WindowMove], hiddenApps: () -> Set<String>) async -> ActionResult {
    guard AXIsProcessTrusted() else {
      return ActionResult(
        .notAllowed, "Mitra isn't allowed to move windows yet. The user can allow it in System Settings, Privacy & Security, Accessibility.")
    }
    var done: [String] = []
    var problems: [String] = []
    for move in moves.prefix(4) {
      guard !Task.isCancelled else { return ActionResult(.refused) }
      guard let app = await runningOrOpened(move.app, hiddenApps:hiddenApps) else {
        problems.append("\(move.app.prefix(60)) wasn't found")
        continue
      }
      guard AppCatalog.permits(app.bundleIdentifier, excluding:hiddenApps()) else { return ActionResult(.refused) }
      let name = app.localizedName ?? move.app
      guard let window = await frontWindow(of: app,hiddenApps:hiddenApps) else {
        problems.append("\(name) has no window to move")
        continue
      }
      guard !Task.isCancelled, !app.isTerminated, AppCatalog.permits(app.bundleIdentifier,excluding:hiddenApps()) else { return ActionResult(.refused) }
      if move.spot == .minimize {
        AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanTrue)
        if let minimized: Bool = value(window, kAXMinimizedAttribute), minimized {
          done.append("\(name) minimised")
        } else { problems.append("Couldn’t minimize \(name)") }
        continue
      }
      guard let screen = screen(of: window),
            let target = frame(for: move.spot, in: screen.visibleFrame) else {
        problems.append("Couldn’t find a display for \(name)"); continue
      }
      let mainHeight = NSScreen.screens.first?.frame.height ?? screen.frame.height
      let wanted = accessibilityRect(target, mainHeight: mainHeight)
      AXUIElementSetAttributeValue(window, kAXMinimizedAttribute as CFString, kCFBooleanFalse)
      var verified = false
      for attempt in 0..<5 {
        guard !Task.isCancelled, !app.isTerminated, AppCatalog.permits(app.bundleIdentifier,excluding:hiddenApps()) else { return ActionResult(.refused) }
        if attempt == 0 || attempt == 3 {
          apply(wanted, to: window)
        }
        try? await Task.sleep(for: .milliseconds(85))
        guard !Task.isCancelled, !app.isTerminated, AppCatalog.permits(app.bundleIdentifier,excluding:hiddenApps()) else { return ActionResult(.refused) }
        if let point = point(of: window), let size = size(of: window),
           let minimized: Bool = value(window, kAXMinimizedAttribute), !minimized,
           windowFits(CGRect(origin: point, size: size), target: wanted) {
          verified = true; break
        }
      }
      guard verified else {
        problems.append("\(name) didn’t fit the requested area"); continue
      }
      if let rect = bounds(window) { await MitraPointer.shared.showWindow(rect) }
      done.append("\(name) \(words(for: move.spot))")
    }
    let moved = done.isEmpty ? "" : "Moved " + done.joined(separator: ", ") + "."
    if problems.isEmpty { return ActionResult(.done, moved) }
    return ActionResult(.failed, ([moved] + problems).filter { !$0.isEmpty }.joined(separator: " "))
  }

  private static func runningOrOpened(_ spoken: String, hiddenApps: () -> Set<String>) async -> NSRunningApplication? {
    if case .found(let app) = AppControl.findRunning(spoken) { return app }
    guard case .found(let url) = AppControl.findInstalled(spoken, in:await AppControl.installed()) else { return nil }
    guard await AppControl.open(url, hidden:hiddenApps).status == .done else { return nil }
    for _ in 0..<25 {
      if Task.isCancelled { return nil }
      if case .found(let app) = AppControl.findRunning(spoken) { return app }
      try? await Task.sleep(for: .milliseconds(200))
    }
    return nil
  }

  /// The window in front, waiting up to 5 seconds for an app that is just starting.
  private static func frontWindow(of app: NSRunningApplication,hiddenApps:()->Set<String>) async -> AXUIElement? {
    let element = AXUIElementCreateApplication(app.processIdentifier)
    for _ in 0..<25 {
      if Task.isCancelled || app.isTerminated || !AppCatalog.permits(app.bundleIdentifier,excluding:hiddenApps()) { return nil }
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
