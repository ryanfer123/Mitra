// Small rules for the cards (news, photos, weather) and for the settings sent with `configure`.
//
// Where it fits: the helper sends each card's link as text (turn.source). AppController keeps them in a
// LinkBook. When the user clicks a card, the page only says "open number 3"; the link is looked up
// here and checked once more before the app opens it. Nothing the AI or a web page wrote is trusted.

import Foundation

/// The address to open for a click, or nil if it must not be opened.
/// Only http and https, only with a host, and the text must be a complete address as it stands.
public func openableLink(_ text: String) -> URL? {
  // `encodingInvalidCharacters: false` refuses text with spaces and other bad characters instead
  // of quietly repairing it.
  guard let url = URL(string: text, encodingInvalidCharacters: false),
    let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https",
    let host = url.host(percentEncoded: false), !host.isEmpty
  else { return nil }
  return url
}

/// Card number → link, for the whole run. Numbers are never reused, so a number always means the same
/// card. Only the newest `limit` are kept, so memory cannot grow without end.
public struct LinkBook: Sendable {
  public static let limit = 200

  private var links: [Int: String] = [:]
  /// Numbers in the order they were added, oldest first.
  private var order: [Int] = []

  public init() {}

  public var count: Int { links.count }

  public mutating func add(number: Int, url: String) {
    if links.updateValue(url, forKey: number) == nil { order.append(number) }
    while order.count > Self.limit { links[order.removeFirst()] = nil }
  }

  /// The link to open for this card, if it is known and safe.
  public func link(for number: Int) -> URL? {
    links[number].flatMap(openableLink)
  }
}

/// The Mac's region (such as "IN") only if it is exactly two capital letters A to Z.
public func cleanRegion(_ region: String?) -> String? {
  guard let region, region.utf8.count == 2, region.utf8.allSatisfy({ $0 >= 65 && $0 <= 90 }) else { return nil }
  return region
}

/// The city as typed in Settings: no spaces around it, at most 100 characters. May be empty.
public func cleanCity(_ text: String) -> String {
  String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(100))
}
