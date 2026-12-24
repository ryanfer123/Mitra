// What Mitra has on the screen right now, as the AI is told about it with each question.
//
// Where it fits: Mitra has three kinds of floating windows, each with its own class in the app. The AI
// needs one list of all of them, or "close that widget" makes no sense to it. WidgetDesk (the app) makes
// this list, turn.screen carries it, and helper/src/screen.ts turns it into one line of text.
//
//   window          class          id
//   a drawing       DrawingPanel   "drawing:1", "drawing:2" …   one per window of the answer
//   the video       VideoPanel     "video"
//   a build card    WidgetPanel    "build:owner/name"
//
// The same ids come back when the user asks for a change: see WidgetControl.swift.

import CoreGraphics
import Foundation

public struct OpenWidget: Codable, Equatable, Sendable {
  public var id: String
  /// The video's title, the repository, or the names of the blocks in a drawing's window.
  public var title: String?
  /// "playing" or "paused" for the video, "running", "passed" … for a build.
  public var state: String?
  public var size: WidgetSize
  /// In 0..1000 units of the captured display. Nil when the widget is on another display.
  public var box: ScreenAnchor?

  public init(id: String, title: String? = nil, state: String? = nil, size: WidgetSize, box: ScreenAnchor? = nil) {
    self.id = id
    // Counted as JavaScript counts, because the helper refuses the whole message when a title is too
    // long. A YouTube title in emoji is much longer there than Swift's own count says.
    self.title = title.flatMap { $0.isEmpty ? nil : String(decoding: $0.utf16.prefix(Self.longestTitle), as: UTF16.self) }
    self.state = state
    self.size = size
    self.box = box
  }

  /// The limit in helper/src/protocol.ts.
  static let longestTitle = 120
}

/// The part of `frame` (AppKit coordinates) that is on `display`, in the 0..1000 units the AI uses,
/// with 0,0 at the top left. Nil when hardly any of it is there.
public func boxOnDisplay(_ frame: CGRect, _ display: CGRect) -> ScreenAnchor? {
  let seen = frame.intersection(display)
  guard !seen.isNull, seen.width >= 40, seen.height >= 40, display.width > 0, display.height > 0 else { return nil }
  let unit = { (value: CGFloat, of: CGFloat) in (Double(value / of) * 1000).rounded() }
  return ScreenAnchor(
    x: unit(seen.minX - display.minX, display.width), y: unit(display.maxY - seen.maxY, display.height),
    width: unit(seen.width, display.width), height: unit(seen.height, display.height))
}
