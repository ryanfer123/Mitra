// The canvas: what Mitra draws with its red pen on and between its widgets and the user's windows.
// See docs/canvas.md for the whole design.
//
// Where it fits: the helper sends each pen line the AI wrote as a canvas.draw message (CanvasItem).
// TurnMachine holds it until its sentence is spoken, and CanvasPanel draws it. The geometry here has
// no AppKit, so where a line starts, where a note goes and what a spotlight leaves lit can be tested.
//
// All rects are AppKit screen coordinates: origin at the bottom left, y going up.

import CoreGraphics
import Foundation

/// How a Connect line looks.
public enum ConnectStyle: String, Codable, Equatable, Sendable {
  /// A solid red pen line with an arrowhead.
  case pen
  /// Red dots, for a looser link such as "this goes with that".
  case dotted
  /// A thin pale line, for a link that shouldn't draw the eye.
  case subtle
}

/// One thing drawn with the pen. Which fields are set depends on `kind`.
public struct CanvasItem: Codable, Equatable, Sendable {
  public enum Kind: String, Codable, Equatable, Sendable {
    /// Names a box on the user's screen. It shows nothing by itself.
    case spot
    /// A line with an arrowhead from one anchor to another.
    case connect
    /// Handwritten words beside an anchor, with a short arrow to it.
    case callout
    /// Dims everything but one anchor while Mitra talks about it.
    case spotlight
    /// A hand-drawn loop round one or several anchors.
    case circle
    /// These anchors must stay visible: widgets keep clear of them.
    case keep
    /// Numbers these anchors 1, 2, 3 …, one more with each sentence.
    case order
  }

  public var kind: Kind
  public var id: String
  /// spot: the box, in 0..1000 units of the captured display, 0,0 at the top left.
  public var box: ScreenAnchor?
  /// connect
  public var from: String?
  public var to: String?
  public var style: ConnectStyle?
  public var note: String?
  /// callout and spotlight
  public var at: String?
  /// callout
  public var text: String?
  /// circle, keep and order
  public var around: [String]?

  public init(
    kind: Kind, id: String, box: ScreenAnchor? = nil, from: String? = nil, to: String? = nil,
    style: ConnectStyle? = nil, note: String? = nil, at: String? = nil, text: String? = nil, around: [String]? = nil
  ) {
    self.kind = kind
    self.id = id
    self.box = box
    self.from = from
    self.to = to
    self.style = style
    self.note = note
    self.at = at
    self.text = text
    self.around = around
  }

  public static func spot(_ id: String, _ box: ScreenAnchor) -> CanvasItem { CanvasItem(kind: .spot, id: id, box: box) }
  public static func connect(_ id: String, from: String, to: String, style: ConnectStyle = .pen, note: String? = nil)
    -> CanvasItem
  { CanvasItem(kind: .connect, id: id, from: from, to: to, style: style, note: note) }
  public static func callout(_ id: String, at: String, text: String) -> CanvasItem {
    CanvasItem(kind: .callout, id: id, at: at, text: text)
  }
  public static func spotlight(_ id: String, at: String) -> CanvasItem { CanvasItem(kind: .spotlight, id: id, at: at) }
  public static func circle(_ id: String, around: [String]) -> CanvasItem { CanvasItem(kind: .circle, id: id, around: around) }
  public static func keep(_ id: String, around: [String]) -> CanvasItem { CanvasItem(kind: .keep, id: id, around: around) }
  public static func order(_ id: String, _ things: [String]) -> CanvasItem { CanvasItem(kind: .order, id: id, around: things) }

  /// Every anchor this item needs before it can be drawn.
  public var anchors: [String] {
    switch kind {
    case .spot: []
    case .connect: [from, to].compactMap { $0 }
    case .callout, .spotlight: at.map { [$0] } ?? []
    case .circle, .keep, .order: around ?? []
    }
  }
}

/// A window on the user's screen when the snapshot was taken, so the AI can judge what matters.
public struct ScreenWindow: Codable, Equatable, Sendable {
  public var app: String
  /// In 0..1000 units of the captured display, 0,0 at the top left.
  public var box: ScreenAnchor
  /// Only on the window the user is working in.
  public var front: Bool?

  public init(app: String, box: ScreenAnchor, front: Bool? = nil) {
    self.app = app
    self.box = box
    self.front = front
  }
}

