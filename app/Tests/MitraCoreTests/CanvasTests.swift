import CoreGraphics
import MitraCore
import Foundation
import Testing

private let screen = CGRect(x: 0, y: 0, width: 1470, height: 920)

@Test func aConnectLineRunsFromEdgeToEdgeBetweenTheCentres() throws {
  let day = CGRect(x: 100, y: 100, width: 200, height: 100)  // centre 200, 150
  let map = CGRect(x: 600, y: 100, width: 200, height: 100)  // centre 700, 150
  let ends = try #require(CanvasGeometry.connectEnds(from: day, to: map))
  #expect(ends.start == CGPoint(x: 300, y: 150))
  #expect(ends.end == CGPoint(x: 600, y: 150))
  // One inside the other: nothing to draw.
  #expect(CanvasGeometry.connectEnds(from: day, to: day.insetBy(dx: 20, dy: 20)) == nil)
}

@Test func aCalloutGoesWhereThereIsRoomAndStaysOnScreen() {
  let size = CGSize(width: 160, height: 30)
  let middle = CGRect(x: 600, y: 400, width: 100, height: 40)
  let right = CanvasGeometry.calloutFrame(for: size, beside: middle, in: screen)
  #expect(right.minX > middle.maxX)
  // At the right edge it goes to the left.
  let edge = CGRect(x: 1400, y: 400, width: 60, height: 40)
  #expect(CanvasGeometry.calloutFrame(for: size, beside: edge, in: screen).maxX < edge.minX)
  // A widget on the right pushes it to another side.
  let widget = CGRect(x: 700, y: 300, width: 400, height: 300)
  let moved = CanvasGeometry.calloutFrame(for: size, beside: middle, in: screen, avoid: [widget])
  #expect(moved.intersection(widget).isNull)
  #expect(screen.contains(moved))
}

@Test func theSpotlightLeavesTheAnchorLitWithARim() {
  let anchor = CGRect(x: 100, y: 100, width: 50, height: 50)
  #expect(CanvasGeometry.spotlightHole(anchor, in: screen) == CGRect(x: 86, y: 86, width: 78, height: 78))
  #expect(CanvasGeometry.spotlightHole(CGRect(x: 0, y: 0, width: 20, height: 20), in: screen).minX == 0)
}

@Test func windowsAreToldInTheDisplaysUnitsFrontFirstAndAtMostTwelve() {
  let frames: [(app: String, frame: CGRect, isFront: Bool)] = [
    ("Safari", CGRect(x: 0, y: 0, width: 735, height: 920), true),
    ("Slack", CGRect(x: 735, y: 460, width: 735, height: 460), false),
    ("Tiny", CGRect(x: 10, y: 10, width: 20, height: 20), false),
  ]
  let windows = screenWindows(frames, on: screen)
  #expect(windows.map(\.app) == ["Safari", "Slack"])
  #expect(windows[0].front == true && windows[1].front == nil)
  #expect(windows[0].box == ScreenAnchor(x: 0, y: 0, width: 500, height: 1000))
  #expect(windows[1].box == ScreenAnchor(x: 500, y: 0, width: 500, height: 500))  // top half: y from the top
  let many = (0..<20).map { (app: "A\($0)", frame: CGRect(x: 0, y: 0, width: 100, height: 100), isFront: false) }
  #expect(screenWindows(many, on: screen).count == 12)
}

@Test func anItemNamesTheAnchorsItNeeds() {
  #expect(CanvasItem.connect("c", from: "day1", to: "map").anchors == ["day1", "map"])
  #expect(CanvasItem.circle("g", around: ["a", "b"]).anchors == ["a", "b"])
  #expect(CanvasItem.spot("s", ScreenAnchor(x: 0, y: 0, width: 1, height: 1)).anchors.isEmpty)
}

@Test func onlyNamesTheHelperWouldAcceptCanBePointedAt() {
  #expect(isAnchorName("day1") && isAnchorName("day1.2") && isAnchorName("_x"))
  #expect(!isAnchorName("1day") && !isAnchorName("day1.234") && !isAnchorName("a b") && !isAnchorName(""))
  #expect(!isAnchorName(String(repeating: "a", count: 41)))
}

