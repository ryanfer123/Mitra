import CoreGraphics

/// AppKit coordinates. Keep the tip on the control and the tag on the same display.
public struct CursorPlacement: Equatable, Sendable {
  public let tip: CGPoint
  public let frame: CGRect
  public let left: Bool
  public let above: Bool
  public static let size = CGSize(width: 78, height: 44)

  public static func travelTime(distance: CGFloat) -> Double {
    min(0.38, 0.19 + max(0, distance) / 4000)
  }

  /// Smoothly decelerate at the target. Clamp overruns from a busy display.
  public func origin(from start: CGPoint, progress: CGFloat) -> CGPoint {
    let t = max(0, min(1, progress))
    let eased = t * t * (3 - 2 * t)
    return CGPoint(x: start.x + (frame.minX - start.x) * eased,
                   y: start.y + (frame.minY - start.y) * eased)
  }

  public init?(control: CGRect, display: CGRect) {
    let visible = control.intersection(display)
    guard !visible.isNull, !visible.isEmpty, display.width >= Self.size.width,
          display.height >= Self.size.height else { return nil }
    let point = CGPoint(x: visible.midX, y: visible.midY)
    tip = point
    left = point.x + Self.size.width > display.maxX
    above = point.y - Self.size.height < display.minY
    frame = CGRect(x: left ? point.x - Self.size.width : point.x,
                   y: above ? point.y : point.y - Self.size.height,
                   width: Self.size.width, height: Self.size.height)
  }
}
