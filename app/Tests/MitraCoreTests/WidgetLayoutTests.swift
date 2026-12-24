import CoreGraphics
import MitraCore
import Testing

@Test func singleWidgetStaysInSlotZero() {
  var splitter = WidgetSplitter()
  #expect(splitter.ingest("root = Stack([fig])") == [.draw(slot: 0, code: "root = Stack([fig])")])
  #expect(splitter.ingest(#"fig = Figure("Motor", [rotor])"#) == [.draw(slot: 0, code: #"fig = Figure("Motor", [rotor])"#)])
  #expect(splitter.activeSlotCount == 1)
}

@Test func twoStandaloneCardsSplitIntoTwoCorners() {
  var splitter = WidgetSplitter()
  #expect(splitter.ingest("root = Stack([india, world])") == [])

  let first = splitter.ingest(#"india = Card("India", [n1])"#)
  #expect(first == [
    .openSlot(0, root: "root = Stack([india])", replay: []),
    .draw(slot: 0, code: #"india = Card("India", [n1])"#),
  ])

  let shared = splitter.ingest(#"n1 = News(1, "Story", "Src")"#)
  #expect(shared == [.draw(slot: 0, code: #"n1 = News(1, "Story", "Src")"#)])

  let second = splitter.ingest(#"world = Card("World", [n2])"#)
  #expect(second == [
    .openSlot(1, root: "root = Stack([world])", replay: [#"india = Card("India", [n1])"#, #"n1 = News(1, "Story", "Src")"#]),
    .draw(slot: 0, code: #"world = Card("World", [n2])"#),
    .draw(slot: 1, code: #"world = Card("World", [n2])"#),
  ])
  #expect(splitter.activeSlotCount == 2)
}

@Test func paperAndCardSplitAcrossSlots() {
  var splitter = WidgetSplitter()
  _ = splitter.ingest("root = Stack([sketch, summary])")
  let u1 = splitter.ingest(#"sketch = Paper("Guide", "Flow", [n1])"#)
  let u2 = splitter.ingest(#"summary = Card("Key facts", [f1])"#)
  #expect(u1.contains(.openSlot(0, root: "root = Stack([sketch])", replay: [])))
  #expect(u2.contains { if case .openSlot(1, root: "root = Stack([summary])", replay: _) = $0 { true } else { false } })
}

@Test func looseAtomsStayTogetherInSlotZero() {
  var splitter = WidgetSplitter()
  #expect(splitter.ingest("root = Stack([map, p1])") == [])
  // A map is a part of its own, until a loose Place beside it brings everything into one window.
  #expect(splitter.ingest("map = Map(1)") == [
    .openSlot(0, root: "root = Stack([map])", replay: []),
    .draw(slot: 0, code: "map = Map(1)"),
  ])
  let place = "p1 = Place(1, \"Cafe\", \"Road\")"
  #expect(splitter.ingest(place) == [
    .openSlot(0, root: "root = Stack([map, p1])", replay: ["map = Map(1)"]),
    .draw(slot: 0, code: place),
  ])
  #expect(splitter.activeSlotCount == 1)
}

@Test func aTripOfSixPartsGoesIntoTwoColumnsOfThree() {
  var splitter = WidgetSplitter()
  #expect(splitter.ingest("root = Stack([map, d1, d2, d3, d4, weather])") == [])
  #expect(splitter.usesColumns)
  #expect(splitter.ingest("map = Map([1, 2])").first == .openSlot(0, root: "root = Stack([map, d1, d2])", replay: []))
  #expect(splitter.ingest(#"d1 = Day(1, "Old lanes", "x", [])"#) == [.draw(slot: 0, code: #"d1 = Day(1, "Old lanes", "x", [])"#)])
  _ = splitter.ingest(#"d2 = Day(2, "Temples", "x", [])"#)
  let third = splitter.ingest(#"d3 = Day(3, "West", "x", [])"#)
  #expect(third.first == .openSlot(1, root: "root = Stack([d3, d4, weather])", replay: [
    "map = Map([1, 2])", #"d1 = Day(1, "Old lanes", "x", [])"#, #"d2 = Day(2, "Temples", "x", [])"#,
  ]))
  #expect(splitter.activeSlotCount == 2)
  // A new single answer goes back to corners.
  _ = splitter.ingest(#"root = Card("Hi", [])"#)
  #expect(!splitter.usesColumns)
}

@Test func partsAreSharedOutOverAsFewColumnsAsHoldThreeEach() {
  let ids = (1...12).map { "p\($0)" }
  #expect(WidgetSplitter.slotGroups(Array(ids.prefix(3))) == [["p1"], ["p2"], ["p3"]])
  #expect(WidgetSplitter.slotGroups(Array(ids.prefix(5))).map(\.count) == [3, 2])
  #expect(WidgetSplitter.slotGroups(Array(ids.prefix(7))).map(\.count) == [3, 2, 2])
  #expect(WidgetSplitter.slotGroups(ids).map(\.count) == [3, 3, 3, 3])
  #expect(WidgetSplitter.slotGroups(ids).flatMap { $0 } == ids)
}

@Test func columnsStandSideBySideFromTheRightWithTheirTopsLinedUp() {
  let size = CGSize(width: 500, height: 600)
  let first = columnFrame(column: 0, size: size, in: laptop)
  let second = columnFrame(column: 1, size: size, in: laptop)
  #expect(first.maxX == laptop.maxX - 20)
  #expect(second.maxX == first.minX - 16)
  #expect(first.maxY == second.maxY && first.maxY == laptop.maxY - 20)
  // One that would run off the left edge stops at the margin, and a tall one fits the screen.
  #expect(columnFrame(column: 5, size: size, in: laptop).minX == 20)
  #expect(columnFrame(column: 0, size: CGSize(width: 500, height: 5000), in: laptop).height == laptop.height - 40)
}

@Test func rowStackStaysInSlotZero() {
  var splitter = WidgetSplitter()
  let root = #"root = Stack([a, b], "row")"#
  #expect(splitter.ingest(root) == [.draw(slot: 0, code: root)])
  #expect(splitter.activeSlotCount == 1)
}

@Test func fallbackClosesExtraSlotsWhenLaterChildIsNotStandalone() {
  var splitter = WidgetSplitter()
  _ = splitter.ingest("root = Stack([a, b])")
  _ = splitter.ingest(#"a = Card("Top", [])"#)
  let updates = splitter.ingest(#"b = Fact("Score", "98", "pts")"#)
  #expect(updates.first == .openSlot(0, root: "root = Stack([a, b])", replay: [#"a = Card("Top", [])"#]))
  #expect(updates.last == .draw(slot: 0, code: #"b = Fact("Score", "98", "pts")"#))
  #expect(splitter.activeSlotCount == 1)
}

@Test func newSingleRootClosesPreviousExtraSlots() {
  var splitter = WidgetSplitter()
  _ = splitter.ingest("root = Stack([a, b])")
  _ = splitter.ingest(#"a = Card("One", [])"#)
  _ = splitter.ingest(#"b = Card("Two", [])"#)
  #expect(splitter.ingest("root = Stack([fig])") == [
    .closeExtraSlots,
    .draw(slot: 0, code: "root = Stack([fig])"),
  ])
  #expect(splitter.activeSlotCount == 1)
}

@Test func cornerFramesStayInsideVisibleAreaWithMargins() {
  let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
  let size = CGSize(width: 400, height: 300)
  let margin: CGFloat = 20

  #expect(widgetFrame(corner: .topRight, size: size, in: screen, margin: margin) == CGRect(x: 1020, y: 580, width: 400, height: 300))
  #expect(widgetFrame(corner: .topLeft, size: size, in: screen, margin: margin) == CGRect(x: 20, y: 580, width: 400, height: 300))
  #expect(widgetFrame(corner: .bottomRight, size: size, in: screen, margin: margin) == CGRect(x: 1020, y: 20, width: 400, height: 300))
  #expect(widgetFrame(corner: .bottomLeft, size: size, in: screen, margin: margin) == CGRect(x: 20, y: 20, width: 400, height: 300))
}

@Test func resizedFrameAnchorsTopOrBottomEdgeForCorner() {
  let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
  let top = CGRect(x: 1020, y: 580, width: 400, height: 300)
  let tallerTop = resizedWidgetFrame(
    current: top, newSize: CGSize(width: 420, height: 420), corner: .topRight, in: screen, margin: 20, movedByUser: false)
  #expect(tallerTop.maxY == top.maxY)
  #expect(tallerTop.maxX == top.maxX)

  let bottom = CGRect(x: 20, y: 20, width: 400, height: 220)
  let tallerBottom = resizedWidgetFrame(
    current: bottom, newSize: CGSize(width: 420, height: 360), corner: .bottomLeft, in: screen, margin: 20, movedByUser: false)
  #expect(tallerBottom.minY == bottom.minY)
  #expect(tallerBottom.minX == bottom.minX)
}

@Test func screenRectConvertsTopLeftNormalizedCoordsToAppKit() {
  let display = CGRect(x: 100, y: 200, width: 1000, height: 500)
  // Top-left box: (0, 0) size (200, 100) -> AppKit top edge is display.maxY (700), bottom is 650.
  let topLeft = ScreenMark(x: 0, y: 0, width: 200, height: 100, style: .ring)
  #expect(screenRect(for: topLeft, in: display) == CGRect(x: 100, y: 650, width: 200, height: 50))

  // Bottom-right box: (800, 900) size (200, 100) -> AppKit bottom is display.minY (200).
  let bottomRight = ScreenMark(x: 800, y: 900, width: 200, height: 100, style: .circle)
  #expect(screenRect(for: bottomRight, in: display) == CGRect(x: 900, y: 200, width: 200, height: 50))

  // Zero-size arrow target keeps its exact converted point.
  let arrow = ScreenMark(x: 500, y: 500, width: 0, height: 0, style: .arrow)
  #expect(screenRect(for: arrow, in: display) == CGRect(x: 600, y: 450, width: 0, height: 0))
}

@Test func screenRectClampsOutOfRangeValues() {
  let display = CGRect(x: 0, y: 0, width: 1000, height: 1000)
  let negative = ScreenMark(x: -50, y: -100, width: 200, height: 150)
  #expect(screenRect(for: negative, in: display) == CGRect(x: 0, y: 850, width: 200, height: 150))

  let overflow = ScreenMark(x: 900, y: 950, width: 300, height: 200)
  #expect(screenRect(for: overflow, in: display) == CGRect(x: 900, y: 0, width: 100, height: 50))
}

@Test func orderedCornersAvoidsTopRightMarkAndBreaksTiesNaturally() {
  let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)
  let size = CGSize(width: 540, height: 320)

  // With nothing to avoid, natural order is preserved.
  #expect(orderedCorners(avoiding: [], widgetSize: size, in: screen) == [.topRight, .topLeft, .bottomRight, .bottomLeft])

  // A mark inside the top-right corner pushes .topRight to the end while keeping other ties in order.
  let topRightMark = CGRect(x: 1100, y: 650, width: 120, height: 80)
  #expect(
    orderedCorners(avoiding: [topRightMark], widgetSize: size, in: screen)
      == [.topLeft, .bottomRight, .bottomLeft, .topRight])

  // Smaller overlap in top-left vs larger overlap in top-right ranks clear corners first, then top-left, then top-right.
  let smallTopLeft = CGRect(x: 40, y: 650, width: 40, height: 40)
  let bigTopRight = CGRect(x: 1000, y: 600, width: 300, height: 200)
  #expect(
    orderedCorners(avoiding: [smallTopLeft, bigTopRight], widgetSize: size, in: screen)
      == [.bottomRight, .bottomLeft, .topLeft, .topRight])
}

// MARK: - Sizes and anchored placement

private let wide = CGRect(x: 0, y: 0, width: 2560, height: 1400)
private let laptop = CGRect(x: 0, y: 0, width: 1512, height: 944)

@Test func widgetsGrowWithTheScreenAndSizeChoice() {
  #expect(widgetWidth(.medium, compact: false, in: laptop) == 540)
  #expect(widgetWidth(.medium, compact: false, in: wide) == 720)
  #expect(widgetWidth(.large, compact: false, in: wide) > widgetWidth(.medium, compact: false, in: wide))
  #expect(widgetWidth(.small, compact: false, in: laptop) < widgetWidth(.medium, compact: false, in: laptop))
  #expect(widgetWidth(.medium, compact: true, in: wide) < 720)
  // Never wider than the screen allows.
  #expect(widgetWidth(.large, compact: false, in: CGRect(x: 0, y: 0, width: 600, height: 400)) == 560)
}

@Test func figureSizeStaysOnScreen() {
  let size = figureSize(.large, in: laptop)
  #expect(size.width <= laptop.width - 40)
  #expect(size.height <= laptop.height - 40)
  #expect(figureSize(.large, in: wide).width > figureSize(.medium, in: wide).width)
}

@Test func videoGrowsWithTheScreenAndStaysWideScreen() {
  #expect(videoSize(in: laptop, bar: 28) == CGSize(width: 560, height: 343))
  let big = videoSize(in: wide, bar: 28)
  #expect(big.width > 800)
  #expect(abs((big.height - 28) / big.width - 9.0 / 16.0) < 0.001)
  // A tiny screen still fits.
  let tiny = videoSize(in: CGRect(x: 0, y: 0, width: 500, height: 300), bar: 28)
  #expect(tiny.width <= 452 && tiny.height <= 252)
}

@Test func anchoredWidgetStandsBesideTheAnchorTopAligned() throws {
  // A washing machine on the left half of the screen: the widget goes to its right.
  let anchor = CGRect(x: 300, y: 400, width: 400, height: 400)
  let frame = try #require(
    anchoredWidgetFrame(anchor: anchor, size: CGSize(width: 600, height: 300), taken: [], in: wide))
  #expect(frame.minX == anchor.maxX + 16)
  #expect(frame.maxY == anchor.maxY)
  #expect(!frame.intersects(anchor))
}