@Test func twoThingsSideBySideAreJoinedByAnArcOverTheirTops() {
  let room = CGRect(x: 0, y: 0, width: 1470, height: 956)
  let a = CGRect(x: 634, y: 300, width: 400, height: 420)
  let b = CGRect(x: 1050, y: 300, width: 400, height: 420)
  let arc = CanvasGeometry.bridge(from: a, to: b, in: room)
  #expect(arc.first == CGPoint(x: a.midX, y: a.minY - 6))
  #expect(arc.last == CGPoint(x: b.midX, y: b.minY - 6))
  #expect(abs(arc.map(\.y).min()! - (a.minY - 6 - 56)) < 1)  // peaks above both
  // Too near the top of the screen: under them instead.
  let high = CanvasGeometry.bridge(from: a.offsetBy(dx: 0, dy: -280), to: b.offsetBy(dx: 0, dy: -280), in: room)
  #expect(high.map(\.y).allSatisfy { $0 > 440 - 1 })
  let head = CanvasGeometry.arrowHead(on: arc)
  #expect(head.count == 3 && head[1] == arc.last)
}

@Test func aLinesNoteGoesWhereItCoversNothing() {
  let room = CGRect(x: 0, y: 0, width: 1470, height: 956)
  let line = (0...20).map { CGPoint(x: 100 + CGFloat($0) * 30, y: 500) }  // 100 to 700 across
  let size = CGSize(width: 100, height: 24)
  // Nothing in the way: just over the middle.
  let free = CanvasGeometry.noteFrame(for: size, along: line, in: room, avoid: [])
  #expect(free.midX == 400 && free.maxY == 492)
  // A card over the middle of the line: the note moves along it, off the card.
  let card = CGRect(x: 300, y: 380, width: 220, height: 240)
  let moved = CanvasGeometry.noteFrame(for: size, along: line, in: room, avoid: [card])
  #expect(moved.intersection(card).isNull)
}

private let air = CGRect(x: 0, y: 0, width: 1470, height: 956)

@Test func aLineGoesStraightWhenNothingIsInTheWay() throws {
  let a = CGRect(x: 100, y: 400, width: 200, height: 100)
  let b = CGRect(x: 900, y: 400, width: 200, height: 100)
  let way = try #require(CanvasGeometry.route(from: a, to: b, avoid: [a, b], in: air))
  #expect(way.straight)
}

@Test func aLineFromAPartUpToTheCardAboveGoesRoundTheCardsTitle() throws {
  // A trip: the map stands above day 1, and a line runs from day 1's first stop to the map.
  let map = CGRect(x: 1050, y: 53, width: 400, height: 230)
  let day1 = CGRect(x: 1050, y: 295, width: 400, height: 300)  // its title is at the top
  let stop = CGRect(x: 1066, y: 380, width: 180, height: 150)
  let day2 = CGRect(x: 634, y: 53, width: 400, height: 300)
  let day3 = CGRect(x: 634, y: 365, width: 400, height: 300)
  let cards = [map, day1, day2, day3]
  let way = try #require(CanvasGeometry.route(from: stop, to: map, avoid: cards, in: air))
  #expect(!way.straight)
  let title = CGRect(x: 1050, y: 295, width: 400, height: 70)
  #expect(way.points.allSatisfy { !title.contains($0) })
  #expect(way.points.allSatisfy { !day2.contains($0) && !day3.contains($0) })
}

@Test func twoCardsSideBySideAreJoinedRoundTheirEdgesNotThroughThem() throws {
  let a = CGRect(x: 634, y: 53, width: 400, height: 420)
  let b = CGRect(x: 1050, y: 53, width: 400, height: 420)
  let way = try #require(CanvasGeometry.route(from: a, to: b, avoid: [a, b], in: air.insetBy(dx: 0, dy: 33)))
  #expect(!way.straight)
  // Not over the top of the screen: under them.
  #expect(way.points.allSatisfy { $0.y > a.maxY })
}

@Test func aNoteStaysOffItsOwnLine() {
  let line = (0...20).map { CGPoint(x: 100 + CGFloat($0) * 30, y: 500) }
  let size = CGSize(width: 100, height: 24)
  let onLine = line.map { CGRect(x: $0.x - 5, y: $0.y - 5, width: 10, height: 10) }
  let note = CanvasGeometry.noteFrame(for: size, along: line, in: air, avoid: [], keepOff: onLine)
  #expect(onLine.allSatisfy { note.intersection($0).isNull })
}

@Test func anOrderNamesItsThings() {
  #expect(CanvasItem.order("o", ["a", "b", "c"]).anchors == ["a", "b", "c"])
}
