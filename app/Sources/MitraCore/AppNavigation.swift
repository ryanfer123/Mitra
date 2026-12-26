import Foundation

/// Commands with a standard, non-destructive meaning across Mac apps. No
/// coordinates, shortcut injection, editing, or command text supplied by a model.
public enum AppNavigation: String, Equatable, Sendable {
  case settings = "Settings", about = "About", zoomIn = "Zoom In", zoomOut = "Zoom Out", actualSize = "Actual Size"

  public static func parse(_ text: String) -> (String, Self)? {
    let line = AppRequest.command(text)
    guard let m = line.wholeMatch(of: /(?i)(?:open|launch|bring up|switch to) (.{1,64}?)(?:,? (?:and then|and|then) |, )(?:please )?(?:(?:open|show|go to|select) (?:its |the |me )?)?(settings|preferences|about|zoom in|zoom out|actual size)/),
          !m.1.contains(/(?i)\b(?:and|then|instead|without|never|not|to)\b/) else { return nil }
    let command: Self
    switch m.2.lowercased() {
    case "settings","preferences": command = .settings
    case "about": command = .about
    case "zoom in": command = .zoomIn
    case "zoom out": command = .zoomOut
    default: command = .actualSize
    }
    return (String(m.1),command)
  }

  public var menuID: String {
    self == .settings || self == .about ? "com.apple.menu.application" : "com.apple.menu.view"
  }
  /// Many SwiftUI and third-party apps omit standard menu identifiers.
  /// Never search for a matching action across unrelated menus.
  public func matchesMenu(identifier: String?, title: String?, appName: String) -> Bool {
    let expected = self == .settings || self == .about ? appName : "View"
    guard let title, !title.isEmpty else { return identifier == menuID }
    return title.caseInsensitiveCompare(expected) == .orderedSame
  }

  public func matches(title:String, appName:String) -> Bool {
    let label = title.trimmingCharacters(in:CharacterSet(charactersIn:" .…")).lowercased()
    switch self {
    case .about: return label == "about " + appName.lowercased()
    case .settings: return label == "settings" || label == "preferences"
    default: return label == rawValue.lowercased()
    }
  }
}
