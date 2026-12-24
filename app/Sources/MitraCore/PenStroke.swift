// The shapes Mitra draws on the user's screen to point at something, as if with a red pen.
//
// Where it fits: CanvasPanel turns these points into lines and draws them in, one stroke at a
// time. Kept here, with no AppKit, so their shape can be tested.
//
//      ╭─────────╮        a loop goes once round the thing and a little past where it began,
//    ╭─│ Submit  │─╮      the way a hand circles a word. It wobbles a little and leans a little.
//    ╰──────────────╯
//
// The same seed always gives the same shape, so one highlight doesn't change while it is redrawn.

import CoreGraphics
import Foundation

public enum PenStroke {
  /// A loop around `rect`, in the same coordinates. `squareness` 2 is an oval; 4 hugs a button.
  public static func loop(around rect: CGRect, squareness: Double = 2, seed: UInt64) -> [CGPoint] {
    var random = SplitMix(seed: seed)
    let pad = Double(min(14, max(8, min(rect.width, rect.height) * 0.18)))
    // Big enough that the curve passes outside the rect's corners, then a pen's width of room.
    let corner = pow(2, 1 / squareness)
    let rx = Double(rect.width / 2) * corner + pad
    let ry = Double(rect.height / 2) * corner + pad
    let center = CGPoint(x: rect.midX, y: rect.midY)
    let start = random.next(in: -2.6 ... -2.0)  // a pen usually starts at the upper left
    let sweep = 2 * Double.pi * random.next(in: 1.07 ... 1.13)  // and goes a little past the start
    let lean = random.next(in: -0.03 ... 0.03)
    let wobble = (random.next(in: 0.015 ... 0.03), random.next(in: 0 ... 2 * .pi))
    let ripple = (random.next(in: 0.006 ... 0.014), random.next(in: 0 ... 2 * .pi))
    let steps = 96
    return (0...steps).map { i in
      let f = Double(i) / Double(steps)
      let t = start + sweep * f
      // Wider as it goes, so the end passes outside the start instead of meeting it.
      let grow = 1 + 0.06 * f + wobble.0 * sin(2 * t + wobble.1) + ripple.0 * sin(5 * t + ripple.1)
      let e = 2 / squareness
      let x = rx * grow * copysign(pow(abs(cos(t)), e), cos(t))
      let y = ry * grow * copysign(pow(abs(sin(t)), e), sin(t))
      return CGPoint(
        x: center.x + CGFloat(x * cos(lean) - y * sin(lean)), y: center.y + CGFloat(x * sin(lean) + y * cos(lean)))
    }
  }

  /// A slightly curved line from `start` that stops just short of `target`, and the two strokes of
  /// its head. Coordinates as given; nothing covers the target itself.
  public static func arrow(from start: CGPoint, to target: CGPoint, seed: UInt64) -> (shaft: [CGPoint], head: [CGPoint]) {
    var random = SplitMix(seed: seed)
    let dx = Double(target.x - start.x)
    let dy = Double(target.y - start.y)
    let length = max(hypot(dx, dy), 1)
    let (ux, uy) = (dx / length, dy / length)
    let gap = min(12, length * 0.2)
    let tip = CGPoint(x: target.x - CGFloat(ux * gap), y: target.y - CGFloat(uy * gap))
    // The curve bows to one side, as a quick stroke does.
    let bow = length * random.next(in: 0.08 ... 0.14) * (random.next(in: 0 ... 1) < 0.5 ? -1 : 1)
    let control = CGPoint(
      x: (start.x + tip.x) / 2 - CGFloat(uy * bow), y: (start.y + tip.y) / 2 + CGFloat(ux * bow))
    let steps = 28
    let shaft = (0...steps).map { i -> CGPoint in
      let t = CGFloat(i) / CGFloat(steps)
      let a = (1 - t) * (1 - t)
      let b = 2 * (1 - t) * t
      let c = t * t
      return CGPoint(x: a * start.x + b * control.x + c * tip.x, y: a * start.y + b * control.y + c * tip.y)
    }
    // The head follows the direction the line arrives in.
    let last = shaft[steps - 2]
    let angle = atan2(Double(tip.y - last.y), Double(tip.x - last.x))
    let size = min(16, max(10, length * 0.2))
    let wing = { (turn: Double) -> CGPoint in
      let a = angle + .pi + turn
      return CGPoint(x: tip.x + CGFloat(cos(a) * size), y: tip.y + CGFloat(sin(a) * size))
    }
    let head = [wing(random.next(in: 0.42 ... 0.52)), tip, wing(-random.next(in: 0.42 ... 0.52))]
    return (shaft, head)
  }
}

/// A small, fast random generator with a seed, so a drawing is the same every time it is made.
struct SplitMix {
  private var state: UInt64
  init(seed: UInt64) { state = seed }

  mutating func next() -> UInt64 {
    state &+= 0x9E37_79B9_7F4A_7C15
    var z = state
    z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
    z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
    return z ^ (z >> 31)
  }

  mutating func next(in range: ClosedRange<Double>) -> Double {
    range.lowerBound + (range.upperBound - range.lowerBound) * Double(next() >> 11) / Double(1 << 53)
  }
}
