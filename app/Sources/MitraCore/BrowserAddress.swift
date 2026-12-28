import Foundation

/// The browser's address field must be outside the page, including when a
/// Chromium accessibility proxy doesn't provide a usable parent chain.
public enum BrowserAddress {
  public static func recognizes(_ name:String) -> Bool {
    name.lowercased().contains(/address|location bar|urlbar|omnibox|smart search|search or enter|search or type|search .{1,50} or type a url/)
  }

  public static func isEmpty(value:String?, characters:Int?, selection:CFRange?) -> Bool {
    if let value, !value.isEmpty { return false }
    if let characters, characters != 0 { return false }
    if let selection, selection.length != 0 || selection.location != 0 { return false }
    // An absent AXValue is different from an empty string. Only accept it
    // with both an explicit character count and a caret at the origin.
    return value != nil || (characters == 0 && selection != nil)
  }

  public static func container(_ role:String) -> Bool {
    ["AXGroup","AXToolbar","AXSplitGroup","AXLayoutArea"].contains(role)
  }

  /// Whitelist the complete downward path. A page or sidebar with its own
  /// "Address and search bar" must never be used as browser chrome.
  public static func toolbarPath(_ roles:[String]) -> Bool {
    roles.count <= 12 && roles.contains("AXToolbar") &&
      roles.allSatisfy(container)
  }
}
