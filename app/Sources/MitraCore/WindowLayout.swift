// Where a window goes when the user says "Chrome on the left": a spot on the screen, turned into a frame.
//
// Where it fits: WindowMover (the app) asks frame(for:in:) with the screen's visible part (without the
// menu bar and Dock), then converts with accessibilityRect, because macOS measures window positions
// from the top left of the main screen while AppKit measures screens from the bottom left.

import CoreGraphics
import Foundation

public enum WindowSpot: String, Codable, Equatable, Sendable, CaseIterable {
  case left, right, top, bottom, full, center, topLeft, topRight, bottomLeft, bottomRight, minimize
}

/// The frame for a spot, in AppKit's coordinates (origin at the bottom left). Nil for minimize.
public func frame(for spot: WindowSpot, in visible: CGRect) -> CGRect? {
  let half = CGSize(width: (visible.width / 2).rounded(.down), height: (visible.height / 2).rounded(.down))
  switch spot {
  case .minimize: return nil
  case .full: return visible
  case .left: return CGRect(x: visible.minX, y: visible.minY, width: half.width, height: visible.height)
  case .right: return CGRect(x: visible.maxX - half.width, y: visible.minY, width: half.width, height: visible.height)
  case .top: return CGRect(x: visible.minX, y: visible.maxY - half.height, width: visible.width, height: half.height)
  case .bottom: return CGRect(x: visible.minX, y: visible.minY, width: visible.width, height: half.height)
  case .topLeft: return CGRect(x: visible.minX, y: visible.maxY - half.height, width: half.width, height: half.height)
  case .topRight: return CGRect(x: visible.maxX - half.width, y: visible.maxY - half.height, width: half.width, height: half.height)
  case .bottomLeft: return CGRect(x: visible.minX, y: visible.minY, width: half.width, height: half.height)
  case .bottomRight: return CGRect(x: visible.maxX - half.width, y: visible.minY, width: half.width, height: half.height)
  case .center:
    let size = CGSize(width: (visible.width * 0.7).rounded(), height: (visible.height * 0.8).rounded())
    return CGRect(x: visible.midX - size.width / 2, y: visible.midY - size.height / 2, width: size.width, height: size.height).integral
  }
}

/// AppKit's frame (origin bottom left of the main screen) as the Accessibility API wants it (origin
/// top left of the main screen, y growing downwards). `mainHeight` is the main screen's full height.
public func accessibilityRect(_ rect: CGRect, mainHeight: CGFloat) -> CGRect {
  CGRect(x: rect.minX, y: mainHeight - rect.maxY, width: rect.width, height: rect.height)
}

/// And back: a window's Accessibility frame in AppKit's coordinates, to find the screen it is on.
public func appKitRect(_ rect: CGRect, mainHeight: CGFloat) -> CGRect {
  CGRect(x: rect.minX, y: mainHeight - rect.maxY, width: rect.width, height: rect.height)
}

/// Fixed-size utility windows are fine if they actually fit on the requested side.
public func windowFits(_ frame: CGRect, target: CGRect) -> Bool {
  !frame.isEmpty && abs(frame.minX - target.minX) <= 3 && abs(frame.minY - target.minY) <= 3 &&
    frame.maxX <= target.maxX + 3 && frame.maxY <= target.maxY + 3
}

/// Rebalance only when a window refuses half the display. The other window
/// still has to accept the remaining width before the layout is committed.
public func workspaceFrames(in area: CGRect, measured: [CGSize] = []) -> [CGRect]? {
  guard area.width >= 2, area.height > 0, measured.isEmpty || measured.count == 2 else { return nil }
  let half = floor(area.width / 2)
  var split = half
  if !measured.isEmpty {
    guard measured.allSatisfy({ $0.width > 0 && $0.width < area.width && $0.height > 0 && $0.height <= area.height + 3 }) else { return nil }
    if measured[0].width > half { split = ceil(measured[0].width) }
    else if measured[1].width > area.width - half { split = area.width - ceil(measured[1].width) }
  }
  guard split > 0, split < area.width else { return nil }
  return [
    CGRect(x: area.minX, y: area.minY, width: split, height: area.height),
    CGRect(x: area.minX + split, y: area.minY, width: area.width - split, height: area.height)
  ]
}