@Test func anchoredWidgetUsesTheLeftWhenTheRightIsFull() throws {
  let anchor = CGRect(x: 2000, y: 400, width: 400, height: 400)
  let frame = try #require(
    anchoredWidgetFrame(anchor: anchor, size: CGSize(width: 600, height: 300), taken: [], in: wide))
  #expect(frame.maxX == anchor.minX - 16)
}

@Test func secondAnchoredWidgetGoesUnderTheFirst() throws {
  let anchor = CGRect(x: 300, y: 300, width: 400, height: 800)
  let size = CGSize(width: 600, height: 300)
  let first = try #require(anchoredWidgetFrame(anchor: anchor, size: size, taken: [], in: wide))
  let second = try #require(anchoredWidgetFrame(anchor: anchor, size: size, taken: [first], in: wide))
  #expect(second.minX == first.minX)
  #expect(second.maxY == first.minY - 16)
}

@Test func anchoredWidgetGivesUpWhenNothingFits() {
  // The anchor covers the whole screen.
  #expect(anchoredWidgetFrame(anchor: laptop, size: CGSize(width: 500, height: 300), taken: [], in: laptop) == nil)
}

@Test func columnsStepRoundWhatTheAIAskedToKeepInView() {
  let size = CGSize(width: 400, height: 500)
  let plain0 = columnFrame(column: 0, size: size, in: laptop)
  // Something kept where the first column would stand: the first column moves to its left.
  let kept = CGRect(x: plain0.minX + 50, y: laptop.maxY - 300, width: 200, height: 150)
  let first = keptColumnFrame(column: 0, size: size, in: laptop, avoiding: [kept])
  #expect(!first.intersects(kept))
  #expect(first.maxX == kept.minX - 16)
  let second = keptColumnFrame(column: 1, size: size, in: laptop, avoiding: [kept])
  #expect(second.maxX == first.minX - 16)
  // Nothing kept: the usual columns.
  #expect(keptColumnFrame(column: 1, size: size, in: laptop, avoiding: []) == columnFrame(column: 1, size: size, in: laptop))
  // Something kept at the very bottom is below where the columns reach.
  let low = CGRect(x: plain0.minX, y: laptop.minY + 20, width: 300, height: 60)
  #expect(keptColumnFrame(column: 0, size: size, in: laptop, avoiding: [low]) == plain0)
  // No room left: the column stands where it would have, covering what it must.
  let wide = CGRect(x: laptop.minX, y: laptop.maxY - 200, width: laptop.width, height: 100)
  #expect(keptColumnFrame(column: 0, size: size, in: laptop, avoiding: [wide]) == plain0)
}

