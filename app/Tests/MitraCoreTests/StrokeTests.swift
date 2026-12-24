import CoreGraphics
import Testing

@testable import MitraCore

@Test func anEmptyStrokeIsNotAMark() {
  #expect(!Stroke().isMark)
}

@Test func aSinglePointIsNotAMark() {
  var s = Stroke()
  s.add(CGPoint(x: 50, y: 50))
  #expect(!s.isMark)
}

@Test func wobblingWithinNinePointsIsNotAMark() {
  var s = Stroke()
  s.add(CGPoint(x: 50, y: 50))
  s.add(CGPoint(x: 55, y: 53))
  s.add(CGPoint(x: 50, y: 59))  // 9 points straight below the start
  s.add(CGPoint(x: 46, y: 52))
  #expect(!s.isMark)
}

@Test func aTenPointLineIsAMark() {
  var s = Stroke()
  s.add(CGPoint(x: 50, y: 50))
  s.add(CGPoint(x: 60, y: 50))
  #expect(s.isMark)
}

@Test func aClosedCircleIsAMarkEvenThoughItEndsWhereItBegan() {
  var s = Stroke()
  let center = CGPoint(x: 100, y: 100)
  let radius = 20.0  // 40 points wide
  for step in 0...36 {
    let angle = Double(step) / 36 * 2 * .pi
    s.add(CGPoint(x: center.x + radius * cos(angle), y: center.y + radius * sin(angle)))
  }
  // It really is closed: the last point is back at the first (to rounding).
  #expect(abs(s.points.first!.x - s.points.last!.x) < 1e-9 && abs(s.points.first!.y - s.points.last!.y) < 1e-9)
  #expect(s.isMark)
}
