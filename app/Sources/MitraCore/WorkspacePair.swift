import Foundation

/// The two app names come from a successful request, never from the frontmost windows.
public struct WorkspacePair: Equatable, Sendable {
  public let names: [String]
  public let thread: String
  public let date: Date

  public init?(names: [String], thread: String, date: Date = Date()) {
    guard names.count == 2, Set(names.map(AppCatalog.canonical)).count == 2 else { return nil }
    self.names = names
    self.thread = thread
    self.date = date
  }

  public func applying(_ edit: PairEdit, now: Date = Date()) -> [String]? {
    guard (0..<300).contains(now.timeIntervalSince(date)) else { return nil }
    var next = names
    switch edit {
    case .tile: break
    case .swap: next.swapAt(0, 1)
    case .replace(let target, let name):
      let index: Int
      if target == "left" { index = 0 }
      else if target == "right" { index = 1 }
      else if let found = names.firstIndex(where: { AppCatalog.canonical($0) == AppCatalog.canonical(target) }) { index = found }
      else { return nil }
      guard !names.contains(where: { AppCatalog.canonical($0) == AppCatalog.canonical(name) }) else { return nil }
      next[index] = name
    }
    return next
  }
}

public enum PairEdit: Equatable, Sendable {
  case tile, swap, replace(String, String)

  static func parse(_ input: String) -> Self? {
    let words = input.lowercased().replacingOccurrences(of: #"^(?:now |then |actually,? |please )+"#, with: "", options: .regularExpression)
    switch words {
    case "swap sides", "swap them", "swap their positions", "switch sides", "swap the windows", "swap the two windows", "switch their positions": return .swap
    case "put them side by side", "tile them", "tile both", "arrange them side by side", "put both side by side", "show them side by side": return .tile
    default: break
    }
    guard let m = words.wholeMatch(of: /(?:replace|swap) (?:the )?((?:left|right)(?: app| window| one| side)?) (?:with|for) ([\p{L}\p{N} .+’-]{1,52})/),
          !words.contains(/\b(?:and|then|do not|never|without|instead of|delete|send|run)\b/) else { return nil }
    let target = String(m.1).replacingOccurrences(of: #"^(left|right)(?: app| window| one| side)$"#, with: "$1", options: .regularExpression)
    return .replace(target, String(m.2))
  }
}
