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
