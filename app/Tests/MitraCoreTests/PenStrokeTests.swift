import CoreGraphics
import MitraCore
import Foundation
import Testing

private let button = CGRect(x: 400, y: 300, width: 120, height: 36)

@Test func loopGoesRoundTheButtonWithoutTouchingIt() {
  let points = PenStroke.loop(around: button, squareness: 4, seed: 7)
  // Every point is outside the button, and none is far from it.
  for p in points {
    #expect(!button.contains(p))
    #expect(button.insetBy(dx: -40, dy: -40).contains(p))
  }
  // It goes all the way round: the points reach every side of the button.
  #expect(points.contains { $0.x < button.minX } && points.contains { $0.x > button.maxX })
  #expect(points.contains { $0.y < button.minY } && points.contains { $0.y > button.maxY })
}

@Test func loopGoesPastWhereItStarted() {
  let points = PenStroke.loop(around: button, seed: 3)
  let center = CGPoint(x: button.midX, y: button.midY)
  let angle = { (p: CGPoint) in atan2(Double(p.y - center.y), Double(p.x - center.x)) }
  var turned = 0.0
  for (a, b) in zip(points, points.dropFirst()) {
    var step = angle(b) - angle(a)
    if step > .pi { step -= 2 * .pi }
    if step < -.pi { step += 2 * .pi }
    turned += step
  }
  #expect(abs(turned) > 2 * .pi)
  #expect(points.first! != points.last!)
}

@Test func theSameSeedGivesTheSameShapeAndAnotherSeedAnother() {
  #expect(PenStroke.loop(around: button, seed: 1) == PenStroke.loop(around: button, seed: 1))
  #expect(PenStroke.loop(around: button, seed: 1) != PenStroke.loop(around: button, seed: 2))
}

@Test func arrowStopsShortOfItsTargetAndHasAHead() {
  let target = CGPoint(x: 200, y: 200)
  let start = CGPoint(x: 120, y: 140)
  let (shaft, head) = PenStroke.arrow(from: start, to: target, seed: 5)
  #expect(shaft.first == start)
  let tip = shaft.last!
  let gap = hypot(Double(target.x - tip.x), Double(target.y - tip.y))
  #expect(gap > 5 && gap <= 12.5)
  #expect(head.count == 3 && head[1] == tip)
  // Both wings point back towards where the arrow came from.
  for wing in [head[0], head[2]] {
    #expect(hypot(Double(wing.x - start.x), Double(wing.y - start.y)) < hypot(Double(tip.x - start.x), Double(tip.y - start.y)))
  }
}
