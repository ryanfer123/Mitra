// The canvas: one see-through, click-through layer over the whole display, where Mitra draws with
// its red pen while it talks.
//
// The AI never gives this file a position. It names things: a Spot it marked on the user's screen,
// or a part of one of its widgets ("day1", "day1.2", "map"). Where those things are right now comes
// from the snapshot (Spots) and from the widget pages (DrawingPanel.anchors), so a line between two
// widgets follows them when they move or grow. What can be drawn (docs/canvas.md):
//
//   Circle(a | [a, b])        a loop of the pen round one thing or several, as one group
//   Connect(a, b, style, note) a line from one thing to another: pen, dotted or subtle
//   Callout(a, text)          a few handwritten words beside a thing, with a short arrow to it
//   Spotlight(a)              everything but that thing dims, until Mitra stops talking
//   Keep([a, b])              nothing drawn: widgets stay off these things
//   Order([a, b, c])          a pen number on each, 1, 2, 3, one more with each sentence
//
// A verb whose things aren't on the screen yet (a card that hasn't appeared) waits and is drawn the
// moment they are. Mitra never presses a button itself: it circles it, and the user clicks. Pen marks
// stay until the user clicks near a marked thing, presses Esc or Clear, or asks something new.
//
// The walkthrough also draws here, with ScreenMarks (show(_:on:)).

import AppKit
import MitraCore
import QuartzCore

@MainActor
final class CanvasPanel {
  /// Something appeared or went, so the Clear pill can show or hide.
  var onChanged: () -> Void = {}
  /// What widgets must stay off changed (a Keep, or a newly circled Spot).
  var onKeepChanged: () -> Void = {}
  /// Where the widgets' named parts are now, in global AppKit coordinates.
  var widgetAnchors: () -> [String: CGRect] = { [:] }
  /// The widget windows on screen. Handwriting never goes on top of them.
  var widgetFrames: () -> [CGRect] = { [] }

  private static let fadeDuration = Duration.milliseconds(280)
  private static let clickDismissPadding: CGFloat = 28
  /// How long one stroke of the pen takes to draw.
  private static let drawDuration = 0.5

  /// The red pen. A little deeper than the user's own marks, so the two can be told apart.
  static let inkColor = CGColor(srgbRed: 0.90, green: 0.16, blue: 0.14, alpha: 1)
  /// A quiet grey line, for a link that should not shout.
  private static let subtleColor = CGColor(srgbRed: 0.52, green: 0.54, blue: 0.58, alpha: 0.9)

  private var overlay: CanvasWindow?
  private var screen: NSScreen?
  private var fadeTask: Task<Void, Never>?
  private var clickMonitor: Any?

  /// Spots in global AppKit coordinates, by name.
  private var spots: [String: CGRect] = [:]
  /// Every verb of this answer in the order it came. A later one with the same id replaces it.
  private var items: [CanvasItem] = []
  /// When each verb first appeared, so a stroke that is redrawn mid-way keeps drawing smoothly.
  private var startedAt: [String: CFTimeInterval] = [:]
  /// How many of each Order's numbers the voice has reached.
  private var shown: [String: Int] = [:]
  /// The walkthrough's marks, in global AppKit coordinates.
  private var marks: [(mark: ScreenMark, rect: CGRect)] = []

  /// Global AppKit rects of what the pen points at: a click near one clears the pen.
  private(set) var activeScreenRects: [CGRect] = []
  /// What widgets should leave in view: kept things, and things the pen marked on the screen.
  private(set) var keepClearRects: [CGRect] = []

  /// Whether anything is drawn, for the Clear pill.
  var hasDrawing: Bool { !marks.isEmpty || items.contains { $0.kind != .spot && $0.kind != .keep } }

  // ---- what the app asks for ----

  /// The walkthrough's marks: rings, circles and arrows with a label. They replace the marks before
  /// them; the answer's drawing stays. Returns their rects in global AppKit coordinates.
  @discardableResult
  func show(_ newMarks: [ScreenMark], on screen: NSScreen) -> [CGRect] {
    use(screen)
    marks = newMarks.map { ($0, MitraCore.screenRect(for: $0, in: screen.frame)) }
    for (mark, _) in marks { startedAt["mark:\(mark.x),\(mark.y),\(mark.style.rawValue)"] = CACurrentMediaTime() }
    redraw()
    return marks.map(\.rect)
  }

