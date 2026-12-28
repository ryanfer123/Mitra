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

  static func select(_ request: NamedControl, in url: URL, settings: SettingsStore, hidden: () -> Set<String>) async -> String? {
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
    var checkedWindow = false
    while ContinuousClock.now < deadline {
      guard !Task.isCancelled, !app.isTerminated, !IsSecureEventInputEnabled(),
            AppCatalog.permits(bundle,excluding:hidden()) else { return stopped }
      if let window = currentWindow() {
        if let original, !CFEqual(original,window) { return stopped }
        original = window
        var candidates = [CGRect]()
        var visual: CGRect?
        var found = locate(request,window:window,pid:app.processIdentifier,
                           unlabeled:{ candidates.append($0) },diagnose:{ reason = $0 })
        if found == nil, !candidates.isEmpty, !checkedWindow, settings.coworkWindowRecognition,
           ["missing","no_toolbar"].contains(reason), ContinuousClock.now >= started + .milliseconds(600) {
          checkedWindow = true
          var denied = false
          visual = await CoworkWindowReader.match(request,app:app,window:window,candidates:candidates,settings:settings,onDenial:{ denied = true },valid:ready)
          if visual == nil && denied { return "To read this window, choose Settings → Screen → Check Access in Mitra." }
          guard let visual else { return "Couldn’t verify “\(request.destination)”. Try again." }
          found = locate(request,window:window,pid:app.processIdentifier,visual:visual)
        }
        if let target = found {
          if let frame = target.frame { await MitraPointer.shared.show(frame) }
          if let visual {
            guard let confirmed = await CoworkWindowReader.match(request,app:app,window:window,candidates:candidates,settings:settings,valid:ready),
                  visual == confirmed else { return stopped }
          }
          guard let fresh = currentWindow(), CFEqual(window,fresh),
                let match = locate(request,window:fresh,pid:app.processIdentifier,visual:visual),
                CFEqual(match.item,target.item), match.frame == target.frame,
                let final = currentWindow(), CFEqual(window,final), ready() else { return stopped }
          if match.selected == true { return nil }
          guard AXUIElementPerformAction(match.item,kAXPressAction as CFString) == .success else {
            return "Couldn’t select “\(request.destination)”."
          }
          MitraPointer.shared.didPress()
          guard match.selected != nil else { return nil }
          // A tab can replace its entire contents and transiently drop the
          // focused window during redraw. Poll for evidence, never press twice.
          let verificationDeadline = ContinuousClock.now + .seconds(2)
          while ContinuousClock.now < verificationDeadline && ready() {
            if let fresh = currentWindow() {
              guard CFEqual(window,fresh) else { return stopped }
              if let updated = locate(request,window:fresh,pid:app.processIdentifier,visual:visual),
                 (visual == nil || CFEqual(updated.item,target.item)),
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
    if reason == "missing" || reason == "no_toolbar" {
      return "Can’t see “\(request.destination)”. Widen the window or show the toolbar and try again."
    }
    return "Couldn’t identify a single “\(request.destination)” control."
  }

  /// Expand the app's own collapsed Search toolbar item once. The caller
  /// must still discover one visible, editable AXSearchField in this window.
  enum Expansion { case absent, attempted, stopped, needsScreen, needsRecognition }
  static func expandSearch(in window:AXUIElement, app:NSRunningApplication,
                           settings:SettingsStore, allowLookup:Bool, valid:()->Bool) async -> Expansion {
    guard let name = app.localizedName, let id = app.bundleIdentifier, NamedControl.permits(bundleID:id),
          let request = NamedControl("Open " + name + " and click Search"), valid() else { return .absent }
    var candidates = [CGRect]()
    var reason = ""
    var visual: CGRect?
    var found = locate(request,window:window,pid:app.processIdentifier,
                       unlabeled:{ candidates.append($0) },diagnose:{ reason = $0 })
    if found == nil, !candidates.isEmpty, allowLookup, ["missing","no_toolbar"].contains(reason) {
      guard settings.coworkWindowRecognition else { return .needsRecognition }
      var denied = false
      visual = await CoworkWindowReader.match(request,app:app,window:window,candidates:candidates,
                                              settings:settings,onDenial:{ denied = true },valid:valid)
      if denied { return .needsScreen }
      if let visual { found = locate(request,window:window,pid:app.processIdentifier,visual:visual) }
    }
    guard let target = found,
          MacControls.attr(target.item,"AXRole") as? String == "AXButton",
          target.selected != true else { return .absent }
    if let frame = target.frame { await MitraPointer.shared.show(frame) }
    if let visual {
      guard let confirmed = await CoworkWindowReader.match(request,app:app,window:window,candidates:candidates,settings:settings,valid:valid),
            visual == confirmed else { return .stopped }
    }
    guard valid(), let match = locate(request,window:window,pid:app.processIdentifier,visual:visual),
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

  // Empty means absent. A failed read must not trigger screen recognition.
  private static func text(_ item: AXUIElement, _ key: String) -> String? {
    var raw: CFTypeRef?
    switch AXUIElementCopyAttributeValue(item,key as CFString,&raw) {
    case .noValue, .attributeUnsupported: return ""
    case .success: return (raw as? String)?.trimmingCharacters(in:.whitespacesAndNewlines)
    default: return nil
    }
  }

  private static func linkedLabel(_ item:AXUIElement, pid:pid_t) -> String? {
    var raw: CFTypeRef?
    switch AXUIElementCopyAttributeValue(item,kAXTitleUIElementAttribute as CFString,&raw) {
    case .noValue, .attributeUnsupported: return ""
    case .success:
      guard let raw, CFGetTypeID(raw) == AXUIElementGetTypeID() else { return nil }
      let label = raw as! AXUIElement
      var owner: pid_t = 0
      guard AXUIElementGetPid(label,&owner) == .success, owner == pid,
            MacControls.attr(label,"AXRole") as? String == "AXStaticText",
            MacControls.attr(label,"AXProtectedContent") as? Bool != true,
            let value = text(label,"AXValue"), let title = text(label,"AXTitle"),
            value.isEmpty || title.isEmpty || value == title else { return nil }
      return value.isEmpty ? title : value
    default: return nil
    }
  }

  private static func pressable(_ item: AXUIElement) -> Bool {
    var actions: CFArray?
    return AXUIElementCopyActionNames(item,&actions) == .success &&
      (actions as? [String])?.contains(kAXPressAction as String) == true
  }

  private static func locate(_ request: NamedControl, window: AXUIElement, pid: pid_t,
                             visual:CGRect? = nil, unlabeled:(CGRect)->Void = { _ in },
                             diagnose:(String)->Void = { _ in }) -> Target? {
    diagnose("window_tree")
    guard let bounds = MacControls.frame(window), let roots = children(window) else { return nil }
    // Standard windows expose their toolbar directly. Search it independently
    // of continually updating tables, charts, documents and sidebar contents.
    let bars = roots.filter { MacControls.attr($0,"AXRole") as? String == "AXToolbar" }
    guard bars.count <= 1 else { return nil }
    // Explicit tabs may live inside a split view below the toolbar.
    let navigation = bars.isEmpty || request.tabOnly || request.side != nil ? roots : bars + roots.filter {
      ["AXRadioGroup","AXTabGroup"].contains(MacControls.attr($0,"AXRole") as? String ?? "")
    }
    var queue = navigation.map { ($0,false,false,0,false) }
    diagnose(bars.isEmpty ? "no_toolbar" : "missing")
    var index = 0
    var result: Target?
    let limit = ContinuousClock.now + .milliseconds(500)
    while index < queue.count {
      guard !Task.isCancelled, ContinuousClock.now < limit else { diagnose("timeout"); return nil }
      let (item,bar,tabs,toolbarDepth,tabChild) = queue[index]
      index += 1
      guard MacControls.attr(item,"AXHidden") as? Bool != true else { continue }
      let role = MacControls.attr(item,"AXRole") as? String ?? ""
      if ["AXButton","AXTab","AXRadioButton"].contains(role) {
        // A custom name is valid only for a direct child of a real tab group.
        // A radio group in the selected tab's content is not a navigation bar.
        guard bar || tabs, !request.customTab || tabChild,
              MacControls.attr(item,"AXProtectedContent") as? Bool != true,
              let subrole = text(item,"AXSubrole"), let title = text(item,"AXTitle"),
              let description = text(item,"AXDescription") else { continue }
        guard let linked = linkedLabel(item,pid:pid), let help = text(item,"AXHelp") else { continue }
        var action:CFString?
        if [title,description].allSatisfy({ $0.isEmpty || !request.matches(title:$0,description:nil) }) {
          _ = AXUIElementCopyActionDescription(item,kAXPressAction as CFString,&action)
        }
        guard let identifier = text(item,"AXIdentifier") else { continue }
        let evidence = request.evidence(title:title,description:description,linkedLabel:linked,help:help,
          identifier:identifier,actionDescription:action as String? ?? "")
        guard evidence != .conflict else { continue }
        let selected = role == "AXButton" && subrole != "AXTabButton" ? nil : selection(item)
        let strict = request.side != nil || request.customTab || (title.isEmpty && description.isEmpty)
        let searchHint = evidence == .named && request.label == "Search" && !request.tabOnly && bar && toolbarDepth > 0
        let visualSearch = evidence == .unnamed && request.visualSearchCandidate(
          role:role,subrole:subrole,identifier:identifier,direct:bar && toolbarDepth > 0,inTabs:tabs)
        if strict && role == "AXButton" && !searchHint && !visualSearch && !["AXSearchButton","AXTabButton"].contains(subrole) { continue }
        let enabled = MacControls.attr(item,"AXEnabled") as? Bool
        guard enabled != false, !strict || enabled == true else { diagnose("disabled"); continue }
        let standard = request.permits(role:role,subrole:subrole,inToolbar:bar,inTabs:tabs)
        if strict || !standard {
          guard pressable(item), request.permits(role:role,subrole:subrole,inToolbar:bar,inTabs:tabs,
            pressableSegment:selected != nil,directSearchButton:toolbarDepth > 0,inTabGroup:tabChild) else { continue }
        }
        if request.side != nil {
          guard let frame = MacControls.frame(item), request.includes(frame,in:bounds) else { continue }
        }
        if evidence == .unnamed {
          guard let rect = MacControls.frame(item),
                CoworkWindowText.identifies(visual ?? rect,control:rect,window:bounds,
                  title:title,description:description,role:role,subrole:subrole,toolbarSearch:visualSearch) else { continue }
          guard visual != nil else { unlabeled(rect); continue }
        } else if visual != nil {
          // A newly named candidate invalidates the visual snapshot.
          diagnose("changed")
          return nil
        }
        diagnose("ambiguous")
        var owner: pid_t = 0
        guard result == nil, AXUIElementGetPid(item,&owner) == .success, owner == pid else { return nil }
        // Like Clock, a segmented control may expose a name, value and
        // AXPress action but no frame. Never guess screen coordinates.
        diagnose("geometry")
        let rect = MacControls.frame(item)
        if strict {
          guard let rect, !rect.isEmpty, bounds.contains(rect), request.includes(rect,in:bounds) else { return nil }
        }
        if let rect, !bounds.intersects(rect) { return nil }
        guard rect != nil || selected != nil else { return nil }
        result = Target(item:item,frame:rect,selected:selected)
        continue
      }
      if ["AXTable","AXOutline","AXWebArea","AXScrollArea","AXSheet","AXMenu","AXMenuBar","AXMenuButton",
          "AXTextField","AXTextArea","AXStaticText","AXList","AXLink","AXImage","AXPopUpButton"].contains(role) { continue }
      if request.customTab && !["AXGroup","AXSplitGroup","AXLayoutArea","AXTabGroup","AXToolbar"].contains(role) { continue }
      let toolbar = bar || role == "AXToolbar"
      let grouped = tabs || role == "AXRadioGroup" || role == "AXTabGroup"
      guard toolbar || grouped || ["AXGroup","AXSplitGroup","AXLayoutArea"].contains(role) else { continue }
      guard let items = children(item), queue.count + items.count <= 192 else { diagnose("container"); return nil }
      // Match the actual toolbar child list, even when an accessibility
      // proxy reports a different parent. Allow only one plain wrapper.
      let depth = role == "AXToolbar" ? 1 : (toolbarDepth == 1 && role == "AXGroup" && items.count == 1 ? 2 : 0)
      queue.append(contentsOf:items.map { ($0,toolbar,grouped,depth,role == "AXTabGroup") })
    }
    return result
  }
}