/// The windows in `frames` (AppKit screen coordinates, front-most first) as the AI is told about
/// them: only those on `display`, cut to it, in its 0..1000 units, at most 12. Tiny ones are left out.
public func screenWindows(
  _ frames: [(app: String, frame: CGRect, isFront: Bool)], on display: CGRect
) -> [ScreenWindow] {
  var out: [ScreenWindow] = []
  for (app, frame, isFront) in frames {
    guard let box = boxOnDisplay(frame, display) else { continue }
    out.append(ScreenWindow(app: String(decoding: app.utf16.prefix(60), as: UTF16.self), box: box, front: isFront && !out.contains { $0.front == true } ? true : nil))
    if out.count == 12 { break }
  }
  return out
}

public enum CanvasGeometry {
  /// Where a line from `a` to `b` leaves `a` and reaches `b`: on each rect's edge, along the line
  /// between their centres. Nil when one holds the other's centre, so no line can be seen.
  public static func connectEnds(from a: CGRect, to b: CGRect) -> (start: CGPoint, end: CGPoint)? {
    let ca = CGPoint(x: a.midX, y: a.midY)
    let cb = CGPoint(x: b.midX, y: b.midY)
    guard !a.contains(cb), !b.contains(ca) else { return nil }
    return (edge(of: a, toward: cb), edge(of: b, toward: ca))
  }

  /// The point where a ray from the centre of `rect` towards `point` leaves the rect.
  public static func edge(of rect: CGRect, toward point: CGPoint) -> CGPoint {
    let c = CGPoint(x: rect.midX, y: rect.midY)
    let dx = point.x - c.x
    let dy = point.y - c.y
    guard dx != 0 || dy != 0 else { return c }
    let sx = dx == 0 ? CGFloat.infinity : (rect.width / 2) / abs(dx)
    let sy = dy == 0 ? CGFloat.infinity : (rect.height / 2) / abs(dy)
    let s = min(sx, sy)
    return CGPoint(x: c.x + dx * s, y: c.y + dy * s)
  }

  /// Where handwritten words of `size` go beside `anchor`: on the side with the most room inside
  /// `screen`, `gap` away, never over `avoid`. Right, left, below and above are tried in that order
  /// of preference when they fit equally.
  public static func calloutFrame(
    for size: CGSize, beside anchor: CGRect, in screen: CGRect, avoid: [CGRect] = [], gap: CGFloat = 36
  ) -> CGRect {
    let room = screen.insetBy(dx: 12, dy: 12)
    let options = [
      CGRect(x: anchor.maxX + gap, y: anchor.midY - size.height / 2, width: size.width, height: size.height),
      CGRect(x: anchor.minX - gap - size.width, y: anchor.midY - size.height / 2, width: size.width, height: size.height),
      CGRect(x: anchor.midX - size.width / 2, y: anchor.minY - gap - size.height, width: size.width, height: size.height),
      CGRect(x: anchor.midX - size.width / 2, y: anchor.maxY + gap, width: size.width, height: size.height),
    ]
    func outside(_ frame: CGRect) -> CGFloat {
      let inside = frame.intersection(room)
      return frame.width * frame.height - (inside.isNull ? 0 : inside.width * inside.height)
    }
    func covered(_ frame: CGRect) -> CGFloat {
      avoid.reduce(0) { total, rect in
        let hit = frame.intersection(rect)
        return total + (hit.isNull ? 0 : hit.width * hit.height)
      }
    }
    let best = options.enumerated().min { lhs, rhs in
      let l = outside(lhs.element) * 4 + covered(lhs.element)
      let r = outside(rhs.element) * 4 + covered(rhs.element)
      return l != r ? l < r : lhs.offset < rhs.offset
    }!.element
    // Whatever side won, keep it on the screen.
    let x = min(max(best.minX, room.minX), max(room.minX, room.maxX - best.width))
    let y = min(max(best.minY, room.minY), max(room.minY, room.maxY - best.height))
    return CGRect(x: x, y: y, width: best.width, height: best.height)
  }

