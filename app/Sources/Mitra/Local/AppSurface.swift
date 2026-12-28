import AppKit
import Carbon.HIToolbox
import MitraCore

/// Browser input uses verified page origins. Native search can request local toolbar label matching.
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
    NSWorkspace.shared.urlsForApplications(toOpen:VisibleInput.home).contains {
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

  // Chromium can have hundreds of toolbar and tab controls before the page.
  // Follow focus up first. Do not accept fields inside a nested web frame.
  private static func focusedPage(_ root:AXUIElement) -> AXUIElement? {
    var node = element(root,"AXFocusedUIElement")
    var page:AXUIElement?
    for _ in 0..<32 {
      guard let item = node else { return nil }
      let role = MacControls.attr(item,"AXRole") as? String
      if role == "AXWebArea" {
        guard page == nil else { return nil }
        page = item
      }
      if role == "AXWindow" { return page }
      node = element(item,"AXParent")
    }
    return nil
  }

  private static func pageURL(_ item:AXUIElement,window:AXUIElement) -> URL? {
    address(item,"AXURL") ?? address(window,"AXDocument")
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
        if roleWanted == "form" && label(item).contains("search") { return item }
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

  private struct Submit {
    let item: AXUIElement
    let frame: CGRect
    let option: SearchSelection.Option
  }

  private static func submits(_ field:AXUIElement, area:CGRect) -> [Submit] {
    guard let parent = element(field,"AXParent"), let input = MacControls.frame(field) else { return [] }
    // Chromium sometimes puts the text area inside a wrapper separate from
    // the submit button. Search siblings up to the nearest form, never the page.
    var queue = MacControls.children(parent).map { ($0,0) }, index = 0
    var group = parent
    for _ in 0..<3 {
      guard let outer = element(group,"AXParent"),
            let role = MacControls.attr(outer,"AXRole") as? String,
            ["AXGroup","AXForm","AXGenericElement"].contains(role) else { break }
      queue.append(contentsOf:MacControls.children(outer).filter { !CFEqual($0,group) }.prefix(12).map { ($0,1) })
      group = outer
      if role == "AXForm" || (MacControls.attr(outer,"AXSubrole") as? String) == "AXLandmarkSearch" { break }
    }
    var matches = [Submit]()
    while index < queue.count, index < 48 {
      let (candidate,depth) = queue[index]
      index += 1
      let role = MacControls.attr(candidate,"AXRole") as? String
      if depth < 4, role == "AXGroup" || role == "AXGenericElement" || role == "AXForm" {
        queue.append(contentsOf:MacControls.children(candidate).prefix(16).map { ($0,depth+1) })
      }
      guard role == "AXButton", MacControls.attr(candidate,"AXEnabled") as? Bool != false,
            MacControls.attr(candidate,"AXHidden") as? Bool != true,
            let rect = MacControls.frame(candidate), area.intersects(rect) else { continue }
      let names = ["AXTitle","AXDescription","AXLabel","AXHelp","AXValue"].compactMap {
        (MacControls.attr(candidate,$0) as? String)?.lowercased().trimmingCharacters(in:.whitespacesAndNewlines)
      }
      guard names.contains(where:{ ["search","submit search","search the web"].contains($0) }),
            !names.contains(where:{ $0.contains("clear") || $0.contains("ask") || $0.contains("suggest") }),
            !matches.contains(where:{CFEqual($0.item,candidate)}) else { continue }
      let distance = hypot(rect.midX-input.maxX,rect.midY-input.midY)
      guard distance.isFinite, distance < 1200 else { continue }
      matches.append(Submit(item:candidate,frame:rect,option:.init(sameParent:depth == 0,
        sameRow:rect.maxY > input.minY && rect.minY < input.maxY,distance:Int(distance))))
    }
    return matches
  }

  private static func focused(_ field:AXUIElement, root:AXUIElement) -> Bool {
    guard let current = element(root,"AXFocusedUIElement") else { return false }
    return CFEqual(current,field)
  }

  /// Form submit only. Never send Return to the global event stream or
  /// retry a press that could already have submitted a search.
  private static func submitWithReturn(pid:pid_t, field:AXUIElement, root:AXUIElement, valid:()->Bool) -> Bool {
    guard let down = CGEvent(keyboardEventSource:nil,virtualKey:CGKeyCode(kVK_Return),keyDown:true),
          let up = CGEvent(keyboardEventSource:nil,virtualKey:CGKeyCode(kVK_Return),keyDown:false),
          valid(), focused(field,root:root), !IsSecureEventInputEnabled(),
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
                     resolve: (@MainActor ([SearchSelection.Option]) async -> Int?)? = nil,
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
      if web {
        // Open only a blank form. The query never travels in a launch URL.
        app = try await NSWorkspace.shared.open([VisibleInput.home],withApplicationAt:url,configuration:config)
      } else {
        app = try await NSWorkspace.shared.openApplication(at:url,configuration:config)
      }
    } catch { return "Couldn’t open the app." }
    guard app.bundleIdentifier == bundle,
          app.bundleURL?.resolvingSymlinksInPath().path == url.resolvingSymlinksInPath().path else { return stopped }
    await reveal(app,hidden:hidden,menu:false)
    let root = AXUIElementCreateApplication(app.processIdentifier)
    AXUIElementSetMessagingTimeout(root,0.15)
    func safe() -> Bool { current(app,hidden) && AXIsProcessTrusted() && !IsSecureEventInputEnabled() }
    guard safe() else { return stopped }
    if web && (bundle.lowercased().contains("brave") || bundle.lowercased().contains("chrome")) {
      AXUIElementSetAttributeValue(root,"AXEnhancedUserInterface" as CFString,kCFBooleanTrue)
    }
    progress("Finding the search field…")
    let deadline = ContinuousClock.now + .seconds(web ? 10 : 3)
    var failure = "web_window_missing"
    // Safari can expose the preceding tab during navigation, then replace
    // its HTML field on hydration. Require an unchanged, empty target.
    var observed: (window:AXUIElement, page:AXUIElement, field:AXUIElement, frame:CGRect, since:ContinuousClock.Instant)?
    func settled(_ window:AXUIElement, _ page:AXUIElement, _ field:AXUIElement) -> Bool {
      guard let frame = MacControls.frame(field), !frame.isEmpty,
            MacControls.attr(field,"AXValue") as? String == "" else {
        observed = nil
        return false
      }
      guard bundle == "com.apple.Safari" else { return true }
      if let prior = observed, CFEqual(window,prior.window), CFEqual(page,prior.page),
         CFEqual(field,prior.field), frame == prior.frame {
        return ContinuousClock.now >= prior.since + .milliseconds(400)
      }
      observed = (window,page,field,frame,.now)
      return false
    }
    var toolbarChecks = 0
    var nativeWindow: AXUIElement?
    var found:(AXUIElement,AXUIElement?,AXUIElement)?
    while safe(), ContinuousClock.now < deadline {
      if let window = element(root,"AXFocusedWindow") {
        if web {
          failure = "web_page_missing"
          if let page = focusedPage(root) ?? locate(window,roleWanted:"web") {
            let source = pageURL(page,window:window)
            failure = source == nil ? "web_no_origin" : "web_wrong_origin"
            if VisibleInput.trusted(source) {
              failure = "web_field_missing"
              if let focus = element(root,"AXFocusedUIElement"),
                 ["AXTextArea","AXTextField","AXComboBox"].contains(MacControls.attr(focus,"AXRole") as? String ?? ""),
                 let parentPage = focusedPage(root), CFEqual(parentPage,page),
                 (label(focus).contains("search") || label(focus).contains("duckduckgo")) {
                if settled(window,page,focus) { found = (window,page,focus); break }
              } else if let field = locate(page,roleWanted:"form"), settled(window,page,field) {
                found = (window,page,field); break
              }
            }
          }
        } else {
          if let nativeWindow, !CFEqual(nativeWindow,window) { return stopped }
          guard MacControls.attr(window,"AXSubrole") as? String == "AXStandardWindow",
                MacControls.attr(window,"AXModal") as? Bool != true,
                (MacControls.attr(window,"AXSheets") as? [AXUIElement] ?? []).isEmpty else { return stopped }
          if let field = locate(window,roleWanted:"native") {
            found = (window,nil,field); break
          }
          if toolbarChecks < 4 {
            toolbarChecks += 1
            nativeWindow = window
            let expansion = await NamedControlTarget.expandSearch(in:window,app:app,settings:settings,allowLookup:toolbarChecks == 4) {
              guard safe(), let current = element(root,"AXFocusedWindow"), CFEqual(current,window),
                    (MacControls.attr(window,"AXSheets") as? [AXUIElement] ?? []).isEmpty else { return false }
              return locate(window,roleWanted:"native") == nil
            }
            if expansion == .stopped { return stopped }
            if expansion == .attempted { toolbarChecks = 4 }
          }
        }
      }
      try? await Task.sleep(for:.milliseconds(135))
    }
    guard safe() else { return stopped }
    guard let (window,page,field) = found, let rect = MacControls.frame(field),
          let area = MacControls.frame(window), area.contains(CGPoint(x:rect.midX,y:rect.midY)) else {
      timing.cowork(0,action:web ? failure : "native_field_missing",since:started)
      return web ? "Couldn’t identify the DuckDuckGo search field." : "Open a visible search field in the app and try again."
    }
    func sameWindow() -> Bool {
      guard safe(), let active = element(root,"AXFocusedWindow"), CFEqual(active,window) else { return false }
      return true
    }
    func valid() -> Bool {
      guard sameWindow() else { return false }
      if let page { return VisibleInput.trusted(pageURL(page,window:window)) }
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
    switch VisibleInput.searchField(original,query:query,web:web) {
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
      timing.cowork(0,action:web ? "web_field_changed" : "native_field_changed",since:started)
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
                               safariPID:web && bundle == "com.apple.Safari" ? app.processIdentifier : nil,
                               replacingNativeSearch:original, onStop:{ reason = $0 },valid:valid) else {
      timing.cowork(0,action:(web ? "web_input_" : "native_input_") + reason.rawValue,since:started)
      switch reason {
      case .timeout: return "Couldn’t confirm the text. Check the search field."
      case .rejected: return "The app refused typing in this field."
      case .selection, .text: return "The text or selection changed. Typing stopped."
      case .target: return stopped
      }
    }
    timing.cowork(1,action:web ? "web_typed" : "native_typed",since:started)
    guard web else { return nil }
    func formReady() -> Bool {
      valid() && focused(field,root:root) && MacControls.attr(field,"AXValue") as? String == query
    }
    progress("Finding Search…")
    var candidates = [Submit]()
    for _ in 0..<7 {
      try? await Task.sleep(for:.milliseconds(105))
      guard formReady() else { return stopped }
      let found = submits(field,area:area)
      if !found.isEmpty, found.count == candidates.count,
         zip(found,candidates).allSatisfy({CFEqual($0.item,$1.item) && $0.frame == $1.frame}) {
        candidates = found
        break
      }
      candidates = found
    }
    // The suggestions panel can expose a second button with the same name.
    // Send only relative geometry to Sarvam, never page labels or contents.
    let inline = candidates.filter { $0.option.sameRow }
    var button = inline.count == 1 ? inline.first : nil
    if candidates.count > 1, candidates.count <= 6, let resolve {
      progress("Checking the search controls…")
      if let choice = await resolve(candidates.map(\.option)), candidates.indices.contains(choice),
         candidates[choice].option.sameRow {
        button = candidates[choice]
        timing.cowork(1,action:"web_model_choice",since:started)
      }
    }
    guard formReady() else { return stopped }
    if let button {
      progress("Selecting Search…")
      await MitraPointer.shared.show(button.frame)
      guard formReady(), submits(field,area:area).contains(where:{
        CFEqual($0.item,button.item) && $0.frame == button.frame && $0.option.sameRow
      }), formReady() else { return stopped }
      let action = AXUIElementPerformAction(button.item,"AXPress" as CFString)
      guard action == .success || action == .cannotComplete else { return stopped }
      MitraPointer.shared.didPress()
      timing.cowork(1,action:"web_pressed",since:started)
    } else {
      progress("Pressing Return in Search…")
      guard let frame = MacControls.frame(field) else { return stopped }
      await MitraPointer.shared.show(frame)
      guard submitWithReturn(pid:app.processIdentifier,field:field,root:root,valid:formReady) else { return stopped }
      MitraPointer.shared.didPress()
      timing.cowork(1,action:"web_return",since:started)
    }
    progress("Checking the search…")
    let end = ContinuousClock.now + .seconds(8)
    while sameWindow(), ContinuousClock.now < end {
      let next = focusedPage(root) ?? locate(window,roleWanted:"web")
      let document = address(window,"AXDocument")
      if VisibleInput.trusted(document,result:query) ||
          VisibleInput.trusted(next.flatMap { address($0,"AXURL") },result:query) {
        timing.cowork(1,action:"web_verified",since:started)
        return nil
      }
      try? await Task.sleep(for:.milliseconds(145))
    }
    return "Couldn’t verify the search. Check the browser."
  }
}