  /// One verb from the AI. Spots are in the units of `screen`, the display the snapshot was of.
  func draw(_ item: CanvasItem, on screen: NSScreen) {
    use(screen)
    if item.kind == .spotlight { items.removeAll { $0.kind == .spotlight } }  // one at a time
    items.removeAll { $0.id == item.id }
    items.append(item)
    if item.kind == .spot, let box = item.box {
      spots[item.id] = MitraCore.screenRect(
        for: ScreenMark(x: box.x, y: box.y, width: box.width, height: box.height), in: screen.frame)
    }
    if startedAt[item.id] == nil || item.kind != .spot { startedAt[item.id] = CACurrentMediaTime() }
    if item.kind == .order {
      shown[item.id] = 1
      startedAt["\(item.id)#0"] = CACurrentMediaTime()
    }
    redraw()
  }

  /// The voice reached the `count`th thing of an Order: its number is written now.
  func reveal(order id: String, count: Int) {
    guard let item = items.first(where: { $0.id == id && $0.kind == .order }) else { return }
    let total = item.around?.count ?? 0
    let before = shown[id] ?? 1
    let now = min(max(count, before), total)
    guard now > before else { return }
    for index in before..<now { startedAt["\(id)#\(index)"] = CACurrentMediaTime() }
    shown[id] = now
    redraw()
  }

  /// A widget moved, grew or showed a new part: draw again where things are now. A dragged window
  /// says it moved on every mouse event, and several windows can say so at once, so all the moves of
  /// one pass of the run loop make one redraw.
  func anchorsMoved() {
    guard !items.isEmpty, !redrawQueued else { return }
    redrawQueued = true
    DispatchQueue.main.async { [weak self] in
      guard let self else { return }
      self.redrawQueued = false
      if !self.items.isEmpty { self.redraw() }
    }
  }
  private var redrawQueued = false

  /// Mitra stopped talking: the dimming goes, the rest of the pen stays, and every number of an
  /// Order is written, even if the answer had fewer sentences than things.
  func answerEnded() {
    let orders = items.filter { $0.kind == .order }
    for order in orders { reveal(order: order.id, count: order.around?.count ?? 0) }
    guard items.contains(where: { $0.kind == .spotlight }) else { return }
    items.removeAll { $0.kind == .spotlight }
    redraw()
  }

  /// Everything goes at once: a new question, Esc, or the Clear pill.
  func clear() {
    fadeTask?.cancel()
    fadeTask = nil
    removeClickMonitor()
    let hadKeep = !keepClearRects.isEmpty
    items = []
    spots = [:]
    shown = [:]
    marks = []
    startedAt = [:]
    activeScreenRects = []
    keepClearRects = []
    if let overlay {
      CATransaction.begin()
      CATransaction.setDisableActions(true)
      overlay.canvas.sublayers?.forEach { $0.removeFromSuperlayer() }
      overlay.canvas.opacity = 1
      CATransaction.commit()
      overlay.orderOut(nil)
    }
    onChanged()
    if hadKeep { onKeepChanged() }
  }

  // ---- drawing ----

  private func use(_ screen: NSScreen) {
    if let current = self.screen, current.frame != screen.frame, hasDrawing || !spots.isEmpty { clear() }
    self.screen = screen
  }

  /// Draw every verb whose things can be found, from scratch. Each verb keeps its own start time,
  /// so redrawing never makes a stroke start over.
  private func redraw() {
    guard let screen else { return }
    let window = overlayWindow(for: screen)
    let picture = Self.compose(
      items: items, spots: spots, anchors: widgetAnchors(), marks: marks, startedAt: startedAt, shown: shown,
      screen: screen.frame, visible: screen.visibleFrame, widgets: widgetFrames(), scale: screen.backingScaleFactor,
      still: NSWorkspace.shared.accessibilityDisplayShouldReduceMotion)

    CATransaction.begin()
    CATransaction.setDisableActions(true)
    window.canvas.opacity = 1
    window.canvas.sublayers?.forEach { $0.removeFromSuperlayer() }
    for layer in picture.layers { window.canvas.addSublayer(layer) }
    CATransaction.commit()

    let keep = picture.keep + picture.pointedAt
    let keepChanged = keep != keepClearRects
    activeScreenRects = picture.pointedAt
    keepClearRects = keep
    if hasDrawing {
      window.orderFrontRegardless()
      if clickMonitor == nil { installClickMonitor() }
    } else {
      window.orderOut(nil)
      removeClickMonitor()
    }
    onChanged()
    if keepChanged { onKeepChanged() }
  }