  /// A line between two things that stand close together, such as two cards side by side: an arc
  /// that leaves the top of one and comes down on the top of the other, like a bracket, so it can
  /// be seen at all. "Top" is the side of smaller y, as on a canvas whose 0,0 is at the top left. If
  /// the arc would leave `room`, it goes under them instead. The points run from `a` to `b`.
  public static func bridge(from a: CGRect, to b: CGRect, in room: CGRect, lift: CGFloat = 56) -> [CGPoint] {
    let over = min(a.minY, b.minY) - lift >= room.minY + 10
    let start = CGPoint(x: a.midX, y: over ? a.minY - 6 : a.maxY + 6)
    let end = CGPoint(x: b.midX, y: over ? b.minY - 6 : b.maxY + 6)
    // A quadratic curve peaks halfway to its control point.
    let peak = over ? min(start.y, end.y) - lift : max(start.y, end.y) + lift
    let control = CGPoint(x: (start.x + end.x) / 2, y: 2 * peak - (start.y + end.y) / 2)
    return (0...24).map { i in
      let t = CGFloat(i) / 24
      let (p, q, r) = ((1 - t) * (1 - t), 2 * (1 - t) * t, t * t)
      return CGPoint(x: p * start.x + q * control.x + r * end.x, y: p * start.y + q * control.y + r * end.y)
    }
  }

  /// A side of a box, for a line that goes round instead of across.
  public enum Side: CaseIterable, Sendable { case top, bottom, left, right }

  /// A curve that leaves `a` from one side and comes back to `b` on the same side, bulging out by
  /// `lift` past both, like a bracket. The points run from `a` to `b`.
  public static func arc(from a: CGRect, to b: CGRect, side: Side, lift: CGFloat) -> [CGPoint] {
    let start: CGPoint
    let end: CGPoint
    let control: CGPoint
    switch side {
    case .top, .bottom:
      let top = side == .top
      start = CGPoint(x: a.midX, y: top ? a.minY - 6 : a.maxY + 6)
      end = CGPoint(x: b.midX, y: top ? b.minY - 6 : b.maxY + 6)
      let peak = top ? min(start.y, end.y) - lift : max(start.y, end.y) + lift
      control = CGPoint(x: (start.x + end.x) / 2, y: 2 * peak - (start.y + end.y) / 2)
    case .left, .right:
      let left = side == .left
      start = CGPoint(x: left ? a.minX - 6 : a.maxX + 6, y: a.midY)
      end = CGPoint(x: left ? b.minX - 6 : b.maxX + 6, y: b.midY)
      let peak = left ? min(start.x, end.x) - lift : max(start.x, end.x) + lift
      control = CGPoint(x: 2 * peak - (start.x + end.x) / 2, y: (start.y + end.y) / 2)
    }
    return (0...24).map { i in
      let t = CGFloat(i) / 24
      let (p, q, r) = ((1 - t) * (1 - t), 2 * (1 - t) * t, t * t)
      return CGPoint(x: p * start.x + q * control.x + r * end.x, y: p * start.y + q * control.y + r * end.y)
    }
  }

  /// The way a line from `a` to `b` should go: straight from edge to edge when nothing is in the way,
  /// otherwise round the side that crosses the least of `avoid` (cards, things kept in view), so a
  /// line never runs over a card's title or text it isn't pointing at. Points near `a` and `b`
  /// themselves don't count, because the line has to leave one and reach the other. Nil when one
  /// holds the other, so no line can be seen. `straight` says whether to draw it as one quick stroke.
  public static func route(
    from a: CGRect, to b: CGRect, avoid: [CGRect], in room: CGRect
  ) -> (points: [CGPoint], straight: Bool)? {
    let ca = CGPoint(x: a.midX, y: a.midY)
    let cb = CGPoint(x: b.midX, y: b.midY)
    guard !a.contains(cb), !b.contains(ca) else { return nil }
    let near = [a.insetBy(dx: -12, dy: -12), b.insetBy(dx: -12, dy: -12)]
    func score(_ points: [CGPoint]) -> CGFloat {
      var blocked: CGFloat = 0
      var length: CGFloat = 0
      for (i, p) in points.enumerated() {
        if i > 0 { length += hypot(p.x - points[i - 1].x, p.y - points[i - 1].y) }
        if !room.contains(p) { blocked += 4 }
        if near.contains(where: { $0.contains(p) }) { continue }
        if avoid.contains(where: { $0.contains(p) }) { blocked += 1 }
      }
      return blocked * 1000 + length
    }
    // Each way with a small bias: a straight stroke is what a hand draws first, and a bracket that
    // hugs the boxes too tightly or swings too wide looks worse than a medium one.
    var options: [(points: [CGPoint], straight: Bool, bias: CGFloat)] = []
    if let ends = connectEnds(from: a.insetBy(dx: -6, dy: -6), to: b.insetBy(dx: -6, dy: -6)),
      hypot(ends.end.x - ends.start.x, ends.end.y - ends.start.y) >= 56
    {
      let line = (0...24).map { i -> CGPoint in
        let t = CGFloat(i) / 24
        return CGPoint(x: ends.start.x + (ends.end.x - ends.start.x) * t, y: ends.start.y + (ends.end.y - ends.start.y) * t)
      }
      options.append((line, true, -40))
    }
    for side in Side.allCases {
      for (lift, bias): (CGFloat, CGFloat) in [(4, 80), (10, 60), (28, 0), (56, 15)] {
        options.append((arc(from: a, to: b, side: side, lift: lift), false, bias))
      }
    }
    guard let best = options.min(by: { score($0.points) + $0.bias < score($1.points) + $1.bias }) else { return nil }
    return (best.points, best.straight)
  }

