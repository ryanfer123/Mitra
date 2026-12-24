// Splits multi-widget AI answers into independent corner windows and computes their screen frames.
//
// Where it fits: DrawingPanel feeds every incoming drawing statement through WidgetSplitter.
// When the AI writes `root = Stack([india, world])` where each child is a standalone container
// (Card, Paper, Figure, Weather, Tabs, Day or Map), each child gets its own corner slot with
// `root = Stack([child])` and all non-root statements (threejs-lang drops unreferenced variables).
// Five or more such children are laid out in columns instead, a few to a window (see WidgetSplitter).
// When children are loose atoms (Fact, Metric, Place, News, Text, etc.) or laid out in a row,
// everything stays together in slot 0.

import CoreGraphics
import Foundation

/// The four corners of a display, filled in this order when multiple widgets appear.
public enum WidgetCorner: Int, CaseIterable, Equatable, Sendable {
  case topRight = 0
  case topLeft = 1
  case bottomRight = 2
  case bottomLeft = 3

  /// Whether resizing keeps the top edge pinned (true) or the bottom edge pinned (false).
  public var anchorsTop: Bool {
    self == .topRight || self == .topLeft
  }

  /// Whether this corner sits on the right side of the screen.
  public var anchorsRight: Bool {
    self == .topRight || self == .bottomRight
  }
}

/// A frame for `size` in `corner` inside `visibleFrame` (AppKit coords: origin at bottom-left).
public func widgetFrame(
  corner: WidgetCorner,
  size: CGSize,
  in visibleFrame: CGRect,
  margin: CGFloat = 20
) -> CGRect {
  let room = visibleFrame.insetBy(dx: margin, dy: margin)
  let width = min(max(size.width, 0), max(room.width, 0))
  let height = min(max(size.height, 0), max(room.height, 0))
  let x = corner.anchorsRight ? room.maxX - width : room.minX
  let y = corner.anchorsTop ? room.maxY - height : room.minY
  return CGRect(x: x, y: y, width: width, height: height)
}

/// A frame for a column of parts: column 0 hugs the right edge, each next one stands to its left,
/// all with their tops under the menu bar. A column that would run off the left edge stops there.
public func columnFrame(
  column: Int, size: CGSize, in visibleFrame: CGRect, margin: CGFloat = 20, gap: CGFloat = 16
) -> CGRect {
  let room = visibleFrame.insetBy(dx: margin, dy: margin)
  let width = min(max(size.width, 0), max(room.width, 0))
  let height = min(max(size.height, 0), max(room.height, 0))
  let x = max(room.minX, room.maxX - width - CGFloat(max(column, 0)) * (width + gap))
  return CGRect(x: x, y: room.maxY - height, width: width, height: height)
}

/// Like `columnFrame`, but the columns step round what the AI asked to keep in view: each column
/// takes the next place from the right that covers none of `keep`. Columns are checked at a height
/// of at least `checkHeight`, because a column grows down as its parts arrive. When there is no room
/// left the column goes where it would have gone anyway, covering what it must.
public func keptColumnFrame(
  column: Int, size: CGSize, in visibleFrame: CGRect, avoiding keep: [CGRect], margin: CGFloat = 20,
  gap: CGFloat = 16, checkHeight: CGFloat = 320
) -> CGRect {
  let plain = columnFrame(column: column, size: size, in: visibleFrame, margin: margin, gap: gap)
  let keep = keep.filter { !$0.isNull && !$0.isEmpty }
  guard !keep.isEmpty else { return plain }
  let room = visibleFrame.insetBy(dx: margin, dy: margin)
  let width = plain.width
  let band = min(max(plain.height, checkHeight), room.height)
  var right = room.maxX
  var x = right - width
  for index in 0...max(column, 0) {
    while true {
      x = right - width
      guard x >= room.minX else { return plain }
      let frame = CGRect(x: x, y: room.maxY - band, width: width, height: band)
      // Covers something kept: step to the left of all of it and look again.
      guard let hit = keep.filter({ $0.intersects(frame) }).min(by: { $0.minX < $1.minX }) else { break }
      right = hit.minX - gap
    }
    if index < column { right = x - gap }
  }
  return CGRect(x: x, y: room.maxY - plain.height, width: width, height: plain.height)
}

