import Foundation

/// Human-authored navigation only. A label is never a selector or a menu path.
public struct NamedControl: Equatable, Sendable {
  public let app: String
  public let label: String
  private let tabOnly: Bool

  private static let navigation = [
    "Home", "Search", "Library", "Favorites", "Favourites", "Recents", "Browse",
    "Discover", "History", "Downloads", "Bookmarks", "Overview", "Albums", "Photos", "Collections",
    "Artists", "Songs", "Playlists", "Podcasts", "Radio", "Explore", "Today",
    "Inbox", "All", "American English", "British English", "CPU", "Memory", "Energy",
    "Disk", "Network"
  ]
  // Only these labels can name standalone navigation buttons. Other labels
  // require a selectable tab or radio button, never a general-purpose button.
  private static let toolbar = Set(["Home", "Search", "Library", "Favorites", "Favourites",
                                    "Recents", "Browse", "Discover", "Overview", "Explore"])
  private static let reserved = Set(MacPlan.apps.keys.map(AppCatalog.canonical)).union([
    "mitra", "terminal", "iterm", "iterm2", "ghostty", "alacritty", "warp", "kitty",
    "wezterm", "hyper", "loginwindow", "systemsettings", "systempreferences", "keychainaccess"
  ])

  public init?(_ text: String) {
    guard text.count <= 180, MacPlan.plain(text) else { return nil }
    let line = AppRequest.command(Cowork.task(text))
    let name: String
    let control: String
    if let m = line.wholeMatch(of: /(?i)(?:open|launch|bring up|switch to) (.{1,64}?)(?:,? (?:and then|then|and) |, )(?:please )?(?:click|select) (?:on )?(?:the |its )?([a-z ]+?)(?: (tab|button))?/) {
      name = String(m.1)
      control = String(m.2)
      tabOnly = m.3?.lowercased() == "tab"
    } else if let m = line.wholeMatch(of: /(?i)show (?:me )?(?:the )?([a-z ]+) tab in (.{1,64})/) {
      name = String(m.2)
      control = String(m.1)
      tabOnly = true
    } else { return nil }

    let unbranded = name.replacingOccurrences(of:#"(?i)^(?:the |my )?apple "#,with:"",options:.regularExpression)
    guard name.wholeMatch(of: /[\p{L}\p{N}][\p{L}\p{M}\p{N} .+_’'()\-]*/) != nil,
          MacPlan.safe(name),
          !name.contains(/(?i)\b(?:and|then|or|instead|never|without|except|not|don't|don’t|open|close|quit|select|click|press|launch|type|search|in|to|on|via|terminal)\b/),
          !Self.reserved.contains(AppCatalog.canonical(unbranded)),
          let known = Self.navigation.first(where: { $0.lowercased() == control.lowercased() }) else { return nil }
    app = name
    label = known
  }

  public func matches(title: String?, description: String?) -> Bool {
    let names = [title, description].compactMap { $0 }.map {
      $0.split(whereSeparator: \.isWhitespace).joined(separator:" ").lowercased()
    }.filter { !$0.isEmpty }
    return !names.isEmpty && names.allSatisfy { $0 == label.lowercased() }
  }

  public func permits(role: String, subrole: String?, inToolbar: Bool, inTabs: Bool,
                      pressableSegment: Bool = false, directSearchButton: Bool = false) -> Bool {
    guard inToolbar || inTabs else { return false }
    // AppKit can return an empty string instead of an absent subrole.
    let subrole = subrole?.isEmpty == true ? nil : subrole
    if subrole == "AXSearchButton" { return inToolbar && !tabOnly && role == "AXButton" && label == "Search" }
    if let subrole, ["AXCloseButton","AXMinimizeButton","AXZoomButton","AXFullScreenButton",
                     "AXSecureTextField","AXSortButton","AXCancelButton","AXDefaultButton"].contains(subrole) {
      return false
    }
    // Native toolbar segments may use app-specific subroles. Require the
    // actual press action and a readable selection state for those segments.
    if inToolbar && pressableSegment && role == "AXRadioButton" { return true }
    if inToolbar && !inTabs && directSearchButton && role == "AXButton" && label == "Search" && !tabOnly {
      return true
    }
    let toolbarButton = inToolbar && role == "AXButton" && subrole == "AXToolbarButton"
    guard subrole == nil || subrole == "AXTabButton" || subrole == "AXUnknown" || toolbarButton else { return false }
    if role == "AXRadioButton" || role == "AXTab" { return true }
    guard role == "AXButton" else { return false }
    if subrole == "AXTabButton" { return true }
    return !tabOnly && inToolbar && !inTabs && Self.toolbar.contains(label)
  }

  public static func permits(bundleID: String) -> Bool {
    !bundleID.isEmpty && !isTerminal(bundleID:bundleID.lowercased()) &&
    MacPlan.allowed(bundleID, excluding:[]) == nil &&
    !["app.mitra.mac","com.apple.systempreferences","com.apple.keychainaccess","com.apple.loginwindow"].contains(bundleID.lowercased())
  }
}
