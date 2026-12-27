import AppKit
import Carbon.HIToolbox
import MitraCore

/// Called only after reviewing the resolved app and the exact navigation label.
@MainActor enum NamedControlTarget {
  private struct Target {
    let item: AXUIElement
    let frame: CGRect?
    let selected: Bool?
  }

  static func select(_ request: NamedControl, in url: URL, hidden: () -> Set<String>) async -> String? {
    let stopped = "The app or control changed. Selection stopped."
    guard let bundle = Bundle(url:url)?.bundleIdentifier, NamedControl.permits(bundleID:bundle),
          AppCatalog.permits(bundle, excluding:hidden()), !AppSurface.browser(url),
          !Task.isCancelled, !IsSecureEventInputEnabled(), AXIsProcessTrusted() else {
      return "This app is unavailable for navigation."
    }
    guard let app = try? await NSWorkspace.shared.openApplication(at:url, configuration:.init()),
          app.bundleIdentifier == bundle,
          app.bundleURL?.resolvingSymlinksInPath().path == url.resolvingSymlinksInPath().path else { return stopped }
    await AppSurface.reveal(app,hidden:hidden,menu:false)
    let root = AXUIElementCreateApplication(app.processIdentifier)
    AXUIElementSetMessagingTimeout(root, 0.15)
    func ready() -> Bool {
      AppSurface.current(app,hidden) && !app.isHidden && AXIsProcessTrusted() && !IsSecureEventInputEnabled()
    }
    func currentWindow() -> AXUIElement? {
      guard ready(), let window = LiveInput.element(root,"AXFocusedWindow"),
            MacControls.attr(window,"AXSubrole") as? String == "AXStandardWindow",
            MacControls.attr(window,"AXMinimized") as? Bool != true,
            MacControls.attr(window,"AXModal") as? Bool != true,
            (MacControls.attr(window,"AXSheets") as? [AXUIElement] ?? []).isEmpty else { return nil }
      return window
    }
    let started = ContinuousClock.now
    let deadline = started + .seconds(3)
    var reason = "window_unavailable"
    var original: AXUIElement?
    while ContinuousClock.now < deadline {
      guard !Task.isCancelled, !app.isTerminated, !IsSecureEventInputEnabled(),
            AppCatalog.permits(bundle,excluding:hidden()) else { return stopped }
      if let window = currentWindow() {
        if let original, !CFEqual(original,window) { return stopped }
        original = window
        if let target = locate(request,window:window,pid:app.processIdentifier,diagnose:{ reason = $0 }) {
          if let frame = target.frame { await MitraPointer.shared.show(frame) }
          guard let fresh = currentWindow(), CFEqual(window,fresh),
                let match = locate(request,window:fresh,pid:app.processIdentifier),
                CFEqual(match.item,target.item), match.frame == target.frame,
                let final = currentWindow(), CFEqual(window,final), ready() else { return stopped }
          if match.selected == true { return nil }
          guard AXUIElementPerformAction(match.item,kAXPressAction as CFString) == .success else {
            return "Couldn’t select \(request.label)."
          }
          MitraPointer.shared.didPress()
          guard match.selected != nil else { return nil }
          // A tab can replace its entire contents and transiently drop the
          // focused window during redraw. Poll for evidence, never press twice.
          let verificationDeadline = ContinuousClock.now + .seconds(2)
          while ContinuousClock.now < verificationDeadline && ready() {
            if let fresh = currentWindow() {
              guard CFEqual(window,fresh) else { return stopped }
              if let updated = locate(request,window:fresh,pid:app.processIdentifier),
                 updated.selected == true, ready() { return nil }
            }
            try? await Task.sleep(for:.milliseconds(80))
          }
          return "Couldn’t verify the selected tab."
        }
      } else if original != nil { return stopped }
      try? await Task.sleep(for:.milliseconds(120))
    }
    TurnTiming().cowork(0, action:"control_" + reason, since:started)
    return "Couldn’t find a single available \(request.label) control."
  }

  /// Expand the app's own collapsed Search toolbar item once. The caller
  /// must still discover an empty, editable AXSearchField in this window.
  enum Expansion { case absent, attempted, stopped }
  static func expandSearch(in window:AXUIElement, app:NSRunningApplication, valid:()->Bool) async -> Expansion {
    guard let name = app.localizedName, let id = app.bundleIdentifier, NamedControl.permits(bundleID:id),
          let request = NamedControl("Open " + name + " and click Search"),
          valid(), let target = locate(request,window:window,pid:app.processIdentifier),
          MacControls.attr(target.item,"AXRole") as? String == "AXButton",
          target.selected != true else { return .absent }
    if let frame = target.frame { await MitraPointer.shared.show(frame) }
    guard valid(), let match = locate(request,window:window,pid:app.processIdentifier),
          CFEqual(match.item,target.item), match.frame == target.frame, valid(),
          AXUIElementPerformAction(match.item,kAXPressAction as CFString) == .success else { return .stopped }
    MitraPointer.shared.didPress()
    return .attempted
  }