@Test func splitPartsReadLikeAPageInCornersAndInColumns() {
  let natural: [WidgetCorner] = [.topRight, .topLeft, .bottomRight, .bottomLeft]
  // Map, day 1 on top; day 2, day 3 below, each row left to right.
  #expect(readingCorners(natural, count: 4) == [.topLeft, .topRight, .bottomLeft, .bottomRight])
  // Two parts stand left then right.
  #expect(readingCorners(natural, count: 2) == [.topLeft, .topRight])
  // One part keeps the best corner.
  #expect(readingCorners(natural, count: 1) == [.topRight])
  // When the left side is busy, two parts go down the right side, top first.
  #expect(readingCorners([.topRight, .bottomRight, .topLeft, .bottomLeft], count: 2) == [.topRight, .bottomRight])
  // Columns stand against the right edge, the first slot leftmost.
  #expect((0..<2).map { readingColumn(slot: $0, of: 2) } == [1, 0])
  #expect(readingColumn(slot: 0, of: 1) == 0)
  var splitter = WidgetSplitter()
  _ = splitter.ingest("root = Stack([map, d1, d2, d3, d4, weather])")
  #expect(splitter.slotCount == 2)
  _ = splitter.ingest(#"root = Card("Hi", [])"#)
  #expect(splitter.slotCount == 0)
}

@Test func eachWindowOfASplitAnswerKnowsItsBlocks() {
  var splitter = WidgetSplitter()
  _ = splitter.ingest("root = Stack([map, day1])")
  #expect(splitter.partNames(in: 0) == ["map"])
  #expect(splitter.partNames(in: 1) == ["day1"])
  _ = splitter.ingest("root = Stack([fig])")  // one block: nothing to tell apart
  #expect(splitter.partNames(in: 0).isEmpty)
}
