// Works out where the glowing notch overlay should sit on a screen.
//
// Where it fits: the app reads a screen's numbers from AppKit (NSScreen frame, safe area, the two
// menu bar areas on either side of the notch) and passes them here. Keeping the maths free of AppKit
// means we can test it with plain numbers. All rectangles use macOS screen coordinates, where y grows
// UPWARD, so the top of the screen is the largest y.
//
//   ┌──────────── left area ────────┐┌ notch ┐┌──── right area ────────────┐
//   │  menu bar (left of notch)     ││ (gap) ││  menu bar (right of notch)  │
//   └───────────────────────────────┘└───────┘└─────────────────────────────┘
//   The notch is the gap between the end of the left area and the start of the right area.

import CoreGraphics

/// Where to draw the overlay, and whether it is covering a real notch or just floating as a pill.
public struct NotchPlace: Equatable, Sendable {
  public let rect: CGRect
  public let hasNotch: Bool

  public init(rect: CGRect, hasNotch: Bool) {
    self.rect = rect
    self.hasNotch = hasNotch
  }
}

/// - frame: the whole screen.
/// - safeTop: how far the menu bar area pushes content down (0 on screens without a notch).
/// - left, right: the menu bar areas either side of the notch (nil without a notch).
public func notchPlace(frame: CGRect, safeTop: CGFloat, left: CGRect?, right: CGRect?) -> NotchPlace {
  // A real notch: there is a top inset and a positive gap between the two areas.
  if safeTop > 0, let left, let right, right.minX > left.maxX {
    let rect = CGRect(
      x: left.maxX, y: left.minY, width: right.minX - left.maxX, height: max(left.height, right.height))
    return NotchPlace(rect: rect, hasNotch: true)
  }
  // No notch (external display): a 180 by 32 pill centred along the very top edge.
  let width: CGFloat = 180
  let height: CGFloat = 32
  let rect = CGRect(x: frame.midX - width / 2, y: frame.maxY - height, width: width, height: height)
  return NotchPlace(rect: rect, hasNotch: false)
}

/// Only the open dashboard moves. Its activation area stays on the physical camera.
public struct DashboardPlacement: Equatable, Sendable {
  public static let width: CGFloat = 600
  public static let horizontal: ClosedRange<Double> = -96...96
  public static let vertical: ClosedRange<Double> = 0...64
  public let centerX: CGFloat
  public let drop: CGFloat
  public let headerInset: CGFloat

  public init(screen: CGRect, camera: NotchPlace, horizontal: Double, vertical: Double) {
    let x = horizontal.isFinite ? min(96, max(-96, horizontal)) : 0
    let y = vertical.isFinite ? min(64, max(0, vertical)) : 0
    let half = Self.width / 2
    let travel = max(0, screen.width / 2 - half)
    centerX = min(screen.midX + travel, max(screen.midX - travel, camera.rect.midX + x))
    drop = min(y, max(0, screen.height - 480))
    // Reserve space for the brand at left and the full set of controls with a hover label at right.
    let crowded = centerX - half + 108 > camera.rect.minX || centerX + half - 192 < camera.rect.maxX
    headerInset = camera.hasNotch && crowded ? max(0, screen.maxY - camera.rect.minY - drop) : 0
  }
}
