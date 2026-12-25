import CoreGraphics

/// macOS coordinates. Reserve space below for the speech strip and above for
/// the notch. Keep reading order across displays, including negative origins.
public enum WidgetTiles {
  public enum Position: Int, CaseIterable, Sendable {
    case left, center, right, fill
  }

  public static func workspace(_ visible: CGRect) -> CGRect {
    let inset = min(14, max(0, visible.width * 0.025))
    let bottom = min(108, max(0, visible.height * 0.15))
    return CGRect(x: visible.minX + inset, y: visible.minY + bottom,
                  width: max(0, visible.width - 2 * inset), height: max(0, visible.height - bottom - 14))
  }

  public static func snap(_ position: Position, size: CGSize, in visible: CGRect) -> CGRect {
    let area = workspace(visible)
    let half = max(0, floor((area.width - 8) / 2))
    switch position {
    case .fill: return area
    case .left, .right:
      return CGRect(x: position == .left ? area.minX : area.maxX - half, y: area.minY,
                    width: half, height: area.height)
    case .center:
      let w = min(area.width, size.width), h = min(area.height, size.height)
      return CGRect(x: area.minX + floor((area.width - w) / 2),
                    y: area.minY + floor((area.height - h) / 2), width: w, height: h)
    }
  }

  /// Three panels fit in a row on a laptop. On narrower displays keep the map
  /// full height beside two day cards. A fourth panel uses a two-by-two grid.
  public static func frames(_ sizes: [CGSize], in visible: CGRect) -> [CGRect] {
    guard let first = sizes.first else { return [] }
    if sizes.count == 1 { return [snap(.center, size: first, in: visible)] }
    let area = workspace(visible)
    let gap: CGFloat = 8
    let columns = area.width < 632 ? 1 : sizes.count == 3 && area.width >= 1010 ? 3 : 2
    let feature = columns == 2 && sizes.count == 3
    let rows = (sizes.count + columns - 1) / columns
    let columnWidth = min(ceil(sizes.map(\.width).max() ?? 0), floor((area.width + gap) / CGFloat(columns) - gap))
    let rowHeight = floor((area.height + gap) / CGFloat(rows) - gap)
    let start = area.minX + floor((area.width + gap - CGFloat(columns) * (columnWidth + gap)) / 2)
    return sizes.enumerated().map { index, size in
      let tall = feature && index == 0
      let column = feature && !tall ? 1 : index % columns
      let row = feature && !tall ? index - 1 : index / columns
      let cell = tall || rows == 1 ? area.height : rowHeight
      let height = min(cell, ceil(size.height))
      let y = area.maxY - CGFloat(row) * (rowHeight + gap)
      return CGRect(x: start + CGFloat(column) * (columnWidth + gap),
                    y: y - (cell + height) / 2, width: columnWidth, height: height)
    }
  }
}
