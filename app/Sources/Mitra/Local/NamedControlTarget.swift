import AppKit
import Carbon.HIToolbox
import MitraCore

/// Called only after reviewing the resolved app and the exact navigation label.
@MainActor enum NamedControlTarget {
  private struct Target {
    let item: AXUIElement
    let frame: CGRect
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
    let deadline = ContinuousClock.now + .seconds(3)
    var original: AXUIElement?
    while ContinuousClock.now < deadline {
      guard !Task.isCancelled, !app.isTerminated, !IsSecureEventInputEnabled(),
            AppCatalog.permits(bundle,excluding:hidden()) else { return stopped }
      if let window = currentWindow() {
        if let original, !CFEqual(original,window) { return stopped }
        original = window
        if let target = locate(request,window:window,pid:app.processIdentifier) {
          await MitraPointer.shared.show(target.frame)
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
          for _ in 0..<8 {
            guard let fresh = currentWindow(), CFEqual(window,fresh) else { break }
            if selection(match.item) == true { return nil }
            try? await Task.sleep(for:.milliseconds(60))
          }
          return "Couldn’t verify the selected tab."
        }
      } else if original != nil { return stopped }
      try? await Task.sleep(for:.milliseconds(120))
    }
    return "Couldn’t find a single available \(request.label) control."
  }

  /// Expand the app's own collapsed Search toolbar item once. The caller
  /// must still discover an empty, editable AXSearchField in this window.
  static func expandSearch(in window:AXUIElement, app:NSRunningApplication, valid:()->Bool) async -> Bool {
    guard let name = app.localizedName, let id = app.bundleIdentifier, NamedControl.permits(bundleID:id),
          let request = NamedControl("Open " + name + " and click Search"),
          valid(), let target = locate(request,window:window,pid:app.processIdentifier),
          MacControls.attr(target.item,"AXRole") as? String == "AXButton",
          target.selected != true else { return false }
    await MitraPointer.shared.show(target.frame)
    guard valid(), let match = locate(request,window:window,pid:app.processIdentifier),
          CFEqual(match.item,target.item), match.frame == target.frame, valid(),
          AXUIElementPerformAction(match.item,kAXPressAction as CFString) == .success else { return false }
    MitraPointer.shared.didPress()
    return true
  }

  private static func selection(_ item: AXUIElement) -> Bool? {
    ClockNavigation.selected(MacControls.attr(item,"AXValue")) ??
      ClockNavigation.selected(MacControls.attr(item,"AXSelected"))
  }

  /// Fail closed on an incomplete walk. Never search a web page, document,
  /// sheet, menu, text field, list, or an arbitrary button in window content.
  private static func locate(_ request: NamedControl, window: AXUIElement, pid: pid_t) -> Target? {
    guard let bounds = MacControls.frame(window) else { return nil }
    var queue = [(window,false,false)]
    var index = 0
    var result: Target?
    let limit = ContinuousClock.now + .milliseconds(380)
    while index < queue.count {
      guard !Task.isCancelled, ContinuousClock.now < limit else { return nil }
      let (item,bar,tabs) = queue[index]
      index += 1
      guard MacControls.attr(item,"AXHidden") as? Bool != true else { continue }
      let role = MacControls.attr(item,"AXRole") as? String ?? ""
      switch role {
      case "AXWindow","AXGroup","AXToolbar","AXTabGroup","AXRadioGroup","AXSplitGroup","AXLayoutArea",
           "AXSegmentedControl","AXToolbarItem","AXUnknown","":
        // AppKit segmented controls may have an empty or custom role. Only
        // descend through such wrappers inside an existing toolbar or tab group.
        if ["AXSegmentedControl","AXToolbarItem","AXUnknown",""].contains(role), !bar && !tabs { continue }
        var count = 0
        let status = AXUIElementGetAttributeValueCount(item,kAXChildrenAttribute as CFString,&count)
        if status == .attributeUnsupported || status == .noValue { continue }
        guard status == .success, count <= 64, queue.count + count <= 180 else { return nil }
        let children = MacControls.children(item)
        guard children.count == count else { return nil }
        queue.append(contentsOf:children.map { ($0,bar || role == "AXToolbar",tabs || role == "AXRadioGroup" || role == "AXTabGroup") })
      case "AXButton","AXTab","AXRadioButton":
        guard request.permits(role:role,subrole:MacControls.attr(item,"AXSubrole") as? String,inToolbar:bar,inTabs:tabs),
              MacControls.attr(item,"AXEnabled") as? Bool != false,
              MacControls.attr(item,"AXProtectedContent") as? Bool != true,
              request.matches(title:MacControls.attr(item,"AXTitle") as? String,
                              description:MacControls.attr(item,"AXDescription") as? String),
              let rect = MacControls.frame(item), bounds.contains(CGPoint(x:rect.midX,y:rect.midY)) else { continue }
        var owner: pid_t = 0
        guard result == nil, AXUIElementGetPid(item,&owner) == .success, owner == pid else { return nil }
        result = Target(item:item,frame:rect,selected:role == "AXButton" && (MacControls.attr(item,"AXSubrole") as? String) != "AXTabButton" ? nil : selection(item))
      default:
        // Some vendor-specific segmented controls expose only the children
        // as radio buttons. Do not walk through arbitrary toolbar content.
        guard bar || tabs else { continue }
        let radios = MacControls.children(item)
        guard (1...16).contains(radios.count), radios.allSatisfy({
          MacControls.attr($0,"AXRole") as? String == "AXRadioButton"
        }) else { continue }
        queue.append(contentsOf:radios.map { ($0,bar,true) })
      }
    }
    return result
  }
}
