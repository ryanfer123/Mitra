import AppKit
import Carbon.HIToolbox
import MitraCore

/// Keep the native handles local. Never expose field contents, document titles, menus,
/// web views or arbitrary locations to the planner.
@MainActor
struct MacControls {
  struct Target {
    let choice: MacPlan.Choice
    let element: AXUIElement?
    let frame: CGRect?
  }
  let pid: pid_t
  let app: String
  let window: AXUIElement?
  let targets: [Target]
  var choices: [MacPlan.Choice] { targets.map(\.choice) }

  static func snapshot(goal: String, blocked: Set<String>) -> Self? {
    guard AXIsProcessTrusted(), !IsSecureEventInputEnabled(), let front = NSWorkspace.shared.frontmostApplication else { return nil }
    let pid = front.processIdentifier
    let apps = MacPlan.apps.keys.sorted().filter { name in
      guard let id = MacPlan.apps[name], MacPlan.allowed(id, excluding: blocked) != nil,
            goal.range(of:"(?i)\\b" + name + "\\b",options:.regularExpression) != nil else { return false }
      return true
    }
    let app = MacPlan.allowed(front.bundleIdentifier ?? "", excluding: blocked)
    let current = app.flatMap { apps.contains($0) && systemApp(front.bundleURL) ? $0 : nil }
    var targets = apps.filter { $0 != current }.map { Target(choice:.init(.open,$0),element:nil,frame:nil) }
    guard let current else {
      return targets.isEmpty ? nil : Self(pid:pid,app:"Other",window:nil,targets:targets)
    }
    let root = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(root,0.2)
    guard let raw = attr(root,"AXFocusedWindow"), CFGetTypeID(raw) == AXUIElementGetTypeID() else { return nil }
    let window = raw as! AXUIElement
    guard let bounds = frame(window), attr(window,"AXMinimized") as? Bool != true,
      attr(window,"AXSubrole") as? String == "AXStandardWindow",
      ((attr(window,"AXSheets") as? [AXUIElement]) ?? []).isEmpty else { return nil }
    var queue = [window]
    var index = 0
    let deadline = ContinuousClock.now + .milliseconds(650)
    while index < queue.count && index < 220 && targets.count < 65 {
      guard ContinuousClock.now < deadline else { break }
      let item = queue[index]
      index += 1
      guard let role = attr(item,"AXRole") as? String, attr(item,"AXHidden") as? Bool != true else { continue }
      switch role {
      case "AXButton", "AXRadioButton", "AXTextField", "AXTextArea":
        if let target = target(item,role:role,bounds:bounds) { targets.append(target) }
      case "AXWindow","AXGroup","AXSplitGroup","AXToolbar","AXScrollArea","AXTabGroup","AXRadioGroup":
        var children: CFArray?
        if AXUIElementCopyAttributeValues(item,"AXChildren" as CFString,0,64,&children) == .success,
           let items = children as? [AXUIElement] {
          queue.append(contentsOf:items.prefix(max(0,220-queue.count)))
        }
      default: continue
      }
    }
    return Self(pid:pid,app:current,window:window,targets:targets)
  }

  static func systemApp(_ url: URL?) -> Bool {
    url?.resolvingSymlinksInPath().path.hasPrefix("/System/Applications/") == true
  }

  private static func attr(_ item: AXUIElement, _ key: String) -> CFTypeRef? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(item,key as CFString,&value) == .success else { return nil }
    return value
  }

  private static func frame(_ item: AXUIElement) -> CGRect? {
    guard let pos = attr(item,"AXPosition"), let size = attr(item,"AXSize"),
      CFGetTypeID(pos) == AXValueGetTypeID(), CFGetTypeID(size) == AXValueGetTypeID() else { return nil }
    var p = CGPoint.zero, s = CGSize.zero
    guard AXValueGetValue(pos as! AXValue,.cgPoint,&p), AXValueGetValue(size as! AXValue,.cgSize,&s),
          s.width > 0, s.height > 0 else { return nil }
    return CGRect(origin:p,size:s)
  }

  private static func target(_ item: AXUIElement, role: String, bounds: CGRect) -> Target? {
    guard attr(item,"AXEnabled") as? Bool == true, let rect = frame(item),
      bounds.contains(CGPoint(x:rect.midX,y:rect.midY)) else { return nil }
    let subrole = attr(item,"AXSubrole") as? String
    let input = role == "AXTextField" || role == "AXTextArea"
    let label: String
    if input {
      guard (subrole == nil || subrole == "AXSearchField" || subrole == "AXStandardTextField"),
            attr(item,"AXProtectedContent") as? Bool != true else { return nil }
      var settable = DarwinBoolean(false)
      guard AXUIElementIsAttributeSettable(item,"AXValue" as CFString,&settable) == .success,
        settable.boolValue, attr(item,"AXValue") as? String == "" else { return nil }
      label = subrole == "AXSearchField" ? "Search" : "Empty text field"
    } else {
      guard subrole == nil || subrole == "AXTabButton" else { return nil }
      label = ["AXTitle","AXDescription"].lazy.compactMap { attr(item,$0) as? String }.first { !$0.isEmpty } ?? ""
    }
    guard MacPlan.safe(label) else { return nil }
    return .init(choice:.init(input ? .type : .press,label),element:item,frame:rect)
  }

  func perform(_ index: Int, step: MacPlan.Step, goal: String, blocked: Set<String>) async -> Bool {
    guard targets.indices.contains(index), targets[index].choice == step.choice,
      let fresh = Self.snapshot(goal:goal,blocked:blocked), fresh.pid == pid, fresh.app == app,
      fresh.window == window, fresh.choices == choices, !Task.isCancelled,
      NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { return false }
    let selected = fresh.targets[index]
    if step.choice.kind == .open {
      guard let id = MacPlan.apps[step.choice.label],
        let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier:id), Self.systemApp(url),
        Bundle(url:url)?.bundleIdentifier?.caseInsensitiveCompare(id) == .orderedSame else { return false }
      let config = NSWorkspace.OpenConfiguration()
      config.activates = true
      guard let launched = try? await NSWorkspace.shared.openApplication(at:url,configuration:config) else { return false }
      for _ in 0..<15 {
        guard !Task.isCancelled else { return false }
        if NSWorkspace.shared.frontmostApplication?.processIdentifier == launched.processIdentifier { return true }
        try? await Task.sleep(for:.milliseconds(80))
      }
      return false
    }
    guard !IsSecureEventInputEnabled(), let element = selected.element, element == targets[index].element,
          selected.frame == targets[index].frame else { return false }
    if let text = step.text {
      guard step.choice.kind == .type, Self.attr(element,"AXValue") as? String == "" else { return false }
      return AXUIElementSetAttributeValue(element,"AXValue" as CFString,text as CFString) == .success &&
        Self.attr(element,"AXValue") as? String == text
    }
    return step.choice.kind == .press && AXUIElementPerformAction(element,"AXPress" as CFString) == .success
  }
}
