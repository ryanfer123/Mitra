// One line the user drew on the screen while holding the keys, and the rule for "is this a mark?".
//
// Where it fits: the app's drawing layer feeds every mouse point of a drag into a Stroke. When the
// drag ends, `isMark` decides whether it was a deliberate mark (kept, drawn, snapshotted) or just a
// click or a wobble (thrown away). No windows or mouse code here, so the rule is easy to test.

import CoreGraphics

/// Points are in the display's own space: 0,0 is the top left corner, y grows downward.
public struct Stroke: Sendable {
  /// Every point of the drag, in order.
  public private(set) var points: [CGPoint]

  public init() {
    points = []
  }

  public mutating func add(_ point: CGPoint) {
    points.append(point)
  }

  /// A drag counts as a mark when its furthest point is at least 10 points from where it began.
  /// Measuring from the first point (not the last) means a closed circle still counts, even though
  /// it ends where it started, while a click or a small wobble does not.
  public var isMark: Bool {
    guard let first = points.first else { return false }
    return points.contains { hypot($0.x - first.x, $0.y - first.y) >= 10 }
  }
}
