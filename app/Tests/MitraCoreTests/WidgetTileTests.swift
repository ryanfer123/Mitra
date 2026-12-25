import CoreGraphics
import MitraCore
import Testing

@Test func relatedWidgetsStayInBoundsWithoutOverlap() {
  for width in [520, 850, 1024, 1280, 1512, 2560] {
    let display = CGRect(x: -width, y: -95, width: width, height: 735)
    let room = WidgetTiles.workspace(display)
    for count in 1...4 {
      let sizes = (0..<count).map { CGSize(width: 440, height: $0 == 0 ? 750 : 346) }
      let frames = WidgetTiles.frames(sizes, in: display)
      #expect(frames.count == count)
      for (i, frame) in frames.enumerated() {
        #expect(room.contains(frame))
        #expect(frame.height > 110 && frame.width >= 300)
        #expect(!frames.prefix(i).contains { $0.intersects(frame) })
      }
      if count == 3 && width >= 1280 {
        #expect(frames[0].midY == frames[1].midY)
        #expect(frames[1].maxX < frames[2].minX)
      }
      if count == 3 && width == 850 {
        #expect(frames[1].minY > frames[2].maxY)
        #expect(frames[0].height > frames[1].height)
      }
    }
    let original = CGSize(width: 660, height: 520)
    let left = WidgetTiles.snap(.left, size: original, in: display)
    let right = WidgetTiles.snap(.right, size: original, in: display)
    #expect(left.maxX < right.minX)
    #expect(left.width == right.width)
    #expect(left.minY >= display.minY + 100)
    for position in WidgetTiles.Position.allCases {
      #expect(room.contains(WidgetTiles.snap(position, size: original, in: display)))
    }
  }
}
