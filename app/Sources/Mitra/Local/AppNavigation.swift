import AppKit
import Carbon.HIToolbox
import MitraCore

@MainActor enum NativeMenu {
  static func select(_ command:AppNavigation, in app:NSRunningApplication, url:URL, hidden:()->Set<String>) async -> Bool {
    guard let expected = Bundle(url:url)?.bundleIdentifier, app.bundleIdentifier == expected,
          app.bundleURL?.resolvingSymlinksInPath().path == url.resolvingSymlinksInPath().path,
          let name = app.localizedName, AXIsProcessTrusted() else { return false }
    // Electron often uses a short menu title and a longer About item.
    let bundle = Bundle(url: url)
    let names = Set([name, url.deletingPathExtension().lastPathComponent,
                     bundle?.object(forInfoDictionaryKey: "CFBundleName") as? String,
                     bundle?.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String].compactMap { $0 })
    let pid = app.processIdentifier
    let root = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(root,0.25)
    let deadline = ContinuousClock.now + .seconds(3)
    func ready() -> Bool {
      AppCatalog.permits(app.bundleIdentifier,excluding:hidden()) && !Task.isCancelled && !app.isTerminated && !IsSecureEventInputEnabled() &&
        NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
    }
    var opened: AXUIElement?
    var triedOpening = false
    defer {
      if let opened { AXUIElementPerformAction(opened, "AXCancel" as CFString) }
    }
    while !Task.isCancelled, !app.isTerminated, ContinuousClock.now < deadline {
      if IsSecureEventInputEnabled() { return false }
      if ready(), let bar = MacControls.attr(root, "AXMenuBar"),
         CFGetTypeID(bar) == AXUIElementGetTypeID() {
        let menus = MacControls.children(bar as! AXUIElement).filter {
          let identifier = MacControls.attr($0, "AXIdentifier") as? String
          let title = MacControls.attr($0, "AXTitle") as? String
          return names.contains { command.matchesMenu(identifier: identifier, title: title, appName: $0) }
        }
        guard menus.count <= 1 else { return false }
        if let heading = menus.first {
          let menu = MacControls.children(heading).first
          // Reveal the actual menu first so its item has a visible screen position.
          if !triedOpening {
            triedOpening = true
            if let rect = MacControls.frame(heading) {
              await MitraPointer.shared.show(rect)
              guard ready(), MacControls.frame(heading) == rect else { return false }
            }
            if ready(), AXUIElementPerformAction(heading, "AXPress" as CFString) == .success {
              MitraPointer.shared.didPress()
              opened = menu ?? heading
              try? await Task.sleep(for: .milliseconds(100))
              continue
            }
          }
          let items = menu.map(MacControls.children) ?? []
          let matches = items.filter {
            guard MacControls.attr($0, "AXRole") as? String == "AXMenuItem",
                  let label = MacControls.attr($0, "AXTitle") as? String else { return false }
            return names.contains { command.matches(title: label, appName: $0) }
          }
          guard matches.count <= 1 else { return false }
          if let item = matches.first, MacControls.attr(item, "AXEnabled") as? Bool == true {
            guard ready() else { return false }
            if opened != nil, let rect = MacControls.frame(item) {
              await MitraPointer.shared.show(rect)
              guard ready(), MacControls.frame(item) == rect,
                    MacControls.attr(item, "AXEnabled") as? Bool == true,
                    let current = MacControls.attr(item, "AXTitle") as? String,
                    names.contains(where: { command.matches(title:current, appName:$0) }),
                    menu.map(MacControls.children)?.contains(where: { CFEqual($0,item) }) == true else { return false }
            }
            if AXUIElementPerformAction(item, "AXPress" as CFString) == .success {
              MitraPointer.shared.didPress()
              opened = nil
              return true
            }
            // Never retry an action with an uncertain outcome.
            return false
          }
        }
      }
      try? await Task.sleep(for: .milliseconds(120))
    }
    return false
  }
}
