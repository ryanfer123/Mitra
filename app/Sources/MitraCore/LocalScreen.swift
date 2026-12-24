import Foundation
import Vision

public enum LocalScreen: Equatable, Sendable {
  case explain
  case point(String)

  public init?(_ command: String) {
    let line = command.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
    if ["explain my screen", "explain this screen", "summarize my screen", "summarise my screen"].contains(line.lowercased()) {
      self = .explain
      return
    }
    for prefix in ["point to ", "circle the words ", "find on screen "] where line.lowercased().hasPrefix(prefix) {
      let target = String(line.dropFirst(prefix.count)).trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
      guard !target.isEmpty, target.count <= 80 else { return nil }
      self = .point(target)
      return
    }
    return nil
  }

  public static func marks(_ matches: [FoundWords], display: CGSize) -> [ScreenMark] {
    guard display.width > 0, display.height > 0 else { return [] }
    let exact = matches.filter(\.alone)
    return (exact.isEmpty ? matches : exact).prefix(5).compactMap { match in
      let r = match.box.insetBy(dx: -9000/display.width, dy: -6000/display.height)
        .intersection(CGRect(x: 0, y: 0, width: 1000, height: 1000))
      guard !r.isEmpty else { return nil }
      return ScreenMark(x:r.minX,y:r.minY,width:r.width,height:r.height)
    }
  }
}
