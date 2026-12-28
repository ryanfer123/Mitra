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
    var original: String? = nil
  }
  let pid: pid_t
  let app: String
  let window: AXUIElement?
  let targets: [Target]
  private(set) var clockSelection: Bool? = nil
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
    AXUIElementSetMessagingTimeout(root,0.5)
    let namedClock = current == "Clock" ? MacPlan(goal:goal).clockTab.flatMap(ClockNavigation.init(rawValue:)) : nil
    var focused = attr(root,"AXFocusedWindow") ?? attr(root,"AXMainWindow")
    if focused == nil, namedClock != nil,
       let windows = attr(root,"AXWindows") as? [AXUIElement], windows.count == 1 {
      focused = windows.first
    }
    guard let raw = focused, CFGetTypeID(raw) == AXUIElementGetTypeID() else { return nil }
    let window = raw as! AXUIElement
    guard let bounds = frame(window), attr(window,"AXMinimized") as? Bool != true,
      attr(window,"AXSubrole") as? String == "AXStandardWindow",
      ((attr(window,"AXSheets") as? [AXUIElement]) ?? []).isEmpty else { return nil }
    if let tab = namedClock {
      // Read only navigation state on this path. No alarm or timer contents.
      let view = clockView(tab, window:window, bounds:bounds)
      let element = view.element ?? clockCommand(tab, root:root)
      let item = element.map { Target(choice:.init(.press,tab.rawValue), element:$0, frame:view.element == nil ? nil : frame($0)) }
      return Self(pid:pid,app:current,window:window,targets:item.map { [$0] } ?? [], clockSelection:view.selected)
    }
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
      case "AXStaticText","AXWebArea","AXMenu","AXMenuBar","AXImage","AXLink","AXSheet": continue
      default:
        // Containers can be unlabelled or vendor-specific. Only leaves from
        // the explicit target list above can become planner choices.
        guard attr(item,"AXSubrole") as? String != "AXSecureTextField" else { continue }
        queue.append(contentsOf:children(item).prefix(max(0,220-queue.count)))
      }
    }
    return Self(pid:pid,app:current,window:window,targets:targets)
  }

  static func children(_ item: AXUIElement) -> [AXUIElement] {
    if let values = attr(item,"AXChildren") as? [AXUIElement] { return Array(values.prefix(64)) }
    var values: CFArray?
    guard AXUIElementCopyAttributeValues(item,"AXChildren" as CFString,0,64,&values) == .success else { return [] }
    return values as? [AXUIElement] ?? []
  }

  /// Read through the toolbar's nested groups. The immediate parent may be
  /// a segmented control, and the system may omit the radio button's frame.
  private static func clockView(_ tab: ClockNavigation, window: AXUIElement, bounds: CGRect)
    -> (element: AXUIElement?, selected: Bool?) {
    var queue = [(window,false)]
    var index = 0
    var match: AXUIElement?
    var selected: Bool?
    let deadline = ContinuousClock.now + .milliseconds(500)
    while index < queue.count, ContinuousClock.now < deadline {
      let (item,inside) = queue[index]
      index += 1
      let role = attr(item,"AXRole") as? String
      if role == "AXRadioButton" || role == "AXTab" {
        guard inside, attr(item,"AXHidden") as? Bool != true,
              attr(item,"AXEnabled") as? Bool != false else { continue }
        if let rect = frame(item), !bounds.intersects(rect) { continue }
        let description = attr(item,"AXDescription") as? String
        let title = attr(item,"AXTitle") as? String
        guard tab.matchesRadio(description:description, title:title) else { continue }
        guard match == nil else { return (nil,nil) }
        match = item
        selected = ClockNavigation.selected(attr(item,"AXValue")) ?? ClockNavigation.selected(attr(item,"AXSelected"))
        continue
      }
      if ["AXStaticText","AXTextField","AXTextArea","AXWebArea","AXSheet","AXList","AXTable"].contains(role) { continue }
      let toolbar = inside || role == "AXToolbar" || role == "AXTabGroup" || role == "AXRadioGroup"
      queue.append(contentsOf:children(item).prefix(max(0,128-queue.count)).map { ($0,toolbar) })
    }
    return (match,selected)
  }

  /// Clock's View menu is a native alternative when the toolbar is collapsed.
  /// Never send menu contents or arbitrary item identifiers to the planner.
  private static func clockCommand(_ tab: ClockNavigation, root: AXUIElement) -> AXUIElement? {
    guard let raw = attr(root,"AXMenuBar"), CFGetTypeID(raw) == AXUIElementGetTypeID(),
          let view = children(raw as! AXUIElement).first(where: {
            attr($0,"AXIdentifier") as? String == "com.apple.menu.view"
          }), let menu = children(view).first, attr(menu,"AXRole") as? String == "AXMenu" else { return nil }
    return children(menu).first {
      attr($0,"AXRole") as? String == "AXMenuItem" &&
      attr($0,"AXIdentifier") as? String == tab.command && attr($0,"AXEnabled") as? Bool != false
    }
  }

  static func systemApp(_ url: URL?) -> Bool {
    url?.resolvingSymlinksInPath().path.hasPrefix("/System/Applications/") == true
  }

  static func attr(_ item: AXUIElement, _ key: String) -> CFTypeRef? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(item,key as CFString,&value) == .success else { return nil }
    return value
  }

  static func frame(_ item: AXUIElement) -> CGRect? {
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
    var original:String?
    if input {
      guard (subrole == nil || subrole == "AXSearchField" || subrole == "AXStandardTextField"),
            attr(item,"AXProtectedContent") as? Bool != true else { return nil }
      var settable = DarwinBoolean(false)
      guard AXUIElementIsAttributeSettable(item,"AXValue" as CFString,&settable) == .success,
        settable.boolValue, let value = attr(item,"AXValue") as? String else { return nil }
      let search = role == "AXTextField" && subrole == "AXSearchField"
      guard value.isEmpty || search else { return nil }
      original = value
      label = search ? (value.isEmpty ? "Search" : "Existing search") : "Empty text field"
    } else {
      guard subrole == nil || subrole == "AXTabButton" else { return nil }
      let names = ["AXTitle","AXDescription","AXHelp"].compactMap { attr(item,$0) as? String }.filter { !$0.isEmpty }
      guard names.allSatisfy(MacPlan.safe) else { return nil }
      // Prefer an explanation over a glyph. Never infer what an unlabeled
      // button does from its coordinates or its position among the choices.
      if let name = names.first(where:{ $0.contains(where: { $0.isLetter || $0.isNumber }) }) {
        label = name
      } else {
        var action:CFString?
        _ = AXUIElementCopyActionDescription(item,kAXPressAction as CFString,&action)
        guard let hint = action as String?, !["press","click","select","press button"].contains(hint.lowercased()),
              MacPlan.safe(hint) else {
          guard let symbol = names.first, ["+","−","×","÷","=","%",".","±","-"].contains(symbol) else { return nil }
          return .init(choice:.init(.press,symbol),element:item,frame:rect,original:nil)
        }
        label = hint
      }
    }
    guard MacPlan.safe(label) else { return nil }
    return .init(choice:.init(input ? .type : .press,label),element:item,frame:rect,original:original)
  }

  func perform(_ index: Int, step: MacPlan.Step, goal: String, blocked: ()->Set<String>) async -> Bool {
    guard targets.indices.contains(index), targets[index].choice == step.choice,
      let fresh = Self.snapshot(goal:goal,blocked:blocked()), fresh.pid == pid, fresh.app == app,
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
        if NSWorkspace.shared.frontmostApplication?.processIdentifier == launched.processIdentifier {
          let root = AXUIElementCreateApplication(launched.processIdentifier)
          if let raw = Self.attr(root, "AXMainWindow"), CFGetTypeID(raw) == AXUIElementGetTypeID(),
             let rect = Self.frame(raw as! AXUIElement) {
            await MitraPointer.shared.showWindow(rect)
          }
          return !Task.isCancelled && NSWorkspace.shared.frontmostApplication?.processIdentifier == launched.processIdentifier
        }
        try? await Task.sleep(for:.milliseconds(80))
      }
      return false
    }
    guard !IsSecureEventInputEnabled(), let element = selected.element, element == targets[index].element,
          selected.frame == targets[index].frame else { return false }
    if let rect = selected.frame, fresh.clockSelection != true {
      await MitraPointer.shared.show(rect)
      // A person may move the window, edit the field or switch apps during the cue.
      guard !Task.isCancelled, !IsSecureEventInputEnabled(),
            let again = Self.snapshot(goal: goal, blocked: blocked()), again.pid == pid,
            again.window == window, again.choices == choices,
            again.targets[index].element == element, again.targets[index].frame == rect,
            NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { return false }
      if again.clockSelection == true { return true }
    }
    if let tab = MacPlan(goal:goal).clockTab {
      guard fresh.app == "Clock", step.choice == .init(.press,tab), step.text == nil else { return false }
      if fresh.clockSelection == true { return true }
      if AXUIElementPerformAction(element,"AXPress" as CFString) == .success { MitraPointer.shared.didPress(); return true }
      guard let named = ClockNavigation(rawValue:tab),
            let menu = Self.clockCommand(named,root:AXUIElementCreateApplication(pid)),
            !CFEqual(menu,element), !Task.isCancelled, !IsSecureEventInputEnabled(),
            NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { return false }
      return AXUIElementPerformAction(menu,"AXPress" as CFString) == .success
    }
    if let text = step.text {
      guard step.choice.kind == .type, let original = targets[index].original,
            (Self.attr(element,"AXValue") as? String)?.utf16.elementsEqual(original.utf16) == true,
            original.isEmpty || (step.choice.label == "Existing search" &&
              Self.attr(element,"AXSubrole") as? String == "AXSearchField") else { return false }
      let root = AXUIElementCreateApplication(pid)
      AXUIElementSetMessagingTimeout(root,0.15)
      if original.utf16.elementsEqual(text.utf16) { return true }
      return await LiveInput.type(text,into:element,root:root,replacingNativeSearch:original) {
        guard let front = NSWorkspace.shared.frontmostApplication, front.processIdentifier == pid,
              AppCatalog.permits(front.bundleIdentifier,excluding:blocked()), let window,
              let current = LiveInput.element(root,"AXFocusedWindow") else { return false }
        return CFEqual(current,window) && AXIsProcessTrusted() &&
          Self.attr(window,"AXModal") as? Bool != true &&
          (Self.attr(window,"AXSheets") as? [AXUIElement] ?? []).isEmpty
      }
    }
    guard step.choice.kind == .press, AXUIElementPerformAction(element,"AXPress" as CFString) == .success else { return false }
    MitraPointer.shared.didPress()
    return true
  }
}
