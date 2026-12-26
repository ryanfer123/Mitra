import Foundation
import Vision

public enum LocalScreen: Equatable, Sendable {
  case explain
  case point(String)

  public init?(_ command: String) {
    let line = command.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
    // Match only direct requests. A translation, quotation or a question about
    // permissions must never start a local display read.
    let phrase = line.lowercased().replacingOccurrences(of: "’", with: "'")
    if phrase.wholeMatch(of: /(?:please )?(?:(?:explain|summari[sz]e|describe) (?:my|this) screen|(?:(?:explain|summari[sz]e|describe) )?what(?:'s| is) on my screen)(?: right now| now)?/) != nil {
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

  /// Quartz window and display frames both use a top-left origin, including on external displays.
  public static func onDisplay(_ words: [FoundWords], window: CGRect, display: CGRect) -> [FoundWords] {
    guard !window.isEmpty, !display.isEmpty else { return [] }
    return words.compactMap { word in
      let r = word.box
      let box = CGRect(x: window.minX + window.width * r.minX / 1000,
                       y: window.minY + window.height * r.minY / 1000,
                       width: window.width * r.width / 1000, height: window.height * r.height / 1000)
        .intersection(display)
      guard !box.isEmpty else { return nil }
      return FoundWords(box: CGRect(x: (box.minX - display.minX) * 1000 / display.width,
                                    y: (box.minY - display.minY) * 1000 / display.height,
                                    width: box.width * 1000 / display.width,
                                    height: box.height * 1000 / display.height), alone: word.alone)
    }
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
