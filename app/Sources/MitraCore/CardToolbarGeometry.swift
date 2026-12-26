import CoreGraphics

/// Coordinates are in AppKit points. Visibility never affects the web viewport
/// or the page anchors used to answer questions about a marked part.
public struct CardToolbarGeometry {
  public let page: CGRect
  public let tools: CGRect
  public let handle: CGRect
  public let grip: CGRect
  public let reveal: CGRect
  public let layout: CardToolbarLayout

  public static func topInset(_ style: CardToolbarLayout, figure: Bool) -> CGFloat {
    // The page already leaves 32 points above cards and 16 above figures.
    style == .side ? 0 : (figure ? 26 : 10)
  }

  public init(size: CGSize, style: CardToolbarLayout, figure: Bool = false) {
    let w = size.width, h = size.height
    let side = style == .side
    // Four separate controls need at least 24 points each. Extremely short
    // tiles use the same compact menu without changing the saved preference.
    layout = side && h < 130 ? .compact : style
    let rail: CGFloat = side ? 38 : 0
    let top = Self.topInset(style, figure: figure)
    page = CGRect(x: 0, y: 0, width: max(0, w - rail), height: max(0, h - top))
    grip = CGRect(x: w - 28, y: 0, width: 28, height: 26)
    if side {
      let count: CGFloat = layout == .compact ? 3 : 4
      let unit = min(38, max(0, floor((h - 30) / count)))
      let y = max(28, h - (figure ? 16 : 32) - count * unit)
      tools = CGRect(x: w - 38, y: y, width: 36, height: count * unit)
      handle = CGRect(x: 10, y: h - (figure ? 16 : 30), width: max(0, w - rail - 20), height: figure ? 16 : 24)
      reveal = CGRect(x: page.maxX - 14, y: 0, width: rail + 14, height: h)
    } else {
      tools = CGRect(x: 10, y: h - 36, width: max(0, w - 20), height: 36)
      handle = CGRect(x: 10, y: h - 30, width: max(0, w - 20), height: 24)
      reveal = CGRect(x: 0, y: h - 54, width: w, height: 54)
    }
  }
}