  private static func selection(_ item: AXUIElement) -> Bool? {
    ClockNavigation.selected(MacControls.attr(item,"AXValue")) ??
      ClockNavigation.selected(MacControls.attr(item,"AXSelected"))
  }

  // Read a single bounded snapshot of each container. Calling count and
  // children separately can disagree while a window is being redrawn.
  private static func children(_ item: AXUIElement) -> [AXUIElement]? {
    var value: CFTypeRef?
    let status = AXUIElementCopyAttributeValue(item,kAXChildrenAttribute as CFString,&value)
    if status == .noValue || status == .attributeUnsupported { return [] }
    guard status == .success, let items = value as? [AXUIElement], items.count <= 96 else { return nil }
    return items
  }

  private static func locate(_ request: NamedControl, window: AXUIElement, pid: pid_t,
                             diagnose:(String)->Void = { _ in }) -> Target? {
    diagnose("window_tree")
    guard let bounds = MacControls.frame(window), let roots = children(window) else { return nil }
    // Standard windows expose their toolbar directly. Search it independently
    // of continually updating tables, charts, documents and sidebar contents.
    let bars = roots.filter { MacControls.attr($0,"AXRole") as? String == "AXToolbar" }
    guard bars.count <= 1 else { return nil }
    let navigation = bars.isEmpty ? roots : bars + roots.filter {
      ["AXRadioGroup","AXTabGroup"].contains(MacControls.attr($0,"AXRole") as? String ?? "")
    }
    var queue = navigation.map { ($0,false,false,0) }
    diagnose(bars.isEmpty ? "no_toolbar" : "missing")
    var index = 0
    var result: Target?
    let limit = ContinuousClock.now + .milliseconds(500)
    while index < queue.count {
      guard !Task.isCancelled, ContinuousClock.now < limit else { diagnose("timeout"); return nil }
      let (item,bar,tabs,toolbarDepth) = queue[index]
      index += 1
      guard MacControls.attr(item,"AXHidden") as? Bool != true else { continue }
      let role = MacControls.attr(item,"AXRole") as? String ?? ""
      if ["AXButton","AXTab","AXRadioButton"].contains(role) {
        let subrole = MacControls.attr(item,"AXSubrole") as? String
        guard request.matches(title:MacControls.attr(item,"AXTitle") as? String,
                              description:MacControls.attr(item,"AXDescription") as? String) else { continue }
        guard MacControls.attr(item,"AXEnabled") as? Bool != false else { diagnose("disabled"); continue }
        guard MacControls.attr(item,"AXProtectedContent") as? Bool != true else { diagnose("protected"); continue }
        let selected = role == "AXButton" && subrole != "AXTabButton" ? nil : selection(item)
        if !request.permits(role:role,subrole:subrole,inToolbar:bar,inTabs:tabs) {
          var actions: CFArray?
          guard bar, AXUIElementCopyActionNames(item,&actions) == .success,
                (actions as? [String])?.contains(kAXPressAction as String) == true else {
            diagnose("no_press"); continue
          }
          guard request.permits(role:role,subrole:subrole,inToolbar:bar,inTabs:tabs,
                                pressableSegment:selected != nil,directSearchButton:toolbarDepth > 0) else {
            diagnose("unsupported"); continue
          }
        }
        diagnose("ambiguous")
        var owner: pid_t = 0
        guard result == nil, AXUIElementGetPid(item,&owner) == .success, owner == pid else { return nil }
        // Like Clock, a segmented control may expose a name, value and
        // AXPress action but no frame. Never guess screen coordinates.
        diagnose("geometry")
        let rect = MacControls.frame(item)
        if let rect, !bounds.intersects(rect) { return nil }
        guard rect != nil || selected != nil else { return nil }
        result = Target(item:item,frame:rect,selected:selected)
        continue
      }
      if ["AXTable","AXOutline","AXWebArea","AXScrollArea","AXSheet","AXMenu","AXMenuBar","AXMenuButton",
          "AXTextField","AXTextArea","AXStaticText","AXList","AXLink","AXImage","AXPopUpButton"].contains(role) { continue }
      let toolbar = bar || role == "AXToolbar"
      let grouped = tabs || role == "AXRadioGroup" || role == "AXTabGroup"
      guard toolbar || grouped || ["AXGroup","AXSplitGroup","AXLayoutArea"].contains(role) else { continue }
      guard let items = children(item), queue.count + items.count <= 192 else { diagnose("container"); return nil }
      // Match the actual toolbar child list, even when an accessibility
      // proxy reports a different parent. Allow only one plain wrapper.
      let depth = role == "AXToolbar" ? 1 : (toolbarDepth == 1 && role == "AXGroup" && items.count == 1 ? 2 : 0)
      queue.append(contentsOf:items.map { ($0,toolbar,grouped,depth) })
    }
    return result
  }
}