/// A resized frame anchored to the right edge for its corner (or top edge if the user moved it).
public func resizedWidgetFrame(
  current: CGRect,
  newSize: CGSize,
  corner: WidgetCorner,
  in visibleFrame: CGRect,
  margin: CGFloat = 20,
  movedByUser: Bool
) -> CGRect {
  let room = visibleFrame.insetBy(dx: margin, dy: margin)
  let width = min(max(newSize.width, 0), max(room.width, 0))
  let height = min(max(newSize.height, 0), max(room.height, 0))
  let rawX = corner.anchorsRight && !movedByUser ? current.maxX - width : current.minX
  let rawY = (corner.anchorsTop || movedByUser) ? current.maxY - height : current.minY
  let x = min(max(rawX, room.minX), max(room.minX, room.maxX - width))
  let y = min(max(rawY, room.minY), max(room.minY, room.maxY - height))
  return CGRect(x: x, y: y, width: width, height: height)
}

/// Converts a top-left normalized (0..1000) screen mark into AppKit global screen coordinates
/// (where `displayFrame.minY` is the bottom edge and `displayFrame.maxY` is the top edge).
public func screenRect(for mark: ScreenMark, in displayFrame: CGRect) -> CGRect {
  let nx = min(max(mark.x, 0), 1000)
  let ny = min(max(mark.y, 0), 1000)
  let nw = min(max(mark.width, 0), 1000 - nx)
  let nh = min(max(mark.height, 0), 1000 - ny)

  let x = displayFrame.minX + CGFloat(nx / 1000) * displayFrame.width
  let width = CGFloat(nw / 1000) * displayFrame.width
  let height = CGFloat(nh / 1000) * displayFrame.height
  let topY = displayFrame.maxY - CGFloat(ny / 1000) * displayFrame.height
  let y = topY - height
  return CGRect(x: x, y: y, width: width, height: height)
}

/// Orders all four screen corners from least to most overlap with `avoiding`, preserving natural
/// order `[.topRight, .topLeft, .bottomRight, .bottomLeft]` on ties.
public func orderedCorners(
  avoiding: [CGRect],
  widgetSize: CGSize,
  in visibleFrame: CGRect,
  margin: CGFloat = 20
) -> [WidgetCorner] {
  let scored = WidgetCorner.allCases.map { corner -> (WidgetCorner, CGFloat) in
    let frame = widgetFrame(corner: corner, size: widgetSize, in: visibleFrame, margin: margin)
    var overlap: CGFloat = 0
    for raw in avoiding {
      let rect = (raw.width == 0 || raw.height == 0)
        ? raw.insetBy(dx: raw.width == 0 ? -12 : 0, dy: raw.height == 0 ? -12 : 0)
        : raw
      let hit = frame.intersection(rect)
      if !hit.isNull {
        overlap += hit.width * hit.height
      }
    }
    return (corner, overlap)
  }
  return scored.sorted { lhs, rhs in
    if lhs.1 != rhs.1 { return lhs.1 < rhs.1 }
    return lhs.0.rawValue < rhs.0.rawValue
  }.map(\.0)
}

/// The corners for `count` parts in reading order: the `count` best corners from `ordered` (see
/// `orderedCorners`), then sorted top row first, left before right. Two parts stand left then
/// right; four read map, day 1 on top and day 2, day 3 below.
public func readingCorners(_ ordered: [WidgetCorner], count: Int) -> [WidgetCorner] {
  Array(ordered.prefix(max(count, 1))).sorted {
    ($0.anchorsTop ? 0 : 1, $0.anchorsRight ? 1 : 0) < ($1.anchorsTop ? 0 : 1, $1.anchorsRight ? 1 : 0)
  }
}

