import AppKit
import Carbon.HIToolbox
import MitraCore

/// Browser input stays in native browser chrome. Native search can request local toolbar label matching.
@MainActor enum AppSurface {
  static func current(_ app:NSRunningApplication, _ hidden:()->Set<String>) -> Bool {
    !Task.isCancelled && !app.isTerminated && AppCatalog.permits(app.bundleIdentifier, excluding:hidden())
      && NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier
  }

  static func visibleWindow(_ app:NSRunningApplication) -> CGRect? {
    let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly,.excludeDesktopElements], kCGNullWindowID) as? [[String:Any]]
    for row in list ?? [] {
      guard row[kCGWindowOwnerPID as String] as? pid_t == app.processIdentifier,
            row[kCGWindowLayer as String] as? Int == 0,
            let box = row[kCGWindowBounds as String] as? NSDictionary,
            let rect = CGRect(dictionaryRepresentation:box), rect.width > 70, rect.height > 40 else { continue }
      return rect
    }
    return nil
  }

  /// Indicate the actual app menu, then its newly focused window. Window bounds
  /// also work when an app exposes no Accessibility hierarchy.
  static func reveal(_ app:NSRunningApplication, hidden:()->Set<String>, menu:Bool = true) async {
    var showedMenu = false
    for _ in 0..<12 {
      guard !Task.isCancelled, !app.isTerminated, AppCatalog.permits(app.bundleIdentifier,excluding:hidden()) else { return }
      if current(app,hidden) {
        if menu && !showedMenu && AXIsProcessTrusted() && !IsSecureEventInputEnabled() {
          let root = AXUIElementCreateApplication(app.processIdentifier)
          AXUIElementSetMessagingTimeout(root,0.15)
          if let bar = element(root,"AXMenuBar"),
             let appMenu = MacControls.children(bar).first(where:{
               (MacControls.attr($0,"AXIdentifier") as? String) == "com.apple.menu.application" ||
               (MacControls.attr($0,"AXTitle") as? String) == app.localizedName && app.localizedName != nil
             }), let frame = MacControls.frame(appMenu) {
            await MitraPointer.shared.show(frame)
            showedMenu = true
          }
        }
        guard current(app,hidden) else { return }
        if let rect = visibleWindow(app) {
          // A centered window can otherwise coincide with the pointer's start.
          let title = CGRect(x:rect.minX + rect.width * 0.16, y:rect.minY,
                             width:rect.width * 0.26, height:min(44,rect.height))
          await MitraPointer.shared.show(title)
          return
        }
      } else if showedMenu { return }
      try? await Task.sleep(for:.milliseconds(65))
    }
  }

  static func browser(_ url:URL) -> Bool {
    NSWorkspace.shared.urlsForApplications(toOpen:URL(string:"https://example.com")!).contains {
      $0.resolvingSymlinksInPath().path == url.resolvingSymlinksInPath().path
    }
  }

  private static func element(_ parent:AXUIElement,_ key:String) -> AXUIElement? {
    LiveInput.element(parent,key)
  }

  private static func address(_ item:AXUIElement,_ key:String) -> URL? {
    let value = MacControls.attr(item,key)
    return (value as? URL) ?? (value as? String).flatMap(URL.init(string:))
  }

  private static func emptyAddress(_ field:AXUIElement) -> Bool {
    var range:CFRange?
    if let raw = MacControls.attr(field,kAXSelectedTextRangeAttribute),
       CFGetTypeID(raw) == AXValueGetTypeID() {
      var selection = CFRange()
      if AXValueGetValue(raw as! AXValue,.cfRange,&selection) { range = selection }
    }
    return BrowserAddress.isEmpty(value:MacControls.attr(field,"AXValue") as? String,
                                  characters:MacControls.attr(field,"AXNumberOfCharacters") as? Int,selection:range)
  }

  /// Some browsers expose a different parent proxy for the omnibox. Walk
  /// down from the active window to a native toolbar without entering a page.
  private static func toolbarField(in window:AXUIElement, matching field:AXUIElement?) -> AXUIElement? {
    let deadline = ContinuousClock.now + .milliseconds(300)
    var queue:[(AXUIElement,[String])] = [(window,[])]
    var index = 0
    while index < queue.count, !Task.isCancelled, ContinuousClock.now < deadline {
      let (container,path) = queue[index]
      index += 1
      for child in MacControls.children(container) {
        guard let role = MacControls.attr(child,"AXRole") as? String else { continue }
        if ["AXTextField","AXComboBox"].contains(role), BrowserAddress.toolbarPath(path) {
          if let field {
            if CFEqual(child,field) { return child }
          } else if MacControls.attr(child,"AXFocused") as? Bool == true { return child }
        }
        guard path.count < 12, queue.count < 96, BrowserAddress.container(role) else { continue }
        queue.append((child,path + [role]))
      }
    }
    return nil
  }

  /// Never type in a page, even if a site calls its field "Address bar".
  private static func addressField(_ root:AXUIElement, window:AXUIElement,
                                   diagnose:(String)->Void = { _ in }) -> AXUIElement? {
    diagnose("web_focus")
    // A new tab can expose AXFocused on the native toolbar before the
    // application publishes AXFocusedUIElement. Never override a live focus.
    let reported = element(root,"AXFocusedUIElement")
    guard let field = reported ?? toolbarField(in:window,matching:nil),
          ["AXTextField","AXComboBox"].contains(MacControls.attr(field,"AXRole") as? String ?? ""),
          MacControls.attr(field,"AXProtectedContent") as? Bool != true,
          MacControls.attr(field,"AXSubrole") as? String != "AXSecureTextField",
          MacControls.attr(field,"AXEnabled") as? Bool != false,
          MacControls.attr(field,"AXHidden") as? Bool != true else { return nil }
    diagnose("web_bounds")
    guard let rect = MacControls.frame(field), let area = MacControls.frame(window),
          area.contains(rect), rect.midY < area.minY + 155 else { return nil }
    diagnose("web_name")
    let name = label(field) + " " + (MacControls.attr(field,"AXIdentifier") as? String ?? "")
    guard BrowserAddress.recognizes(name) else { return nil }
    diagnose("web_ancestry")
    var parent = element(field,"AXParent")
    for _ in 0..<18 {
      guard let item = parent, let role = MacControls.attr(item,"AXRole") as? String else { break }
      if ["AXWebArea","AXSheet","AXDialog","AXPopover","AXScrollArea"].contains(role) { return nil }
      if role == "AXWindow" {
        if CFEqual(item,window) { return field }
        break
      }
      parent = element(item,"AXParent")
    }
    return toolbarField(in:window,matching:field)
  }

  private static func browserSearch(_ query:String, app:NSRunningApplication, root:AXUIElement, settings:SettingsStore,
                                    safe:()->Bool, progress:(String)->Void) async -> String? {
    let stopped = "The browser changed. Search stopped."
    let started = ContinuousClock.now
    var reason = "web_window"
    defer { TurnTiming().cowork(reason == "web_verified" ? 1 : 0,action:reason,since:started) }
    let pid = app.processIdentifier
    guard VisibleInput.webQuery(query), safe(), let window = element(root,"AXFocusedWindow") else { return stopped }
    func currentWindow() -> Bool {
      guard safe(), let active = element(root,"AXFocusedWindow"), CFEqual(active,window),
            MacControls.attr(active,"AXSubrole") as? String == "AXStandardWindow",
            MacControls.attr(active,"AXModal") as? Bool != true,
            (MacControls.attr(active,"AXSheets") as? [AXUIElement] ?? []).isEmpty else { return false }
      return true
    }
    // Cmd-T avoids overwriting the current tab or an unfinished address.
    guard currentWindow(), NSEvent.modifierFlags.intersection([.control,.option,.shift,.command]).isEmpty,
          let down = CGEvent(keyboardEventSource:nil,virtualKey:CGKeyCode(kVK_ANSI_T),keyDown:true),
          let up = CGEvent(keyboardEventSource:nil,virtualKey:CGKeyCode(kVK_ANSI_T),keyDown:false) else { return stopped }
    progress("Opening a new search tab…")
    for event in [down,up] { event.flags = .maskCommand; event.postToPid(pid) }
    let session = VisualSession(.fillSearch)
    let deadline = ContinuousClock.now + .seconds(4)
    while currentWindow(), ContinuousClock.now < deadline {
      try? await Task.sleep(for:.milliseconds(140))
      guard currentWindow(), let field = addressField(root,window:window,diagnose:{ reason = $0 }) else { continue }
      reason = "web_occupied"
      guard emptyAddress(field), var rect = MacControls.frame(field) else { continue }
      func valid() -> Bool {
        guard currentWindow(), let active = addressField(root,window:window) else { return false }
        return CFEqual(active,field)
      }
      if settings.coworkWindowRecognition {
        progress("Checking the new tab with Sarvam…")
        guard await session.permits(.emptySearch,settings:settings) else { return session.failure ?? stopped }
        // The new tab may still be settling. Follow the same verified field.
        guard valid(), emptyAddress(field), let current = MacControls.frame(field) else { return stopped }
        rect = current
      }
      progress("Searching with your browser’s default engine…")
      await MitraPointer.shared.show(rect)
      reason = "web_fill"
      guard valid(), emptyAddress(field) else { return stopped }
      let outcome = AXUIElementSetAttributeValue(field,kAXValueAttribute as CFString,query as CFString)
      // Only use selected-text insertion after an explicit unsupported
      // response. A timeout may have changed the field. Never replay it.
      if outcome == .attributeUnsupported || outcome == .notImplemented {
        guard valid(), emptyAddress(field),
              AXUIElementSetAttributeValue(field,kAXSelectedTextAttribute as CFString,query as CFString) == .success else {
          return "Couldn’t insert the search in the browser address bar."
        }
      } else if outcome != .success && outcome != .cannotComplete {
        return "Couldn’t fill the browser address bar. No search was submitted."
      }
      reason = "web_readback"
      for _ in 0..<10 {
        try? await Task.sleep(for:.milliseconds(60))
        guard valid() else { return stopped }
        if !emptyAddress(field) { break }
      }
      guard submitWithReturn(pid:pid,field:field,root:root,valid:{
        valid() && (MacControls.attr(field,"AXValue") as? String)?.utf16.elementsEqual(query.utf16) == true
      }) else { return "Check the address bar. Mitra didn’t submit the search." }
      MitraPointer.shared.didPress()
      reason = "web_submitted"
      progress("Checking the search result…")
      let end = ContinuousClock.now + .seconds(8)
      while currentWindow(), ContinuousClock.now < end {
        if VisibleInput.searchResult(address(window,"AXDocument"),query:query) ||
           VisibleInput.searchResult(address(window,"AXURL"),query:query) ||
           VisibleInput.searchResult(locate(window,roleWanted:"web").flatMap { address($0,"AXURL") },query:query) {
          reason = "web_verified"
          return nil
        }
        try? await Task.sleep(for:.milliseconds(150))
      }
      return "Search submitted. Couldn’t verify the result in this browser."
    }
    guard currentWindow() else { return stopped }
    return "Couldn’t verify an empty browser address bar. No query entered."
  }

  /// A bounded, breadth-first walk of visible chrome. Stop before all web
  /// content unless an exact, top-level search origin has been verified.
  private static func locate(_ root:AXUIElement, roleWanted:String) -> AXUIElement? {
    let deadline = ContinuousClock.now + .milliseconds(320)
    var queue = [root], index = 0
    var native:AXUIElement?
    while index < queue.count {
      guard !Task.isCancelled, ContinuousClock.now < deadline else { return nil }
      let item = queue[index]
      index += 1
      guard let role = MacControls.attr(item,"AXRole") as? String else { continue }
      if role == "AXWebArea", roleWanted == "web" { return item }
      if role == "AXTextArea" || role == "AXTextField" || role == "AXComboBox" {
        guard MacControls.attr(item,"AXHidden") as? Bool != true, MacControls.frame(item) != nil else { continue }
        if roleWanted == "native", role == "AXTextField",
           MacControls.attr(item,"AXSubrole") as? String == "AXSearchField" {
          guard native == nil else { return nil }
          native = item
        }
        continue
      }
      if roleWanted == "native" {
        guard ["AXWindow","AXGroup","AXToolbar","AXSplitGroup","AXScrollArea","AXTabGroup","AXLayoutArea"].contains(role) else { continue }
      } else {
        if role == "AXWebArea" && index != 1 { continue }
        if ["AXSheet","AXMenu","AXMenuBar","AXButton","AXLink","AXImage","AXStaticText","AXList","AXTable"].contains(role) { continue }
        if roleWanted == "web" && ["AXToolbar","AXTabGroup"].contains(role) { continue }
      }
      queue.append(contentsOf:MacControls.children(item).prefix(max(0,240-queue.count)))
    }
    return native
  }

  private static func label(_ item:AXUIElement) -> String {
    ["AXTitle","AXDescription","AXHelp","AXPlaceholderValue"].compactMap {
      MacControls.attr(item,$0) as? String
    }.joined(separator:" ").lowercased()
  }

  private static func focused(_ field:AXUIElement, root:AXUIElement) -> Bool {
    if let current = element(root,"AXFocusedUIElement") { return CFEqual(current,field) }
    guard MacControls.attr(field,"AXFocused") as? Bool == true,
          let window = element(root,"AXFocusedWindow") else { return false }
    return toolbarField(in:window,matching:field) != nil
  }

  /// Form submit only. Never send Return to the global event stream or
  /// retry a press that could already have submitted a search.
  private static func submitWithReturn(pid:pid_t, field:AXUIElement, root:AXUIElement, valid:()->Bool) -> Bool {
    guard let down = CGEvent(keyboardEventSource:nil,virtualKey:CGKeyCode(kVK_Return),keyDown:true),
          let up = CGEvent(keyboardEventSource:nil,virtualKey:CGKeyCode(kVK_Return),keyDown:false),
          valid(), focused(field,root:root), !IsSecureEventInputEnabled(),
          NSEvent.modifierFlags.intersection([.control,.option,.shift,.command]).isEmpty,
          (MacControls.attr(field,"AXSelectedChildren") as? [AXUIElement])?.isEmpty != false,
          MacControls.attr(field,"AXActiveDescendant") == nil,
          NSWorkspace.shared.frontmostApplication?.processIdentifier == pid else { return false }
    down.flags = []
    up.flags = []
    down.postToPid(pid)
    up.postToPid(pid)
    return true
  }

  static func search(_ query:String, in url:URL, web:Bool, settings:SettingsStore, hidden:()->Set<String>,
                     progress: (String)->Void) async -> String? {
    let stopped = "The app or field changed. Search stopped."
    guard let bundle = Bundle(url:url)?.bundleIdentifier, AppCatalog.permits(bundle,excluding:hidden()),
          !Task.isCancelled, AXIsProcessTrusted(), !isTerminal(bundleID:bundle), web == browser(url),
          !VisibleInput.prefixes(query).isEmpty else { return stopped }
    let started = ContinuousClock.now
    let timing = TurnTiming()
    let app:NSRunningApplication
    do {
      let config = NSWorkspace.OpenConfiguration()
      if web && !VisibleInput.webQuery(query) { return "Use a search phrase without a URL, path or browser command." }
      app = try await NSWorkspace.shared.openApplication(at:url,configuration:config)
    } catch { return "Couldn’t open the app." }
    guard app.bundleIdentifier == bundle,
          app.bundleURL?.resolvingSymlinksInPath().path == url.resolvingSymlinksInPath().path else { return stopped }
    await reveal(app,hidden:hidden,menu:false)
    let root = AXUIElementCreateApplication(app.processIdentifier)
    AXUIElementSetMessagingTimeout(root,0.15)
    func safe() -> Bool { current(app,hidden) && AXIsProcessTrusted() && !IsSecureEventInputEnabled() }
    guard safe() else { return stopped }
    if web && (bundle.lowercased().contains("brave") || bundle.lowercased().contains("chrome")) {
      AXUIElementSetAttributeValue(root,"AXManualAccessibility" as CFString,kCFBooleanTrue)
      AXUIElementSetAttributeValue(root,"AXEnhancedUserInterface" as CFString,kCFBooleanTrue)
    }
    if web { return await browserSearch(query,app:app,root:root,settings:settings,safe:safe,progress:progress) }
    progress("Finding the search field…")
    var deadline = ContinuousClock.now + .seconds(3)
    let session = VisualSession(.fillSearch)
    var toolbarChecks = 0
    var nativeWindow: AXUIElement?
    var found:(AXUIElement,AXUIElement)?
    while safe(), ContinuousClock.now < deadline {
      if let window = element(root,"AXFocusedWindow") {
          if let nativeWindow, !CFEqual(nativeWindow,window) { return stopped }
          guard MacControls.attr(window,"AXSubrole") as? String == "AXStandardWindow",
                MacControls.attr(window,"AXModal") as? Bool != true,
                (MacControls.attr(window,"AXSheets") as? [AXUIElement] ?? []).isEmpty else { return stopped }
          if let field = locate(window,roleWanted:"native") {
            found = (window,field); break
          }
          if toolbarChecks < 4 {
            toolbarChecks += 1
            nativeWindow = window
            if toolbarChecks == 4 && settings.coworkWindowRecognition { progress("Rechecking the toolbar with Sarvam…") }
            let expansion = await NamedControlTarget.expandSearch(in:window,app:app,settings:settings,session:session,allowLookup:toolbarChecks == 4) {
              guard safe(), let current = element(root,"AXFocusedWindow"), CFEqual(current,window),
                    (MacControls.attr(window,"AXSheets") as? [AXUIElement] ?? []).isEmpty else { return false }
              return locate(window,roleWanted:"native") == nil
            }
            switch expansion {
            case .stopped:
              // The field may have appeared on its own during inspection.
              if session.failure == nil, safe(), let active = element(root,"AXFocusedWindow"),
                 CFEqual(active,window), locate(window,roleWanted:"native") != nil {
                // An unconfirmed press may have opened it. Never press again.
                toolbarChecks = 4
                deadline = ContinuousClock.now + .seconds(1)
                continue
              }
              return session.failure ?? stopped
            case .needsScreen: return "To inspect the toolbar, choose Settings → Screen → Check Access in Mitra."
            case .needsRecognition: return "Show the search field or enable Recognize text and icons in Settings → Cowork."
            case .attempted:
              toolbarChecks = 4
              deadline = ContinuousClock.now + .seconds(2)
            case .unreadable: toolbarChecks = 3
            case .absent: break
            }
          }
      }
      try? await Task.sleep(for:.milliseconds(135))
    }
    guard safe() else { return stopped }
    guard let (window,field) = found, let rect = MacControls.frame(field),
          let area = MacControls.frame(window), area.contains(CGPoint(x:rect.midX,y:rect.midY)) else {
      timing.cowork(0,action:"native_field_missing",since:started)
      return "Open a visible search field in the app and try again."
    }
    func sameWindow() -> Bool {
      guard safe(), let active = element(root,"AXFocusedWindow"), CFEqual(active,window) else { return false }
      return true
    }
    func valid() -> Bool {
      guard sameWindow() else { return false }
      return MacControls.attr(field,"AXRole") as? String == "AXTextField"
        && MacControls.attr(field,"AXSubrole") as? String == "AXSearchField"
        && MacControls.attr(window,"AXModal") as? Bool != true
        && (MacControls.attr(window,"AXSheets") as? [AXUIElement] ?? []).isEmpty
    }
    guard valid() else { return stopped }
    func searchState() -> VisibleInput.SearchField {
      VisibleInput.searchField(MacControls.attr(field,"AXValue") as? String,query:query,web:web)
    }
    let original = MacControls.attr(field,"AXValue") as? String
    let observed = VisibleInput.searchField(original,query:query,web:web)
    // A field that already holds the request needs no planning, only the local
    // check below.
    if settings.coworkWindowRecognition, observed == .empty || observed == .replaceNative {
      guard MacControls.attr(field,"AXEnabled") as? Bool == true,
            MacControls.attr(field,"AXProtectedContent") as? Bool != true else { return stopped }
      progress("Checking the search field with Sarvam…")
      guard await session.permits(observed == .empty ? .emptySearch : .populatedSearch,settings:settings) else {
        return session.failure ?? stopped
      }
      guard valid(), let fresh = locate(window,roleWanted:"native"), CFEqual(fresh,field),
            let original, let current = MacControls.attr(field,"AXValue") as? String,
            current.utf16.elementsEqual(original.utf16), valid() else { return stopped }
    }
    switch observed {
    case .empty, .replaceNative: break
    case .unavailable: return "Couldn’t verify the search field."
    case .alreadyRequested:
      progress("Checking the existing search…")
      await MitraPointer.shared.show(rect)
      guard valid(), MacControls.frame(field) == rect,
            let current = locate(window,roleWanted:"native"), CFEqual(current,field),
            MacControls.attr(field,"AXEnabled") as? Bool == true,
            MacControls.attr(field,"AXProtectedContent") as? Bool != true,
            searchState() == .alreadyRequested, valid() else { return stopped }
      timing.cowork(1,action:"native_existing",since:started)
      return nil
    }
    progress("Focusing the search field…")
    await MitraPointer.shared.show(rect)
    guard valid(), let currentRect = MacControls.frame(field), currentRect.intersects(rect),
          area.contains(CGPoint(x:currentRect.midX,y:currentRect.midY)) else {
      timing.cowork(0,action:"native_field_changed",since:started)
      return stopped
    }
    if currentRect != rect {
      await MitraPointer.shared.show(currentRect)
      guard valid(), MacControls.frame(field) == currentRect else { return stopped }
    }
    guard let original else { return stopped }
    if !original.isEmpty {
      guard !web, let current = locate(window,roleWanted:"native"), CFEqual(current,field),
            valid() else { return stopped }
    }
    progress("Typing in " + (app.localizedName ?? "the app") + "…")
    var reason: VisibleInput.Stop = .target
    guard await LiveInput.type(query,into:field,root:root,
                               replacingNativeSearch:original, onStop:{ reason = $0 },valid:valid) else {
      timing.cowork(0,action:"native_input_" + reason.rawValue,since:started)
      switch reason {
      case .timeout: return "Couldn’t confirm the text. Check the search field."
      case .rejected: return "The app refused typing in this field."
      case .selection, .text: return "The text or selection changed. Typing stopped."
      case .target: return stopped
      }
    }
    timing.cowork(1,action:"native_typed",since:started)
    return nil
  }
}
