// The notch's look while Mitra thinks (Jai's pick, Dec 19): a soft four-point star that slowly
// turns and breathes beside the camera, with a smaller one on the other side, in the halo's colours.

import SwiftUI

/// One spark at one moment. `time` is in seconds; `phase` keeps the two sparks out of step.
struct ThinkingSpark: View {
  let time: Double
  let colors: [Color]
  var size: CGFloat = 16
  var phase: Double = 0
  var still = false

  var body: some View {
    let breath = still ? 0.6 : 0.5 + 0.5 * sin(time * 2.2 + phase)
    Sparkle()
      .fill(
        LinearGradient(
          colors: [colors[0], colors[1 % colors.count], colors[2 % colors.count]], startPoint: .topLeading,
          endPoint: .bottomTrailing)
      )
      .frame(width: size, height: size)
      .scaleEffect(0.82 + 0.22 * breath)
      .rotationEffect(.degrees(still ? 0 : time * 40 + phase * 30))
      .opacity(0.75 + 0.25 * breath)
      .shadow(color: colors[0].opacity(0.4 + 0.4 * breath), radius: 5)
      .frame(width: 18, height: 18)
  }
}

/// A four-point star with curved sides.
struct Sparkle: Shape {
  func path(in rect: CGRect) -> Path {
    let c = CGPoint(x: rect.midX, y: rect.midY)
    let r = min(rect.width, rect.height) / 2
    let points = [
      CGPoint(x: c.x, y: c.y - r), CGPoint(x: c.x + r, y: c.y), CGPoint(x: c.x, y: c.y + r), CGPoint(x: c.x - r, y: c.y),
    ]
    var p = Path()
    p.move(to: points[0])
    for i in 1...4 {
      let a = points[i - 1], b = points[i % 4]
      // Each side bends in towards the centre, which makes the soft star.
      p.addQuadCurve(to: b, control: CGPoint(x: c.x + (a.x + b.x - 2 * c.x) * 0.12, y: c.y + (a.y + b.y - 2 * c.y) * 0.12))
    }
    p.closeSubpath()
    return p
  }
}