/// The column (0 = against the right edge) for slot `slot` of `count`, so the first slot's column
/// stands leftmost and the parts read left to right.
public func readingColumn(slot: Int, of count: Int) -> Int {
  max(count - 1 - slot, 0)
}

/// Instructions for DrawingPanel whenever a drawing line arrives or the answer finishes.
public enum WidgetUpdate: Equatable, Sendable {
  /// Hide extra windows (> 0) from a previous split answer or a fallback to single-window mode.
  case closeExtraSlots
  /// Open slot `slot` with its synthetic `root = Stack([id])` and replay prior non-root lines.
  case openSlot(Int, root: String, replay: [String])
  /// Send one drawing statement to `slot`.
  case draw(slot: Int, code: String)
}

/// Decides whether `root = Stack([...])` splits across windows or stays in slot 0.
///
/// Two to four parts get a corner each. More parts, such as a trip's map, days and weather, are
/// laid out in columns from the right, a few parts to a column, so each column fits the screen's
/// height and nothing has to scroll:
///
///   ┌──────────────── screen ────────────────┐
///   │              ┌ map ────┐ ┌ day 3 ──┐   │
///   │              ├ day 1 ──┤ ├ day 4 ──┤   │
///   │              └ day 2 ──┘ └ weather ┘   │
///   └─────────────────────────────────────────┘
///
/// The columns stand against the right edge but read left to right, and corners read like a page
/// (top left, top right, then the bottom row), so a plan's days come in order.
public struct WidgetSplitter: Sendable {
  public static let maxSlots = WidgetCorner.allCases.count
  /// How many parts one column holds before the next column starts.
  public static let perColumn = 3
  public static let standaloneComponents: Set<String> = ["Card", "Paper", "Figure", "Weather", "Tabs", "Day", "Map"]

  private enum Mode: Equatable, Sendable {
    /// Before any `root = ...` has been seen in this run (e.g. follow-up edits).
    case idle
    /// Single window (slot 0) gets everything.
    case single
    /// Candidate split: waiting to confirm each root child's component type.
    case splitting
  }

  private var mode: Mode = .idle
  private var originalRoot: String?
  private var rootChildren: [String] = []
  private var childSlots: [String: Int] = [:]
  /// Each slot's own `root = Stack([...])`: one part in a corner, or a column of parts.
  private var slotRoots: [Int: String] = [:]
  private var openSlots: Set<Int> = []
  /// True while the parts are laid out in columns rather than corners. Slot 0 is the first column in
  /// reading order: see `readingColumn`.
  public private(set) var usesColumns = false
  /// How many windows the current root splits into (0 when it doesn't split).
  public private(set) var slotCount = 0
  /// All non-root statements seen since the latest `root = ...`, replayed when a new slot opens.
  private var statements: [String] = []

  public init() {}

  /// How many widget slots are currently active (at least 1 once in single mode).
  public var activeSlotCount: Int {
    if mode == .splitting { return max(openSlots.count, 1) }
    return 1
  }

  /// The names of the blocks in this slot's window, in the order the AI wrote them, so it can tell its
  /// own windows apart ("map", "day1"). Empty when the answer didn't split: then one window has it all.
  public func partNames(in slot: Int) -> [String] {
    rootChildren.filter { childSlots[$0] == slot }
  }

  /// Feed one statement and receive the ordered window updates to perform.
  public mutating func ingest(_ code: String) -> [WidgetUpdate] {
    let trimmed = code.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return [] }

    if Self.isRootAssignment(trimmed) {
      return handleRoot(trimmed)
    }

