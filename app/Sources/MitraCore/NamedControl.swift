import Foundation

/// Human-authored navigation only. A label is never a selector or a menu path.
public struct NamedControl: Equatable, Sendable {
  public let app: String
  public let label: String
  public let tabOnly: Bool
  public let customTab: Bool
  public enum Side: String, Sendable { case left, right, top, bottom }
  public let side: Side?
  public var destination:String {
    guard let side else { return label }
    return label + (side == .top || side == .bottom ? " at the " : " on the ") + side.rawValue
  }

  /// Scope a named target, never infer an action from position alone. AX
  /// coordinates start at the top left, even on a secondary display.
  public func includes(_ rect:CGRect, in window:CGRect) -> Bool {
    guard let side else { return true }
    guard !rect.isEmpty, window.contains(rect) else { return false }
    switch side {
    case .left: return rect.maxX <= window.midX
    case .right: return rect.minX >= window.midX
    case .top: return rect.maxY <= window.midY
    case .bottom: return rect.minY >= window.midY
    }
  }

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
    var line = AppRequest.command(Cowork.task(text))
    if let position = line.firstMatch(of: /(?i) (?:on|at) the (left|right|top|bottom)(?: side)?$/) {
      side = Side(rawValue:position.1.lowercased())
      line = String(line[..<position.range.lowerBound])
    } else { side = nil }
    let name: String
    let control: String
    if let m = line.wholeMatch(of: /(?i)(?:open|launch|bring up|switch to) (.{1,64}?)(?:,? (?:and then|then|and) |, )(?:please )?(click|select|go to|switch to) (?:on )?(?:the |its )?([\p{L}\p{M}\p{N} ’'\-]+?)(?: (tab|button|icon))?/) {
      name = String(m.1)
      control = String(m.3)
      tabOnly = m.4?.lowercased() == "tab"
      if !tabOnly && m.2.lowercased() == "switch to" { return nil }
    } else if let m = line.wholeMatch(of: /(?i)show (?:me )?(?:the )?([\p{L}\p{M}\p{N} ’'\-]+) tab in (.{1,64})/) {
      name = String(m.2)
      control = String(m.1)
      tabOnly = true
    } else if let m = line.wholeMatch(of: /(?i)in (.{1,64}?),? (?:go to|switch to|select|click) (?:on )?(?:the )?([\p{L}\p{M}\p{N} ’'\-]+?)(?: (tab|button|icon))?/) {
      name = String(m.1)
      control = String(m.2)
      tabOnly = m.3?.lowercased() == "tab"
    } else { return nil }

    let unbranded = name.replacingOccurrences(of:#"(?i)^(?:the |my )?apple "#,with:"",options:.regularExpression)
    guard name.wholeMatch(of: /[\p{L}\p{N}][\p{L}\p{M}\p{N} .+_’'()\-]*/) != nil,
          MacPlan.safe(name),
          !name.contains(/(?i)\b(?:and|then|or|instead|never|without|except|not|don't|don’t|open|close|quit|select|click|press|launch|type|search|in|to|on|via|terminal)\b/),
          !Self.reserved.contains(AppCatalog.canonical(unbranded)) else { return nil }
    app = name
    if let known = NavigationVocabulary.resolve(control,literal:tabOnly) {
      label = known
      customTab = false
    } else {
      // A name outside the vocabulary must be an explicit, short tab name.
      // It can never authorize a toolbar action or an ordinary radio group.
      guard tabOnly, MacPlan.safe(control), control.count <= 42,
            control.wholeMatch(of:/[\p{L}\p{N}][\p{L}\p{M}\p{N}’'\-]*(?: [\p{L}\p{N}][\p{L}\p{M}\p{N}’'\-]*){0,4}/) != nil,
            !control.contains(/(?i)\b(?:and|then|or|not|never|without|instead|open|select|click|press|type|launch|quit|close|save|edit|change|move|new|create|add|cancel|accept|reject|start|stop|run|play|record|upload|download|post|connect|settings|preferences|permissions|privacy|account|billing|button|tab|first|last|next|previous)\b/) else { return nil }
      label = control
      customTab = true
    }
  }

  public func matches(title: String?, description: String?) -> Bool {
    let names = [title, description].compactMap { $0 }.map {
      $0.split(whereSeparator: \.isWhitespace).joined(separator:" ").lowercased()
    }.filter { !$0.isEmpty }
    return !names.isEmpty && names.allSatisfy { $0 == label.lowercased() }
  }

  public enum Evidence: Equatable { case named, unnamed, conflict }

  /// A tooltip is useful for an icon-only tab. Accept only a complete
  /// navigation phrase, never a substring of a different action.
  public func evidence(title:String, description:String, linkedLabel:String, help:String,
                       identifier:String = "", actionDescription:String = "") -> Evidence {
    let names = [title,description,linkedLabel].filter { !$0.isEmpty }
    let expected = label.lowercased()
    let phrases = [expected,"show " + expected,"go to " + expected,"switch to " + expected,
                   "show the " + expected + " tab","open " + expected,"show " + expected + " field",
                   "show " + expected + " bar","show the " + expected + " field"]
    func normalized(_ value:String) -> String {
      value.lowercased().trimmingCharacters(in:.whitespacesAndNewlines)
        .replacingOccurrences(of:#"\s*\(?(?:⌘|cmd\+|command\+)f\)?$"#,with:"",options:.regularExpression)
    }
    let searchHints = ["find","find…","find...","show find bar","open search field","open search bar","focus search field"]
    let hints = [help,actionDescription].map(normalized).filter { !["","press","click","select","press button"].contains($0) }
    guard hints.allSatisfy({ phrases.contains($0) || (expected == "search" && searchHints.contains($0)) }) else { return .conflict }
    if names.allSatisfy({ matches(title:$0,description:nil) }) && !names.isEmpty { return .named }
    // Only a corroborating functional hint can disambiguate artwork.
    // An arbitrary identifier, a destructive hint, or a bare glyph is never a command.
    let symbol = NavigationVocabulary.symbols[label] ?? []
    let glyphs = symbol + (label == "Search" ? ["magnifyingglass.circle","magnifyingglass.circle.fill","🔍","🔎","magnifying glass"] : [])
    if !names.isEmpty {
      guard !customTab, !hints.isEmpty, names.allSatisfy({ glyphs.contains($0.lowercased()) ||
        matches(title:$0,description:nil) }) else { return .conflict }
    }
    if !hints.isEmpty { return .named }
    if !identifier.isEmpty && !MacPlan.safe(identifier) { return .conflict }
    return .unnamed
  }

  /// Some native toolbar items are published as plain buttons with no
  /// name, help or subrole. Only direct search candidates can be evaluated
  /// visually, never arbitrary action buttons or items with unrelated IDs.
  public func visualSearchCandidate(role:String, subrole:String, identifier:String,
                                    direct:Bool, inTabs:Bool) -> Bool {
    guard direct, !inTabs, role == "AXButton", label == "Search", !tabOnly,
          ["","AXToolbarButton","AXUnknown"].contains(subrole) else { return false }
    return ["","search","find","searchbutton","searchfield","showsearch","findbutton"]
      .contains(identifier.lowercased())
  }

  public func permits(role: String, subrole: String?, inToolbar: Bool, inTabs: Bool,
                      pressableSegment: Bool = false, directSearchButton: Bool = false, inTabGroup: Bool = false) -> Bool {
    guard inToolbar || inTabs else { return false }
    // AppKit can return an empty string instead of an absent subrole.
    let subrole = subrole?.isEmpty == true ? nil : subrole
    if customTab {
      guard inTabs, inTabGroup, pressableSegment, subrole == nil || subrole == "AXTabButton" else { return false }
      return role == "AXTab" || role == "AXRadioButton" || (role == "AXButton" && subrole == "AXTabButton")
    }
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
