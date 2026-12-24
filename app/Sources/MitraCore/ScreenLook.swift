// A tiny grey copy of the screen, to tell whether a page has finished changing.
//
//   the user clicks a link ──▶ the old page is still there ──▶ the new one appears ──▶ it holds still
//                                                                                      └▶ take the picture now
//
// Where it fits: ScreenWatcher compares these before it takes a walkthrough's next picture, so the AI
// never chooses a button from the page the user just left. Kept in memory only, and far too small to read.

import CoreGraphics

public struct ScreenLook: Equatable, Sendable {
  static let columns = 96
  static let rows = 60
  private let cells: [UInt8]

  public init?(_ image: CGImage) {
    var grey = [UInt8](repeating: 0, count: Self.columns * Self.rows)
    let drawn = grey.withUnsafeMutableBytes { bytes -> Bool in
      guard
        let context = CGContext(
          data: bytes.baseAddress, width: Self.columns, height: Self.rows, bitsPerComponent: 8, bytesPerRow: Self.columns,
          space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)
      else { return false }
      context.interpolationQuality = .medium
      context.draw(image, in: CGRect(x: 0, y: 0, width: Self.columns, height: Self.rows))
      return true
    }
    guard drawn else { return nil }
    cells = grey
  }

  /// Whether the screen looks clearly different: at least 1 in 100 spots changed. A blinking cursor
  /// or a button lighting up under the pointer isn't enough.
  public func differs(from other: ScreenLook) -> Bool {
    let changed = zip(cells, other.cells).count { abs(Int($0) - Int($1)) > 8 }
    return changed * 100 >= cells.count
  }
}