    switch mode {
    case .idle, .single:
      // Follow-up edits before a new `root` go to every open slot, or slot 0 if none are open.
      let targets = openSlots.isEmpty ? [0] : openSlots.sorted()
      return targets.map { .draw(slot: $0, code: trimmed) }

    case .splitting:
      guard let (name, component) = Self.parseAssignment(trimmed) else {
        statements.append(trimmed)
        return openSlots.sorted().map { .draw(slot: $0, code: trimmed) }
      }

      if let slot = childSlots[name] {
        if !Self.standaloneComponents.contains(component) {
          // One top-level child is a loose atom (e.g. Fact, Map, Place, News): keep all in slot 0.
          return collapseToSingle(including: trimmed)
        }
        var updates: [WidgetUpdate] = []
        if !openSlots.contains(slot) {
          openSlots.insert(slot)
          updates.append(.openSlot(slot, root: slotRoots[slot] ?? "root = Stack([\(name)])", replay: statements))
        }
        statements.append(trimmed)
        for target in openSlots.sorted() {
          updates.append(.draw(slot: target, code: trimmed))
        }
        return updates
      }

      statements.append(trimmed)
      return openSlots.sorted().map { .draw(slot: $0, code: trimmed) }
    }
  }

  /// Called at the end of a turn so a split root whose children never arrived still falls back.
  public mutating func finish() -> [WidgetUpdate] {
    guard mode == .splitting, openSlots.isEmpty, originalRoot != nil else { return [] }
    return collapseToSingle(including: nil)
  }

  // MARK: - Private helpers

  private mutating func handleRoot(_ trimmed: String) -> [WidgetUpdate] {
    let hadMultiple = openSlots.count > 1
    statements = []
    childSlots = [:]
    slotRoots = [:]
    openSlots = []
    rootChildren = []
    usesColumns = false
    slotCount = 0
    originalRoot = trimmed

    if let children = Self.parseSplittableRoot(trimmed) {
      mode = .splitting
      rootChildren = children
      usesColumns = children.count > Self.maxSlots
      slotCount = Self.slotGroups(children).count
      for (slot, group) in Self.slotGroups(children).enumerated() {
        for id in group { childSlots[id] = slot }
        slotRoots[slot] = "root = Stack([\(group.joined(separator: ", "))])"
      }
      return hadMultiple ? [.closeExtraSlots] : []
    }

    mode = .single
    openSlots = [0]
    var updates: [WidgetUpdate] = hadMultiple ? [.closeExtraSlots] : []
    updates.append(.draw(slot: 0, code: trimmed))
    return updates
  }

  private mutating func collapseToSingle(including newest: String?) -> [WidgetUpdate] {
    let hadMultiple = openSlots.count > 1
    let root = originalRoot
    let prior = statements
    mode = .single
    openSlots = [0]
    childSlots = [:]
    slotRoots = [:]
    rootChildren = []
    usesColumns = false
    slotCount = 0

    var updates: [WidgetUpdate] = []
    if hadMultiple { updates.append(.closeExtraSlots) }
    if let root {
      updates.append(.openSlot(0, root: root, replay: prior))
    }
    if let newest {
      statements.append(newest)
      updates.append(.draw(slot: 0, code: newest))
    }
    return updates
  }

  private static func isRootAssignment(_ line: String) -> Bool {
    guard let range = line.range(of: #"^\s*root\s*="#, options: .regularExpression) else { return false }
    return range.lowerBound == line.startIndex
  }

  /// Parses `root = Stack([id1, id2, ...])` when it has 2 to 12 plain identifiers and no direction arg.
  private static func parseSplittableRoot(_ line: String) -> [String]? {
    let pattern = #"^\s*root\s*=\s*Stack\(\s*\[([^\]]+)\]\s*\)\s*$"#
    guard let regex = try? NSRegularExpression(pattern: pattern),
      let match = regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
      let listRange = Range(match.range(at: 1), in: line)
    else { return nil }

    let ids = line[listRange]
      .split(separator: ",")
      .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
    guard ids.count >= 2, ids.count <= maxSlots * perColumn else { return nil }

    let ident = #"^\$?[A-Za-z_][A-Za-z0-9_]*$"#
    guard ids.allSatisfy({ $0.range(of: ident, options: .regularExpression) != nil }) else { return nil }
    // Ensure distinct identifiers so one child doesn't map to two slots.
    guard Set(ids).count == ids.count else { return nil }
    return ids
  }

  /// Up to four parts: one per slot. More: in order, as few columns as hold `perColumn` each, and
  /// never more columns than there are windows. Earlier columns get the extra part.
  public static func slotGroups(_ ids: [String]) -> [[String]] {
    guard ids.count > maxSlots else { return ids.map { [$0] } }
    let columns = min(maxSlots, (ids.count + perColumn - 1) / perColumn)
    var groups: [[String]] = []
    var start = 0
    for column in 0..<columns {
      let size = (ids.count - start + (columns - column) - 1) / (columns - column)
      groups.append(Array(ids[start..<(start + size)]))
      start += size
    }
    return groups
  }

  /// Extracts `(name, ComponentType)` from `name = ComponentType(...)`.
  private static func parseAssignment(_ line: String) -> (String, String)? {
    let pattern = #"^\s*(\$?[A-Za-z_][A-Za-z0-9_]*)\s*=\s*([A-Z][A-Za-z0-9_]*)\("#
    guard let regex = try? NSRegularExpression(pattern: pattern),
      let match = regex.firstMatch(in: line, range: NSRange(line.startIndex..., in: line)),
      let nameRange = Range(match.range(at: 1), in: line),
      let compRange = Range(match.range(at: 2), in: line)
    else { return nil }
    return (String(line[nameRange]), String(line[compRange]))
  }
}