  /// What the pen draws for these verbs, as layers for a canvas over `screen` (its top left at 0,0),
  /// bottom first. Also where the pen points and what must stay in view, in global coordinates.
  /// Pure apart from reading the clock, so the snapshot pictures draw with exactly this code.
  static func compose(
    items: [CanvasItem], spots: [String: CGRect], anchors: [String: CGRect],
    marks: [(mark: ScreenMark, rect: CGRect)], startedAt: [String: CFTimeInterval], shown: [String: Int] = [:],
    screen frame: CGRect, visible visibleFrame: CGRect, widgets widgetFrames: [CGRect], scale: CGFloat, still: Bool
  ) -> (layers: [CALayer], pointedAt: [CGRect], keep: [CGRect]) {
    let local = { (rect: CGRect) in
      CGRect(x: rect.minX - frame.minX, y: frame.maxY - rect.maxY, width: rect.width, height: rect.height)
    }
    func find(_ name: String) -> CGRect? { (spots[name] ?? anchors[name]).map(local) }
    let bounds = CGRect(origin: .zero, size: frame.size)
    let visible = local(visibleFrame)

    var pointedAt: [CGRect] = marks.map(\.rect)
    var keep: [CGRect] = []  // global, like the Spots
    var taken: [CGRect] = widgetFrames.map(local)  // where handwriting may not go
    var layers: [CALayer] = []
    var spotlight: CALayer?

    let pen = Pen(scale: scale, bounds: bounds, still: still)

    for item in items {
      let start = startedAt[item.id] ?? CACurrentMediaTime()
      switch item.kind {
      case .spot:
        continue
      case .keep:
        let rects = (item.around ?? []).compactMap { spots[$0] }
        if let all = CanvasGeometry.union(rects) { keep.append(all) }
      case .circle:
        let names = item.around ?? []
        let rects = names.compactMap(find)
        guard !rects.isEmpty, rects.count == names.count, let all = CanvasGeometry.union(rects) else { continue }
        let box = Self.atLeast(all, 28)
        let path = Pen.smooth(PenStroke.loop(around: box, squareness: 2, seed: Self.seed(item.id)))
        layers.append(pen.stroke(path, start: start))
        taken.append(path.boundingBoxOfPath)
        pointedAt += names.compactMap { spots[$0] }
      case .connect:
        guard let from = item.from.flatMap(find), let to = item.to.flatMap(find) else { continue }
        let style = item.style ?? .pen
        let color = style == .subtle ? Self.subtleColor : Self.inkColor
        let width: CGFloat = style == .pen ? 3.5 : style == .dotted ? 3 : 2
        let dash: [NSNumber]? = style == .dotted ? [0.01, 8] : nil
        // Straight from edge to edge when nothing is in the way; otherwise round the side that
        // crosses no card's title or text, like a bracket.
        guard let way = CanvasGeometry.route(from: from, to: to, avoid: taken, in: visible) else { continue }
        let shaft: [CGPoint]
        let head: [CGPoint]
        if way.straight, let first = way.points.first, let last = way.points.last {
          (shaft, head) = PenStroke.arrow(from: first, to: last, seed: Self.seed(item.id))
        } else {
          shaft = way.points
          head = CanvasGeometry.arrowHead(on: shaft)
        }
        layers.append(pen.stroke(Pen.smooth(shaft), start: start, color: color, width: width, dash: dash))
        layers.append(
          pen.stroke(Pen.lines(head), start: start, delay: Self.drawDuration * 0.85, color: color, width: width))
        if let note = item.note, !note.isEmpty {
          let size = Pen.measure(note, size: 15)
          // Off the cards, and never on its own line or arrowhead.
          let tip = Pen.lines(head).boundingBoxOfPath.insetBy(dx: -8, dy: -8)
          let onLine = shaft.map { CGRect(x: $0.x - 11, y: $0.y - 11, width: 22, height: 22) } + [tip]
          let spot = CanvasGeometry.noteFrame(for: size, along: shaft, in: visible, avoid: taken, keepOff: onLine)
          layers.append(pen.words(note, in: spot, size: 15, start: start, color: color))
          taken.append(spot)
        }
        taken.append(Pen.smooth(shaft).boundingBoxOfPath.insetBy(dx: -4, dy: -4))
        pointedAt += [item.from, item.to].compactMap { $0.flatMap { spots[$0] } }
      case .callout:
        guard let at = item.at, let target = find(at), let text = item.text, !text.isEmpty else { continue }
        let size = Pen.measure(text, size: 18)
        let others = items.filter { $0.id != item.id }.flatMap(\.anchors).compactMap(find)
        let spot = CanvasGeometry.calloutFrame(for: size, beside: target, in: visible, avoid: taken + others + [target])
        layers.append(pen.words(text, in: spot, size: 18, start: start))
        // A short arrow from the words to the thing, drawn once the words are written.
        let from = CanvasGeometry.edge(of: spot.insetBy(dx: -6, dy: -4), toward: CGPoint(x: target.midX, y: target.midY))
        let to = CanvasGeometry.edge(of: target.insetBy(dx: -8, dy: -8), toward: from)
        if hypot(to.x - from.x, to.y - from.y) > 18 {
          let (shaft, head) = PenStroke.arrow(from: from, to: to, seed: Self.seed(item.id + ".arrow"))
          layers.append(pen.stroke(Pen.smooth(shaft), start: start, delay: 0.45, width: 3))
          layers.append(pen.stroke(Pen.lines(head), start: start, delay: 0.45 + Self.drawDuration * 0.85, width: 3))
        }
        taken.append(spot)
        if let target = spots[at] { pointedAt.append(target) }
      case .order:
        // A pen number at the top left corner of each thing, as far as the voice has got.
        let names = item.around ?? []
        let count = min(shown[item.id] ?? 1, names.count)
        for (index, name) in names.prefix(count).enumerated() {
          guard let target = find(name) else { continue }
          // On a card's corner; beside a small thing, such as a point on a chart, so it stays seen.
          let out: CGFloat = min(target.width, target.height) < 60 ? 18 : 2
          let center = CGPoint(
            x: min(max(target.minX - out, 20), bounds.maxX - 20), y: min(max(target.minY - out, 20), bounds.maxY - 20))
          let first = startedAt["\(item.id)#\(index)"] ?? start
          layers += pen.badge(index + 1, at: center, start: first, seed: Self.seed("\(item.id)#\(index)"))
          taken.append(CGRect(x: center.x - 18, y: center.y - 18, width: 36, height: 36))
          if let thing = spots[name] { pointedAt.append(thing) }
        }
      case .spotlight:
        guard let at = item.at, let target = find(at) else { continue }
        spotlight = pen.dim(bounds, leaving: CanvasGeometry.spotlightHole(target, in: bounds), start: start)
      }
    }
    for (mark, rect) in marks {
      let key = "mark:\(mark.x),\(mark.y),\(mark.style.rawValue)"
      layers += pen.mark(mark, at: local(rect), start: startedAt[key] ?? CACurrentMediaTime())
    }
    return ((spotlight.map { [$0] } ?? []) + layers, pointedAt, keep)
  }

