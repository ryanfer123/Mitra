import CoreGraphics
import MitraCore
import Testing

@Suite struct CardToolbarGeometryTests {
  @Test(arguments: CardToolbarLayout.allCases)
  func controlsStayOutsideTheContent(_ layout: CardToolbarLayout) {
    for width in [260, 292, 300, 320, 360, 420, 440, 540, 670, 920] {
      for height in [110, 129, 130, 152, 160, 220, 540] {
        for figure in [false, true] {
          let size = CGSize(width: width, height: height)
          let bounds = CGRect(origin: .zero, size: size)
          let g = CardToolbarGeometry(size: size, style: layout, figure: figure)
          for frame in [g.tools, g.grip, g.handle, g.page] {
            #expect(bounds.contains(frame))
          }
          #expect(g.reveal.contains(g.tools))
          #expect(!g.tools.intersects(g.grip))
          if layout == .side {
            #expect(g.page.maxX <= g.tools.minX)
            #expect(g.tools.height >= (g.layout == .compact ? 72 : 96))
          } else {
            #expect(g.tools.minY >= g.page.maxY - (figure ? 16 : 32))
          }
        }
      }
    }
  }
}