// MARK: - Sizes that follow the screen, and widgets placed next to what the user asks about

private func clamped(_ value: CGFloat, _ low: CGFloat, _ high: CGFloat) -> CGFloat {
  min(max(value, low), high)
}

/// How wide a card widget is, in points. Big displays get bigger widgets, so a 27-inch screen
/// isn't left with a postcard in its corner. Several widgets at once are a little narrower.
public func widgetWidth(_ size: WidgetSize, compact: Bool, in visibleFrame: CGRect, margin: CGFloat = 20) -> CGFloat {
  let screen = visibleFrame.width
  let base: CGFloat
  switch size {
  case .small: base = clamped(screen * 0.24, 360, 460)
  case .medium: base = clamped(screen * 0.32, 540, 720)
  case .large: base = clamped(screen * 0.44, 680, 1000)
  }
  let width = compact ? base * 0.82 : base
  return max(0, min(width, visibleFrame.width - margin * 2))
}

/// The size of a 3D figure shown on its own.
public func figureSize(_ size: WidgetSize, in visibleFrame: CGRect, margin: CGFloat = 20) -> CGSize {
  let w = visibleFrame.width
  let h = visibleFrame.height
  let raw: CGSize
  switch size {
  case .small: raw = CGSize(width: 520, height: 420)
  case .medium: raw = CGSize(width: clamped(w * 0.38, 660, 900), height: clamped(h * 0.56, 520, 760))
  case .large: raw = CGSize(width: clamped(w * 0.52, 820, 1200), height: clamped(h * 0.74, 620, 1000))
  }
  return CGSize(
    width: max(0, min(raw.width, w - margin * 2)), height: max(0, min(raw.height, h - margin * 2)))
}

/// The video window: 16:9 plus its title bar, about a third of the screen's width, so on a big
/// display it sits in proportion beside the widgets instead of looking like a postcard.
/// "Bigger" and "smaller" by voice give the other two sizes.
public func videoSize(
  _ size: WidgetSize = .medium, in visibleFrame: CGRect, bar: CGFloat, margin: CGFloat = 24
) -> CGSize {
  let wanted: CGFloat
  switch size {
  case .small: wanted = clamped(visibleFrame.width * 0.24, 420, 620)
  case .medium: wanted = clamped(visibleFrame.width * 0.32, 560, 880)
  case .large: wanted = clamped(visibleFrame.width * 0.48, 760, 1280)
  }
  let width = min(wanted, visibleFrame.width - margin * 2)
  let height = min(width * 9 / 16 + bar, visibleFrame.height - margin * 2)
  return CGSize(width: max(0, width), height: max(0, height))
}