  private static func atLeast(_ rect: CGRect, _ side: CGFloat) -> CGRect {
    let w = max(rect.width, side)
    let h = max(rect.height, side)
    return CGRect(x: rect.midX - w / 2, y: rect.midY - h / 2, width: w, height: h)
  }

  /// A seed from the verb's name, so a stroke keeps its shape while the things it joins move.
  private static func seed(_ name: String) -> UInt64 {
    name.utf8.reduce(0xCBF2_9CE4_8422_2325) { ($0 ^ UInt64($1)) &* 0x0000_0100_0000_01B3 }
  }

  // ---- window and clicks ----

  private func overlayWindow(for screen: NSScreen) -> CanvasWindow {
    if let existing = overlay, existing.frame == screen.frame {
      existing.canvas.contentsScale = screen.backingScaleFactor
      return existing
    }
    overlay?.orderOut(nil)
    let created = CanvasWindow(screen: screen)
    overlay = created
    return created
  }

  private func installClickMonitor() {
    removeClickMonitor()
    clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: .leftMouseDown) { [weak self] _ in
      let point = NSEvent.mouseLocation
      Task { @MainActor [weak self] in self?.clicked(at: point) }
    }
  }

  private func removeClickMonitor() {
    if let clickMonitor {
      NSEvent.removeMonitor(clickMonitor)
      self.clickMonitor = nil
    }
  }

  /// The user clicked the thing the pen pointed at: the job is done, so the pen goes.
  private func clicked(at point: CGPoint) {
    let hit = activeScreenRects.contains {
      $0.insetBy(dx: -Self.clickDismissPadding, dy: -Self.clickDismissPadding).contains(point)
    }
    if hit { fadeOutAndClear() }
  }

  private func fadeOutAndClear() {
    removeClickMonitor()
    guard let overlay, overlay.isVisible, !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else {
      clear()
      return
    }
    fadeTask?.cancel()
    CATransaction.begin()
    CATransaction.setAnimationDuration(Self.fadeDuration / .seconds(1))
    overlay.canvas.opacity = 0
    CATransaction.commit()
    fadeTask = Task { [weak self] in
      try? await Task.sleep(for: Self.fadeDuration)
      guard !Task.isCancelled else { return }
      self?.clear()
    }
  }
}