  /// An arrowhead at the end of `points`, pointing the way the line arrives: the two wings and the tip.
  public static func arrowHead(on points: [CGPoint], size: CGFloat = 12) -> [CGPoint] {
    guard points.count >= 2, let tip = points.last else { return [] }
    let from = points[points.count - 2]
    let angle = atan2(Double(tip.y - from.y), Double(tip.x - from.x))
    let wing = { (turn: Double) in
      CGPoint(x: tip.x + CGFloat(cos(angle + .pi + turn)) * size, y: tip.y + CGFloat(sin(angle + .pi + turn)) * size)
    }
    return [wing(0.47), tip, wing(-0.47)]
  }

  /// Where a line's note goes: beside a point near the middle of the line, on the spot that covers
  /// the least of `avoid` and stays in `room`. Nearer the middle wins a tie.
  /// `keepOff` (the line itself, its arrowhead) is far worse to cover than `avoid`.
  public static func noteFrame(
    for size: CGSize, along points: [CGPoint], in room: CGRect, avoid: [CGRect], keepOff: [CGRect] = []
  ) -> CGRect {
    guard !points.isEmpty else { return CGRect(origin: .zero, size: size) }
    let inner = room.insetBy(dx: 12, dy: 12)
    var best = CGRect.null
    var bestScore = CGFloat.infinity
    for (rank, t) in [0.5, 0.4, 0.6, 0.3, 0.7, 0.2, 0.8].enumerated() {
      let p = points[min(points.count - 1, Int((Double(points.count - 1) * t).rounded()))]
      let gap: CGFloat = 8
      let options = [
        CGRect(x: p.x - size.width / 2, y: p.y - gap - size.height, width: size.width, height: size.height),
        CGRect(x: p.x - size.width / 2, y: p.y + gap, width: size.width, height: size.height),
        CGRect(x: p.x + gap, y: p.y - size.height / 2, width: size.width, height: size.height),
        CGRect(x: p.x - gap - size.width, y: p.y - size.height / 2, width: size.width, height: size.height),
      ]
      for frame in options {
        let seen = frame.intersection(inner)
        let outside = frame.width * frame.height - (seen.isNull ? 0 : seen.width * seen.height)
        let covered = avoid.reduce(CGFloat(0)) { total, rect in
          let hit = frame.intersection(rect)
          return total + (hit.isNull ? 0 : hit.width * hit.height)
        }
        let onLine = keepOff.reduce(CGFloat(0)) { total, rect in
          let hit = frame.intersection(rect)
          return total + (hit.isNull ? 0 : hit.width * hit.height)
        }
        let score = outside * 4 + covered + onLine * 30 + CGFloat(rank)
        if score < bestScore {
          bestScore = score
          best = frame
        }
      }
    }
    return best
  }

  /// The lit window a spotlight leaves around `anchor`, a little larger, inside the screen.
  public static func spotlightHole(_ anchor: CGRect, in screen: CGRect, padding: CGFloat = 14) -> CGRect {
    anchor.insetBy(dx: -padding, dy: -padding).intersection(screen)
  }

  /// One rect round all of these, for a loop round several things.
  public static func union(_ rects: [CGRect]) -> CGRect? {
    guard var all = rects.first else { return nil }
    for rect in rects.dropFirst() { all = all.union(rect) }
    return all
  }
}

/// A name the pen can point at: a statement's name (`day1`, `map`), maybe with a part's number
/// (`day1.2`), as the helper accepts them. Same rule as ANCHOR_NAME in helper/src/protocol.ts.
public func isAnchorName(_ name: String) -> Bool {
  name.wholeMatch(of: /[A-Za-z_][A-Za-z0-9_]{0,39}(\.[0-9]{1,2})?/) != nil
}
