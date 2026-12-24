// Browser tabs in Chrome, Brave and Safari: list them, switch to one, close one.
//
// Where it fits: ActionRunner calls these for tabs, goToTab and closeTab. Only browsers that are already
// open are asked; none is ever started just to look. Chrome and Brave leave out private windows. The
// scripts are fixed text with the browser's id written in by this file, never by the AI; window and
// tab numbers are passed as arguments. TabMatch.swift (MitraCore) reads the lines and finds the tab.

import AppKit
import MitraCore

@MainActor
enum BrowserTabs {
  private struct Browser {
    let name: String
    let id: String
    /// Chrome and Brave give tabs an id and say which windows are private. Safari does neither.
    let chromium: Bool
  }

  private static let browsers = [
    Browser(name: "Chrome", id: "com.google.Chrome", chromium: true),
    Browser(name: "Brave", id: "com.brave.Browser", chromium: true),
    Browser(name: "Safari", id: "com.apple.Safari", chromium: false),
  ]

  static func all() async -> Found<[BrowserTab]> {
    var tabs: [BrowserTab] = []
    var refused: ActionResult?
    for browser in browsers where !NSRunningApplication.runningApplications(withBundleIdentifier: browser.id).isEmpty {
      let ran = await ScriptRunner.run(listScript(browser), arguments: [], limit: .seconds(30))
      if ran.status == .done { tabs += readTabs(ran.text ?? "", browser: browser.name) } else if ran.status == .notAllowed { refused = ran }
    }
    if tabs.isEmpty, let refused { return .missing(refused) }
    return .found(tabs)
  }

  static func show(_ tab: BrowserTab) async -> Bool { await act(on: tab, close: false) }
  static func close(_ tab: BrowserTab) async -> Bool { await act(on: tab, close: true) }

  private static func act(on tab: BrowserTab, close: Bool) async -> Bool {
    guard let browser = browsers.first(where: { $0.name == tab.browser }) else { return false }
    var target = tab
    if !browser.chromium {
      // Safari tabs have no id, only a place in their window, and tabs may have moved while the card
      // waited. Look again and act only on the tab with the same title and site.
      let now = await ScriptRunner.run(listScript(browser), arguments: [], limit: .seconds(30))
      guard now.status == .done else { return false }
      let found = readTabs(now.text ?? "", browser: browser.name)
      guard let same = sameSafariTab(tab, in: found) else { return false }
      target = same
    }
    let ran = await ScriptRunner.run(actScript(browser, close: close), arguments: [String(target.window), String(target.tab)], limit: .seconds(30))
    return ran.status == .done && ran.text?.contains("ok") == true
  }

  // ---- the scripts ----

  // A tab character inside "tell application" would mean the browser's own "tab" class, so the
  // separators are made before the tell block.
  private static func listScript(_ browser: Browser) -> String {
    if browser.chromium {
      return """
        set sep to ASCII character 9
        set nl to ASCII character 10
        set out to ""
        tell application id "\(browser.id)"
          repeat with w in windows
            try
              if mode of w is not "incognito" then
                set wid to id of w
                repeat with t in tabs of w
                  set out to out & wid & sep & (id of t) & sep & (title of t) & sep & (URL of t) & nl
                end repeat
              end if
            end try
          end repeat
        end tell
        return out
        """
    }
    return """
      set sep to ASCII character 9
      set nl to ASCII character 10
      set out to ""
      tell application id "\(browser.id)"
        repeat with w in windows
          try
            set wid to id of w
            set i to 1
            repeat with t in tabs of w
              set out to out & wid & sep & i & sep & (name of t) & sep & (URL of t) & nl
              set i to i + 1
            end repeat
          end try
        end repeat
      end tell
      return out
      """
  }

  private static func actScript(_ browser: Browser, close: Bool) -> String {
    if browser.chromium {
      let act = close ? "close t" : "set active tab index of w to i\n            set index of w to 1\n            activate"
      return """
        on run argv
          set wid to (item 1 of argv) as integer
          set tid to (item 2 of argv) as integer
          tell application id "\(browser.id)"
            repeat with w in windows
              if id of w is wid then
                set i to 1
                repeat with t in tabs of w
                  if id of t is tid then
                    \(act)
                    return "ok"
                  end if
                  set i to i + 1
                end repeat
              end if
            end repeat
          end tell
          return "gone"
        end run
        """
    }
    let act = close ? "close tab i of w" : "set current tab of w to tab i of w\n          set index of w to 1\n          activate"
    return """
      on run argv
        set wid to (item 1 of argv) as integer
        set i to (item 2 of argv) as integer
        tell application id "\(browser.id)"
          repeat with w in windows
            if id of w is wid then
              if i > (count of tabs of w) then return "gone"
              \(act)
              return "ok"
            end if
          end repeat
        end tell
        return "gone"
      end run
      """
  }
}