/// Which of the three sizes a video window is closest to. The user can also drag its edge to any size,
/// so the window's real width decides, not what was last asked for.
public func videoSizeName(width: CGFloat, in visibleFrame: CGRect, bar: CGFloat) -> WidgetSize {
  let off = { (size: WidgetSize) in abs(videoSize(size, in: visibleFrame, bar: bar).width - width) }
  return [WidgetSize.medium, .small, .large].min { off($0) < off($1) } ?? .medium
}

/// How wide the live build cards are.
public func liveCardWidth(_ size: WidgetSize) -> CGFloat {
  switch size {
  case .small: 290
  case .medium: 340
  case .large: 420
  }
}

/// A frame for a widget of `size` beside `anchor` (AppKit coordinates), on the side with the most
/// room, without covering the anchor or any frame in `taken`. Widgets of one answer stack down
/// that side, top edges lined up with the anchor's. Nil when nothing fits: then use a corner.
///
///   ┌─────────── screen ───────────┐
///   │        ┌────────┐ ┌────────┐ │
///   │        │ anchor │ │ widget │ │   the right side has the most room
///   │        └────────┘ └────────┘ │
///   │                   ┌────────┐ │
///   │                   │ next   │ │   the next one goes under it
///   └──────────────────────────────┘
public func anchoredWidgetFrame(
  anchor: CGRect,
  size: CGSize,
  taken: [CGRect],
  in visibleFrame: CGRect,
  margin: CGFloat = 20,
  gap: CGFloat = 16
) -> CGRect? {
  let room = visibleFrame.insetBy(dx: margin, dy: margin)
  guard size.width > 0, size.height > 0, size.width <= room.width, size.height <= room.height else { return nil }

  enum Side { case right, left, below, above }
  let space: [(Side, CGFloat, Bool)] = [
    (.right, room.maxX - (anchor.maxX + gap), true),
    (.left, (anchor.minX - gap) - room.minX, true),
    (.below, (anchor.minY - gap) - room.minY, false),
    (.above, room.maxY - (anchor.maxY + gap), false),
  ]
  // Beside it first, because people read from left to right and the thing stays in view. Then the
  // side with the most room left over.
  let order = space.sorted { lhs, rhs in
    let lhsFits = lhs.1 >= (lhs.2 ? size.width : size.height)
    let rhsFits = rhs.1 >= (rhs.2 ? size.width : size.height)
    if lhsFits != rhsFits { return lhsFits }
    if lhs.2 != rhs.2 { return lhs.2 }
    return lhs.1 > rhs.1
  }

  let blocked = [anchor.insetBy(dx: -gap / 2, dy: -gap / 2)] + taken
  for (side, _, _) in order {
    var frame: CGRect
    switch side {
    case .right: frame = CGRect(x: anchor.maxX + gap, y: anchor.maxY - size.height, width: size.width, height: size.height)
    case .left: frame = CGRect(x: anchor.minX - gap - size.width, y: anchor.maxY - size.height, width: size.width, height: size.height)
    case .below: frame = CGRect(x: anchor.midX - size.width / 2, y: anchor.minY - gap - size.height, width: size.width, height: size.height)
    case .above: frame = CGRect(x: anchor.midX - size.width / 2, y: anchor.maxY + gap, width: size.width, height: size.height)
    }
    // Keep it on the screen.
    frame.origin.x = clamped(frame.minX, room.minX, room.maxX - size.width)
    frame.origin.y = clamped(frame.minY, room.minY, room.maxY - size.height)
    // Step past earlier widgets of this answer: down for the sides and below, up for above.
    for _ in 0..<8 {
      guard let hit = taken.first(where: { $0.intersects(frame) }) else { break }
      switch side {
      case .right, .left, .below: frame.origin.y = hit.minY - gap - size.height
      case .above: frame.origin.y = hit.maxY + gap
      }
    }
    let inside = room.contains(frame.insetBy(dx: 0.5, dy: 0.5))
    if inside, !blocked.contains(where: { $0.intersects(frame) }) { return frame }
  }
  return nil
}
