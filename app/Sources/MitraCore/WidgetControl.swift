// Rules for changing Mitra's own widgets by voice: "close the map", "put the video on the right",
// "make it bigger", "pause". Which widgets are meant, how big they get and where they go.
//
// Where it fits: the AI calls control_widgets (helper/src/abilities/widgets.ts), which reaches the app as
// app.do with a WidgetChange. WidgetDesk (the app) carries it out on the real windows. Everything here is
// plain arithmetic with no window in it, so it can be tested.
//
//   "make the video bigger" ──▶ WidgetChange(target: "video", action: .resize, size: .bigger)
//                                 ├─ widgetMatches("video", "video")      which windows?
//                                 └─ SizeChange.bigger.applied(to: .medium) == .large
//
// The TypeScript twin of WidgetChange is the "widgets" action of app.do in helper/src/protocol.ts.

import CoreGraphics
import Foundation

/// Where a widget can go. Unlike WindowSpot, it keeps its size there and never fills half the screen.
public enum WidgetSpot: String, Codable, CaseIterable, Sendable {
  case left, right, top, bottom, center, topLeft, topRight, bottomLeft, bottomRight
}

/// A new size, by name or one step from the present one.
public enum SizeChange: String, Codable, CaseIterable, Sendable {
  case small, medium, large, bigger, smaller

  /// `.bigger` on a large widget stays large. The caller tells the user that nothing changed.
  public func applied(to size: WidgetSize) -> WidgetSize {
    switch (self, size) {
    case (.small, _), (.smaller, .small), (.smaller, .medium): .small
    case (.medium, _), (.smaller, .large), (.bigger, .small): .medium
    case (.large, _), (.bigger, .medium), (.bigger, .large): .large
    }
  }
}

public struct WidgetChange: Codable, Equatable, Sendable {
  public enum Action: String, Codable, Sendable {
    case close, move, resize, pause, resume
  }

  /// An id from the list the AI gets ("drawing:2"), a kind ("drawing", "video", "build"), or "all".
  public var target: String
  public var action: Action
  /// For move: a side or corner …
  public var spot: WidgetSpot?
  /// … or a point on the captured display (0..1000 from the top left), for "put it here".
  public var at: WalkPoint?
  /// For resize.
  public var size: SizeChange?

  public init(target: String, action: Action, spot: WidgetSpot? = nil, at: WalkPoint? = nil, size: SizeChange? = nil) {
    self.target = target
    self.action = action
    self.spot = spot
    self.at = at
    self.size = size
  }

  private enum CodingKeys: String, CodingKey {
    case target, action = "do", spot, at, size
  }
}

/// Whether the user means this widget. "drawing" means every "drawing:…", but "build:me/app" never
/// means "build:me/app2".
public func widgetMatches(_ id: String, _ target: String) -> Bool {
  let (id, target) = (id.lowercased(), target.lowercased())
  return target == "all" || id == target || id.hasPrefix(target + ":")
}

/// Where a block of widgets goes.
public enum WidgetPlace: Equatable, Sendable {
  case spot(WidgetSpot)
  /// The middle of the block, in AppKit coordinates.
  case point(CGPoint)
}

/// New frames for widgets of these sizes, moved to one place together. They never lie on top of each
/// other: they fill a column from the top, then the next column to its right, and the whole block goes to
/// the place. Everything stays on the screen.
///
///   "put them all on the right"
///   ┌──────────── screen ───────────┐
///   │                  ┌ 1 ┐ ┌ 3 ┐  │
///   │                  ├ 2 ┤ └───┘  │
///   │                  └───┘        │
///   └───────────────────────────────┘
public func placedFrames(
  _ sizes: [CGSize], at place: WidgetPlace, in visibleFrame: CGRect, margin: CGFloat = 20, gap: CGFloat = 12
) -> [CGRect] {
  let room = visibleFrame.insetBy(dx: margin, dy: margin)
  // Each widget's place inside the block, measured from the block's top left corner, y downwards.
  var offsets: [CGPoint] = []
  var column = (x: CGFloat(0), width: CGFloat(0), y: CGFloat(0))
  var tallest: CGFloat = 0
  for size in sizes {
    if column.y > 0, column.y + size.height > room.height { column = (column.x + column.width + gap, 0, 0) }
    offsets.append(CGPoint(x: column.x, y: column.y))
    column.width = max(column.width, size.width)
    tallest = max(tallest, column.y + size.height)
    column.y += size.height + gap
  }
  let block = CGSize(width: column.x + column.width, height: tallest)

  var left: CGFloat
  var top: CGFloat
  switch place {
  case .point(let point):
    left = point.x - block.width / 2
    top = point.y + block.height / 2
  case .spot(let spot):
    switch spot {
    case .left, .topLeft, .bottomLeft: left = room.minX
    case .right, .topRight, .bottomRight: left = room.maxX - block.width
    case .top, .bottom, .center: left = room.midX - block.width / 2
    }
    switch spot {
    case .top, .topLeft, .topRight: top = room.maxY
    case .bottom, .bottomLeft, .bottomRight: top = room.minY + block.height
    case .left, .right, .center: top = room.midY + block.height / 2
    }
  }
  left = max(room.minX, min(left, room.maxX - block.width))
  top = min(room.maxY, max(top, room.minY + block.height))
  return zip(sizes, offsets).map { size, offset in
    keptOnScreen(
      CGRect(x: left + offset.x, y: top - offset.y - size.height, width: size.width, height: size.height), room: room)
  }
}

/// The frame after a change of size. The edges nearest to the screen's edges stay where they are, so a
/// video in the lower left grows up and to the right.
public func resizedInPlace(_ frame: CGRect, to size: CGSize, in visibleFrame: CGRect, margin: CGFloat = 20) -> CGRect {
  let x = frame.midX < visibleFrame.midX ? frame.minX : frame.maxX - size.width
  let y = frame.midY < visibleFrame.midY ? frame.minY : frame.maxY - size.height
  return keptOnScreen(
    CGRect(x: x, y: y, width: size.width, height: size.height), room: visibleFrame.insetBy(dx: margin, dy: margin))
}

/// Moved the least distance that brings it inside `room`. A widget taller than the room keeps its top there.
private func keptOnScreen(_ frame: CGRect, room: CGRect) -> CGRect {
  let x = max(room.minX, min(frame.minX, room.maxX - frame.width))
  let y = min(room.maxY - frame.height, max(frame.minY, room.minY))
  return CGRect(x: x, y: y, width: frame.width, height: frame.height)
}