/// Makes the layers of the pen. Every stroke is drawn in from its first point to its last; a stroke
/// drawn again keeps its first start time, so it carries on instead of starting over.
@MainActor
struct Pen {
  let scale: CGFloat
  let bounds: CGRect
  /// Reduce Motion: everything appears at once.
  let still: Bool

  static let drawDuration = 0.5

  /// The handwriting: Noteworthy is a Mac font that reads like a quick note in pen.
  static func font(_ size: CGFloat) -> NSFont {
    NSFont(name: "Noteworthy-Bold", size: size) ?? NSFont(name: "ChalkboardSE-Bold", size: size)
      ?? .systemFont(ofSize: size, weight: .semibold)
  }

  static func measure(_ text: String, size: CGFloat) -> CGSize {
    let box = (text as NSString).boundingRect(
      with: CGSize(width: 260, height: 200), options: [.usesLineFragmentOrigin],
      attributes: [.font: font(size)])
    return CGSize(width: ceil(box.width) + 4, height: ceil(box.height) + 2)
  }

  static func smooth(_ points: [CGPoint]) -> CGPath {
    let path = CGMutablePath()
    guard let first = points.first else { return path }
    path.move(to: first)
    // Through the midpoints, so the line has no corners.
    for (a, b) in zip(points, points.dropFirst()) {
      path.addQuadCurve(to: CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2), control: a)
    }
    if let last = points.last { path.addLine(to: last) }
    return path
  }

  static func lines(_ points: [CGPoint]) -> CGPath {
    let path = CGMutablePath()
    path.addLines(between: points)
    return path
  }

  func stroke(
    _ path: CGPath, start: CFTimeInterval, delay: Double = 0, color: CGColor = CanvasPanel.inkColor,
    width: CGFloat = 3.5, dash: [NSNumber]? = nil
  ) -> CALayer {
    let ink = CAShapeLayer()
    ink.frame = bounds
    ink.contentsScale = scale
    ink.path = path
    ink.strokeColor = color
    ink.fillColor = nil
    ink.lineWidth = width
    ink.lineCap = .round
    ink.lineJoin = .round
    ink.lineDashPattern = dash
    // A soft shadow so the ink reads on light and dark pages. Its shape is given, so it isn't
    // worked out again on every frame.
    ink.shadowColor = CGColor(gray: 0, alpha: 1)
    ink.shadowOpacity = 0.22
    ink.shadowRadius = 2
    ink.shadowOffset = CGSize(width: 0, height: 1)
    ink.shadowPath = path.copy(strokingWithWidth: width + 0.5, lineCap: .round, lineJoin: .round, miterLimit: 1)
    animate(ink, keyPath: "strokeEnd", from: 0, to: 1, start: start + delay, duration: Self.drawDuration)
    return ink
  }

  /// Handwritten words in `frame`, written in from left to right.
  func words(
    _ text: String, in frame: CGRect, size: CGFloat, start: CFTimeInterval, color: CGColor = CanvasPanel.inkColor
  ) -> CALayer {
    let layer = CATextLayer()
    layer.frame = frame
    layer.contentsScale = scale
    layer.isWrapped = true
    layer.string = NSAttributedString(
      string: text, attributes: [.font: Pen.font(size), .foregroundColor: NSColor(cgColor: color) ?? .systemRed])
    // A light glow keeps red words readable on a dark page; on a light page it can't be seen.
    layer.shadowColor = CGColor(gray: 1, alpha: 1)
    layer.shadowOpacity = 0.85
    layer.shadowRadius = 2.5
    layer.shadowOffset = .zero
    let wipe = CALayer()
    wipe.backgroundColor = CGColor(gray: 0, alpha: 1)
    wipe.anchorPoint = CGPoint(x: 0, y: 0.5)
    wipe.frame = layer.bounds.insetBy(dx: -4, dy: -6)
    layer.mask = wipe
    animate(wipe, keyPath: "bounds.size.width", from: 0, to: wipe.bounds.width, start: start, duration: 0.6)
    return layer
  }

  /// A number in a quick pen circle, for Order: the circle first, then the number written in it.
  func badge(_ number: Int, at center: CGPoint, start: CFTimeInterval, seed: UInt64) -> [CALayer] {
    let box = CGRect(x: center.x - 14, y: center.y - 14, width: 28, height: 28)
    let ring = stroke(Pen.smooth(PenStroke.loop(around: box, squareness: 2, seed: seed)), start: start, width: 3)
    let text = "\(number)"
    let size = Pen.measure(text, size: 20)
    let digit = words(
      text, in: CGRect(x: center.x - size.width / 2, y: center.y - size.height / 2 - 1, width: size.width, height: size.height),
      size: 20, start: start + 0.3)
    return [ring, digit]
  }

  /// The spotlight: a soft dark veil over everything but `hole`.
  func dim(_ all: CGRect, leaving hole: CGRect, start: CFTimeInterval) -> CALayer {
    let veil = CAShapeLayer()
    veil.frame = bounds
    veil.contentsScale = scale
    let path = CGMutablePath()
    path.addRect(all)
    path.addRoundedRect(in: hole, cornerWidth: 14, cornerHeight: 14)
    veil.path = path
    veil.fillRule = .evenOdd
    veil.fillColor = CGColor(gray: 0, alpha: 0.42)
    animate(veil, keyPath: "opacity", from: 0, to: 1, start: start, duration: 0.35)
    return veil
  }

  /// One of the walkthrough's marks: a ring, a circle or an arrow, with its label in a pill.
  func mark(_ mark: ScreenMark, at rect: CGRect, start: CFTimeInterval) -> [CALayer] {
    var out: [CALayer] = []
    let seed = UInt64(abs(Int(rect.minX * 31 + rect.minY * 17 + rect.width * 7 + rect.height)))
    let shape: CGRect
    switch mark.style {
    case .ring, .circle:
      let side: CGFloat = mark.style == .ring ? 24 : 28
      let w = max(rect.width, side)
      let h = max(rect.height, side)
      let box = CGRect(x: rect.midX - w / 2, y: rect.midY - h / 2, width: w, height: h)
      let path = Pen.smooth(PenStroke.loop(around: box, squareness: mark.style == .ring ? 4 : 2, seed: seed))
      out.append(stroke(path, start: start))
      shape = path.boundingBoxOfPath
    case .arrow:
      let target = CGPoint(x: rect.midX, y: rect.midY)
      // From the upper left of the target, or from the other side where the screen edge is too close.
      let begin = CGPoint(x: target.x + (target.x < 96 ? 64 : -64), y: target.y + (target.y < 96 ? 52 : -52))
      let (shaft, head) = PenStroke.arrow(from: begin, to: target, seed: seed)
      let shaftPath = Pen.smooth(shaft)
      let headPath = Pen.lines(head)
      out.append(stroke(shaftPath, start: start))
      out.append(stroke(headPath, start: start, delay: Self.drawDuration * 0.85))
      shape = shaftPath.boundingBoxOfPath.union(headPath.boundingBoxOfPath)
    case .scrollDown, .scrollUp:
      // Straight through the middle of the box, the way to scroll. The canvas counts y downwards.
      let top = CGPoint(x: rect.midX, y: rect.minY)
      let bottom = CGPoint(x: rect.midX, y: rect.maxY)
      let down = mark.style == .scrollDown
      let (shaft, head) = PenStroke.arrow(from: down ? top : bottom, to: down ? bottom : top, seed: seed)
      let shaftPath = Pen.smooth(shaft)
      let headPath = Pen.lines(head)
      out.append(stroke(shaftPath, start: start))
      out.append(stroke(headPath, start: start, delay: Self.drawDuration * 0.85))
      shape = shaftPath.boundingBoxOfPath.union(headPath.boundingBoxOfPath)
    }
    if let label = mark.label?.trimmingCharacters(in: .whitespacesAndNewlines), !label.isEmpty {
      out.append(pill(label, near: shape))
    }
    return out
  }

  private func pill(_ text: String, near shape: CGRect) -> CALayer {
    let font = NSFont.systemFont(ofSize: 13, weight: .semibold)
    let measured = (text as NSString).size(withAttributes: [.font: font])
    let padX: CGFloat = 10
    let padY: CGFloat = 5
    let width = min(ceil(measured.width) + padX * 2, max(bounds.width - 24, 60))
    let height = ceil(measured.height) + padY * 2
    let x = min(max(shape.midX - width / 2, 12), max(12, bounds.width - width - 12))
    let above = shape.minY - height - 8
    let y = above >= 12 ? above : min(shape.maxY + 8, max(12, bounds.height - height - 12))

    let pill = CALayer()
    pill.frame = CGRect(x: x, y: y, width: width, height: height)
    pill.contentsScale = scale
    pill.backgroundColor = CGColor(srgbRed: 0.08, green: 0.10, blue: 0.15, alpha: 0.88)
    pill.cornerRadius = height / 2
    pill.borderWidth = 1
    pill.borderColor = CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.24)
    pill.shadowColor = CGColor(gray: 0, alpha: 1)
    pill.shadowOpacity = 0.45
    pill.shadowRadius = 8
    pill.shadowOffset = CGSize(width: 0, height: 3)

    let words = CATextLayer()
    words.contentsScale = scale
    words.string = text
    words.font = font
    words.fontSize = font.pointSize
    words.foregroundColor = CGColor(gray: 1, alpha: 0.96)
    words.alignmentMode = .center
    words.truncationMode = .end
    words.frame = CGRect(x: padX, y: padY - 1, width: width - padX * 2, height: ceil(measured.height) + 2)
    pill.addSublayer(words)
    return pill
  }

  /// Plays from `start` (CACurrentMediaTime), even if that was a moment ago. Long done: no animation.
  private func animate(
    _ layer: CALayer, keyPath: String, from: CGFloat, to: CGFloat, start: CFTimeInterval, duration: Double
  ) {
    guard !still, CACurrentMediaTime() < start + duration else { return }
    let move = CABasicAnimation(keyPath: keyPath)
    move.fromValue = from
    move.toValue = to
    move.duration = duration
    move.beginTime = start
    move.fillMode = .backwards
    move.timingFunction = CAMediaTimingFunction(controlPoints: 0.4, 0, 0.2, 1)
    layer.add(move, forKey: keyPath)
  }
}

/// Full-display transparent, click-through overlay window with a flipped top-left CALayer canvas.
@MainActor
private final class CanvasWindow: NSPanel {
  let canvas = CALayer()

  init(screen: NSScreen) {
    super.init(
      contentRect: screen.frame,
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 2)
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    isOpaque = false
    backgroundColor = .clear
    hasShadow = false
    hidesOnDeactivate = false
    animationBehavior = .none
    isReleasedWhenClosed = false
    ignoresMouseEvents = true
    title = "Mitra canvas"

    let view = NSView(frame: CGRect(origin: .zero, size: screen.frame.size))
    view.layer = CALayer()
    view.wantsLayer = true
    canvas.isGeometryFlipped = true
    canvas.frame = view.bounds
    canvas.contentsScale = screen.backingScaleFactor
    view.layer?.addSublayer(canvas)
    contentView = view
  }

  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }

  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}
