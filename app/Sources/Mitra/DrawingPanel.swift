// Coordinates up to four transparent, auto-sized floating widget windows placed in screen corners.
//
// Each WidgetWindow hosts our offline panel/index.html with NO grey NSGlassEffectView backdrop:
// individual cards, Paper sketches and 3D Figures supply their own crisp surface and shadow, so
// they float directly over the desktop. WidgetSplitter decides whether an answer stays in one
// window (top-right) or splits standalone top-level containers across separate screen corners.

import AppKit
import MitraCore
import WebKit

@MainActor
final class DrawingPanel {
  /// Called when every visible widget window has been closed by the user.
  var onClosed: () -> Void = {}
  /// Called when the user clicks a card. Only its number comes from the page.
  var onLessonAction: (String) -> Void = { _ in }
  var onOpen: (Int) -> Void = { _ in }
  /// A named part of a widget moved, appeared or went (the page said so, or a window moved).
  var onAnchorsChanged: () -> Void = {}

  var frameID = 0
  var onFrame: (Int) -> Void = { _ in }
  var markedPart: String? {
    windows.first { $0.isVisible && $0.markedPart != nil }?.markedPart
  }
  private var splitter = WidgetSplitter()
  private var windows: [WidgetWindow] = []
  private var activeSlots: Set<Int> = []
  private var turnStarted = false
  private var lastLine = 0
  private var revealedLines: [(line: Int, seconds: Double)] = []
  private var turnPhotos: [(number: Int, mime: String, data: Data)] = []
  private var avoidanceRects: [CGRect] = []
  /// What the AI asked to keep in view (Keep) and what its pen marks on the screen. Widgets that
  /// can still move step round these.
  private var keepRects: [CGRect] = []
  /// Where the AI wants this answer's widgets: beside this spot (screen coordinates), at this size.
  private var anchor: CGRect?
  private var size: WidgetSize = .medium
  private var magnifyMonitor: Any?

  init() {
    windows = WidgetCorner.allCases.map { corner in
      let window = WidgetWindow(corner: corner)
      window.onClosed = { [weak self] in self?.slotClosed(corner.rawValue) }
      window.onLessonAction = { [weak self] in self?.onLessonAction($0) }
      window.onOpen = { [weak self] in self?.onOpen($0) }
      window.onAnchorsChanged = { [weak self] in self?.onAnchorsChanged() }
      return window
    }
    for (slot, window) in windows.enumerated() {
      window.onMarked = { [weak self, weak window] in
        guard let self else { return }
        for other in self.windows where other !== window { other.clearMark() }
      }
      window.onTile = { [weak self, weak window] in
        guard let self, let screen = window?.screen else { return }
        self.arrange(on: screen, explicit: true)
      }
      window.autoLayout = { [weak self, weak window] in
        guard let self, let screen = window?.display else { return false }
        return self.arrange(on: screen)
      }
      window.allowsPreview = slot == 0
      window.onFrame = { [weak self] id in self?.onFrame(id) }
      // Earlier slots of the same answer, the user's marks and highlights: never cover them.
      window.taken = { [weak self] in
        guard let self else { return [] }
        let earlier = self.activeSlots.filter { $0 < slot }.sorted().map { self.windows[$0].frame }
        return earlier + self.avoidanceRects + self.keepRects
      }
      window.kept = { [weak self] in self?.keepRects ?? [] }
      // A widget beside the anchor that grows can push the ones stacked under it further down.
      window.onResized = { [weak self] in
        guard let self else { return }
        for later in self.activeSlots.sorted() where later > slot { self.windows[later].restack() }
      }
    }
    // Mitra is a non-activating panel, so macOS routes trackpad pinch gestures to the active app
    // instead of the floating 3D window. Watch magnify events globally and forward them when the
    // pointer is over a visible widget window.
    magnifyMonitor = NSEvent.addGlobalMonitorForEvents(matching: .magnify) { [weak self] event in
      MainActor.assumeIsolated {
        self?.handleGlobalMagnify(event)
      }
    }
  }

  // Keep related answers together. User placement and explicit anchors take
  // precedence over auto-layout. Never pull a window from another display.
  @discardableResult
  private func arrange(on screen: NSScreen, explicit: Bool = false) -> Bool {
    let group = activeSlots.sorted().map { windows[$0] }.filter { $0.display == screen }
    guard !group.isEmpty else { return false }
    if !explicit {
      guard group.count > 1, anchor == nil, group.allSatisfy({ !$0.customPlacement }) else { return false }
    }
    let sizes = group.map { $0.idealSize(on: screen) }
    let targets = WidgetTiles.frames(sizes, in: screen.visibleFrame)
    if !explicit && targets.contains(where: { rect in
      (keepRects + avoidanceRects).contains { $0.intersects(rect) }
    }) { return false }
    for (window, target) in zip(group, targets) {
      window.applyTile(target, on: screen, manual: explicit)
    }
    return true
  }

  private func handleGlobalMagnify(_ event: NSEvent) {
    guard isVisible else { return }
    let mouse = NSEvent.mouseLocation
    guard let window = windows.first(where: { $0.isVisible && $0.frame.contains(mouse) }) else { return }
    window.handlePinchZoom(magnification: Double(event.magnification), atScreenPoint: mouse)
  }

  var isVisible: Bool {
    windows.contains(where: \.isVisible)
  }

  /// Every widget window on screen, so all of them can stay in the user's snapshots.
  var visibleWindowNumbers: [Int] {
    windows.filter(\.isVisible).map(\.windowNumber)
  }

  /// Where each named part of the widgets is now, in global AppKit coordinates. When two windows
  /// have a part of the same name, the later one counts.
  var anchors: [String: CGRect] {
    var all: [String: CGRect] = [:]
    for slot in activeSlots.sorted() where windows[slot].isVisible {
      all.merge(windows[slot].screenAnchors) { _, later in later }
    }
    return all
  }

  /// The widget windows on screen, in global AppKit coordinates.
  var visibleFrames: [CGRect] {
    windows.filter(\.isVisible).map(\.frame)
  }

  /// One open window of the drawing: what the AI is told about it, and where it is.
  struct OpenPart {
    let slot: Int
    let widget: OpenWidget
    let frame: CGRect
  }

  /// The drawing's windows on screen, for the list the AI gets (WidgetDesk). They count from 1.
  var openParts: [OpenPart] {
    windows.indices.filter { windows[$0].isVisible }.map { slot in
      let names = splitter.partNames(in: slot).joined(separator: ", ")
      return OpenPart(
        slot: slot, widget: OpenWidget(id: "drawing:\(slot + 1)", title: names, size: windows[slot].widgetSize),
        frame: windows[slot].frame)
    }
  }

  var effectiveAppearance: NSAppearance {
    windows.first(where: \.isVisible)?.effectiveAppearance ?? windows[0].effectiveAppearance
  }

  func orderOut(_ sender: Any?) {
    for window in windows { window.orderOut(sender) }
    activeSlots = []
  }

  // ---- what the app can ask for ----

  func setAvoidanceRects(_ rects: [CGRect]) {
    avoidanceRects = rects
  }

  func addAvoidanceRects(_ rects: [CGRect]) {
    avoidanceRects.append(contentsOf: rects)
  }

  /// The AI asked to keep these in view, or its pen marked them. Widgets the user hasn't moved step
  /// out of their way, if there is room.
  func keepClear(_ rects: [CGRect]) {
    guard rects != keepRects else { return }
    keepRects = rects
    guard isVisible else { return }
    let targetScreen = currentScreen()
    let corners = targetScreen.map {
      orderedCorners(
        avoiding: avoidanceRects + keepRects + (anchor.map { [$0] } ?? []),
        widgetSize: CGSize(width: widgetWidth(size, compact: activeSlots.count > 1, in: $0.visibleFrame), height: 320),
        in: $0.visibleFrame)
    } ?? WidgetCorner.allCases
    for slot in activeSlots.sorted() where windows[slot].isVisible {
      placeSlot(windows[slot], slot: slot, corners: corners)
      windows[slot].reposition()
    }
  }

  /// The AI said where this answer's widgets belong. Windows already waiting to open move there too.
  func place(anchor: CGRect?, size: WidgetSize) {
    self.anchor = anchor
    self.size = size
    for slot in activeSlots.sorted() {
      windows[slot].setPlacement(anchor: anchor, size: size)
    }
  }

  /// A new question: back to the usual corners and size until the AI says otherwise.
  func resetPlacement() {
    anchor = nil
    size = .medium
  }

  func startDrawing() {
    for window in windows { window.frameID = frameID }
    turnStarted = true
    lastLine = 0
    revealedLines = []
    turnPhotos = []
    for slot in activeSlots {
      windows[slot].startDrawing()
    }
  }

  func draw(line: Int, code: String) {
    lastLine = line
    let updates = splitter.ingest(code)
    apply(updates, line: line)
    updateWidths()
  }

  func revealLine(_ line: Int, seconds: Double) {
    revealedLines.append((line: line, seconds: seconds))
    for slot in activeSlots {
      windows[slot].revealLine(line, seconds: seconds)
    }
  }

  func lessonCaption(_ text: String, hindi: Bool) {
    for slot in activeSlots { windows[slot].lessonCaption(text, hindi: hindi) }
  }

  func finishDrawing() {
    let updates = splitter.finish()
    apply(updates, line: lastLine)
    updateWidths()
    for slot in activeSlots {
      windows[slot].finishDrawing()
    }
    turnStarted = false
  }

  func showPhoto(number: Int, mime: String, data: Data) {
    turnPhotos.append((number: number, mime: mime, data: data))
    for slot in activeSlots {
      windows[slot].showPhoto(number: number, mime: mime, data: data)
    }
  }

  // ---- internal routing ----

  private func apply(_ updates: [WidgetUpdate], line: Int) {
    let targetScreen = currentScreen()
    let corners = targetScreen.map {
      orderedCorners(
        avoiding: avoidanceRects + keepRects + (anchor.map { [$0] } ?? []),
        widgetSize: CGSize(width: widgetWidth(size, compact: false, in: $0.visibleFrame), height: 320),
        in: $0.visibleFrame)
    } ?? WidgetCorner.allCases
    for update in updates {
      switch update {
      case .closeExtraSlots:
        for slot in activeSlots where slot != 0 {
          windows[slot].orderOut(nil)
          activeSlots.remove(slot)
        }

      case .openSlot(let slot, let root, let replay):
        guard slot >= 0, slot < windows.count else { continue }
        let window = windows[slot]
        activeSlots.insert(slot)
        placeSlot(window, slot: slot, corners: corners)
        window.setPlacement(anchor: anchor, size: size, replace: false)
        window.prepareForNewRoot(on: targetScreen, compact: splitter.usesColumns || activeSlots.count > 1)
        window.startDrawing()
        window.draw(line: 0, code: root)
        for statement in replay {
          window.draw(line: 0, code: statement)
        }
        for photo in turnPhotos {
          window.showPhoto(number: photo.number, mime: photo.mime, data: photo.data)
        }
        for revealed in revealedLines {
          window.revealLine(revealed.line, seconds: revealed.seconds)
        }

      case .draw(let slot, let code):
        guard slot >= 0, slot < windows.count else { continue }
        let window = windows[slot]
        if !activeSlots.contains(slot) {
          activeSlots.insert(slot)
          placeSlot(window, slot: slot, corners: corners)
          window.setPlacement(anchor: anchor, size: size, replace: false)
          window.prepareForNewRoot(on: targetScreen, compact: splitter.usesColumns || activeSlots.count > 1)
          if turnStarted { window.startDrawing() }
        }
        window.draw(line: line, code: code)
        for revealed in revealedLines where !window.hasRevealed(line: revealed.line) {
          window.revealLine(revealed.line, seconds: revealed.seconds)
        }
      }
    }
  }

  /// A corner for up to four parts, or a column from the right for more (WidgetSplitter.usesColumns).
  private func placeSlot(_ window: WidgetWindow, slot: Int, corners: [WidgetCorner]) {
    if splitter.usesColumns {
      window.setColumn(readingColumn(slot: slot, of: splitter.slotCount))
    } else {
      window.setColumn(nil)
      let reading = readingCorners(corners, count: splitter.slotCount)
      if slot < reading.count { window.setCorner(reading[slot]) }
    }
  }

  private func updateWidths() {
    let compact = activeSlots.count > 1
    for slot in activeSlots {
      windows[slot].setCompact(compact)
    }
  }

  /// Close every widget at once, for the Clear pill.
  func closeAll() {
    guard isVisible else { return }
    for window in windows where window.isVisible { window.orderOut(nil) }
    activeSlots.removeAll()
    onClosed()
  }

  // ---- changes by voice, asked for by WidgetDesk ----

  func close(slot: Int) {
    windows[slot].orderOut(nil)
    slotClosed(slot)
  }

  func resize(slot: Int, to size: WidgetSize) { windows[slot].resize(to: size) }

  func window(slot: Int) -> any VoiceMovable { windows[slot] }

  private func slotClosed(_ slot: Int) {
    activeSlots.remove(slot)
    if let first = activeSlots.min(), let screen = windows[first].display {
      updateWidths()
      arrange(on: screen)
    }
    if !windows.contains(where: \.isVisible) {
      onClosed()
    }
  }

  private func currentScreen() -> NSScreen? {
    let mouse = NSEvent.mouseLocation
    return NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main
  }
}

/// One transparent, auto-sized floating widget window pinned to a screen corner.
@MainActor
private final class WidgetWindow: NSPanel {
  var onClosed: () -> Void = {}
  var onLessonAction: (String) -> Void = { _ in }
  var onOpen: (Int) -> Void = { _ in }

  /// Frames this window must not cover, given by DrawingPanel.
  var taken: () -> [CGRect] = { [] }
  /// Called after this window changed its size.
  var onResized: () -> Void = {}
  /// What the AI wants kept in view. A column steps round it.
  var kept: () -> [CGRect] = { [] }
  /// A named part moved on the page, or this window moved on the screen.
  var onAnchorsChanged: () -> Void = {}

  private static let barHeight: CGFloat = 30
  private var userSized = false
  var onTile: () -> Void = {}
  var autoLayout: () -> Bool = { false }
  var display: NSScreen? { activeScreen() }
  var customPlacement: Bool { movedByUser || userSized }

  func idealSize(on screen: NSScreen) -> CGSize {
    if lastLoneFigure { return figureSize(widgetSize, in: screen.visibleFrame) }
    return CGSize(width: cardWidth(on: screen), height: max(Self.minCardHeight, ceil(lastMeasuredHeight)))
  }

  func applyTile(_ target: CGRect, on screen: NSScreen, manual: Bool) {
    if manual {
      movedByUser = true
      movedByVoice = true // A deliberate snap lasts until this window closes.
      userSized = true
      preferredScreen = screen
    }
    if frame != target { setFrame(target, display: true) }
  }

  @objc private func layoutMenu(_ button: NSButton) {
    let menu = NSMenu()
    func item(_ label: String, _ icon: String, _ action: Selector) -> NSMenuItem {
      let entry = menu.addItem(withTitle: label, action: action, keyEquivalent: "")
      entry.target = self
      entry.image = NSImage(systemSymbolName: icon, accessibilityDescription: nil)
      return entry
    }
    _ = item("Arrange visuals", "rectangle.grid.2x2", #selector(tileGroup))
    menu.addItem(.separator())
    for (position, label, icon) in [
      (WidgetTiles.Position.left, "Left half", "rectangle.lefthalf.filled"),
      (.right, "Right half", "rectangle.righthalf.filled"),
      (.center, "Center", "rectangle.center.inset.filled"),
      (.fill, "Fill workspace", "rectangle.inset.filled")
    ] {
      item(label, icon, #selector(snap(_:))).tag = position.rawValue
    }
    menu.popUp(positioning: nil, at: NSPoint(x: 0, y: -4), in: button)
  }

  @objc private func tileGroup() { onTile() }

  @objc private func snap(_ sender: NSMenuItem) {
    guard let position = WidgetTiles.Position(rawValue: sender.tag), let screen = display else { return }
    let target = WidgetTiles.snap(position, size: idealSize(on: screen), in: screen.visibleFrame)
    applyTile(target, on: screen, manual: true)
  }
  private var markButton: FirstClickButton?
  private var marking = false
  private(set) var markedPart: String?
  var onMarked: () -> Void = {}

  func clearMark() {
    guard marking || markedPart != nil else { return }
    markedPart = nil
    marking = false
    markButton?.contentTintColor = .white
    markButton?.toolTip = "Mark a part to ask about it"
    call("window.mitra.mark('reset')")
  }

  @objc private func toggleMark() {
    if marking { clearMark(); return }
    onMarked()
    marking = true
    markButton?.contentTintColor = .systemOrange
    markButton?.toolTip = "Clear mark"
    call("window.mitra.mark('begin')")
  }

  @objc private func fitWidget() {
    userSized = false
    resizeTo(height: lastMeasuredHeight, loneFigure: lastLoneFigure)
  }
  private static let margin: CGFloat = 20
  private static let initialCardHeight: CGFloat = 220
  private static let minCardHeight: CGFloat = 110

  private var corner: WidgetCorner
  /// Set while this window is one column of an answer with many parts. Columns win over an anchor,
  /// because stacking many parts beside one spot is what made them scroll.
  private var column: Int?
  // Secondary windows cost no web processes until the first split answer.
  private lazy var web: PanelWebView = {
    let settings = WKWebViewConfiguration()
    settings.websiteDataStore = .nonPersistent()
    settings.preferences.javaScriptCanOpenWindowsAutomatically = false
    let view = PanelWebView(frame: .zero, configuration: settings)
    view.forwardPinchZoom = true
    settings.userContentController.add(self, name: "mitra")
    view.navigationDelegate = self
    return view
  }()
  private let page = Bundle.main.resourceURL?.appending(path: "panel/index.html")
  private var calls: [Call] = []
  private var pageIsReady = false
  var frameID = 0
  var onFrame: (Int) -> Void = { _ in }
  var allowsPreview = false
  private var previewID = 0
  private var firstLine: Int?
  private var spokenLine = -1
  private var opened = false
  private var crashed = false
  private var movedByUser = false
  /// It was put there by voice, so only until it closes. See VoiceMovable (WidgetDesk.swift).
  private var movedByVoice = false
  private var compact = false
  private var lastLoneFigure = false
  private var lastMeasuredHeight: CGFloat = initialCardHeight
  private var preferredScreen: NSScreen?
  private var anchor: CGRect?
  private(set) var widgetSize: WidgetSize = .medium
  /// Where the page says its named parts are, in its own points from its top left.
  private var pageAnchors: [String: CGRect] = [:]
  private var moveWatch: [NSObjectProtocol] = []

  private struct Call {
    let script: String
    let values: [String: Any]
  }

  init(corner: WidgetCorner) {
    self.corner = corner
    super.init(
      contentRect: CGRect(x: 0, y: 0, width: 540, height: Self.initialCardHeight),
      styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    level = .floating
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    isOpaque = false
    backgroundColor = .clear
    hasShadow = false
    hidesOnDeactivate = false
    isReleasedWhenClosed = false
    animationBehavior = .utilityWindow
    title = "Mitra widget"

    // Let the launcher and hold shortcut register before WebKit starts.
    if corner == .topRight {
      Task { @MainActor [weak self] in
        guard let self, !self.pageRequested else { return }
        self.loadPage()
      }
    }
    // The pen follows a widget the user drags or that grows.
    for name in [NSWindow.didMoveNotification, NSWindow.didResizeNotification] {
      moveWatch.append(
        NotificationCenter.default.addObserver(forName: name, object: self, queue: .main) { [weak self] _ in
          MainActor.assumeIsolated { if self?.pageAnchors.isEmpty == false { self?.onAnchorsChanged() } }
        })
    }
  }

  /// The page's named parts on the screen, in global AppKit coordinates.
  var screenAnchors: [String: CGRect] {
    guard !pageAnchors.isEmpty else { return [:] }
    let page = web.frame
    return pageAnchors.mapValues { part in
      CGRect(
        x: frame.minX + page.minX + part.minX, y: frame.minY + page.maxY - part.maxY,
        width: part.width, height: part.height)
    }
  }

  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }

  func hasRevealed(line: Int) -> Bool {
    line <= spokenLine
  }

  func handlePinchZoom(magnification: Double, atScreenPoint screenPoint: CGPoint) {
    let inWindow = convertPoint(fromScreen: screenPoint)
    let inWeb = web.convert(inWindow, from: nil)
    web.handlePinchZoom(magnification: magnification, at: inWeb)
  }

  func setCorner(_ corner: WidgetCorner) {
    guard !movedByUser else { return }
    self.corner = corner
  }

  /// Stand in this column from the right, for an answer of many parts. Nil goes back to the corner.
  func setColumn(_ column: Int?) {
    guard !movedByUser else { return }
    self.column = column
  }

  /// Where to stand and how big to be. With `replace`, a window that is already placed moves now.
  func setPlacement(anchor: CGRect?, size: WidgetSize, replace: Bool = true) {
    let changed = anchor != self.anchor || size != widgetSize
    self.anchor = anchor
    widgetSize = size
    guard replace, changed, !movedByUser else { return }
    if lastLoneFigure { resizeTo(height: lastMeasuredHeight, loneFigure: true) } else { placeInitial() }
  }

  /// A new size, asked for by voice. Cards get a new width, and the page then says how tall that makes
  /// them. A lone 3D figure has no height of its own, so it gets both here.
  func resize(to size: WidgetSize) {
    userSized = false
    widgetSize = size
    resizeTo(height: lastMeasuredHeight, loneFigure: lastLoneFigure)
  }

  /// Find its place beside the anchor again, keeping its size, because a widget above it grew.
  func restack() {
    guard anchor != nil, !movedByUser, let screen = activeScreen(), let beside = besideAnchor(frame.size, on: screen)
    else { return }
    if beside != frame { setFrame(beside, display: true) }
  }

  private func cardWidth(on screen: NSScreen) -> CGFloat {
    widgetWidth(widgetSize, compact: compact, in: screen.visibleFrame, margin: Self.margin)
  }

  /// Beside the anchor if there is one and it fits, else the corner.
  private func besideAnchor(_ newSize: CGSize, on screen: NSScreen) -> CGRect? {
    guard let anchor, column == nil else { return nil }
    return anchoredWidgetFrame(anchor: anchor, size: newSize, taken: taken(), in: screen.visibleFrame, margin: Self.margin)
  }

  func prepareForNewRoot(on screen: NSScreen?, compact: Bool) {
    clearMark()
    userSized = false
    self.preferredScreen = screen
    self.compact = compact
    self.crashed = false
    self.lastLoneFigure = false
    self.lastMeasuredHeight = Self.initialCardHeight
    if !movedByUser && !autoLayout() { placeInitial() }
  }

  func setCompact(_ compact: Bool) {
    guard self.compact != compact else { return }
    self.compact = compact
    guard opened, !lastLoneFigure else { return }
    resizeTo(height: lastMeasuredHeight, loneFigure: false)
  }

  func startDrawing() {
    if !pageAnchors.isEmpty {
      pageAnchors = [:]
      onAnchorsChanged()
    }
    previewID += 1
    firstLine = nil
    spokenLine = -1
    opened = false
    call("window.mitra.start(frameID)", ["frameID": frameID])
  }

  func draw(line: Int, code: String) {
    if code.hasPrefix("root") { crashed = false }
    firstLine = min(firstLine ?? line, line)
    openIfNeeded()
    if !opened && spokenLine < 0 && line <= 1 && allowsPreview {
      call("""
        if (window.mitra.draw(line, code, true)) {
          window.webkit.messageHandlers.mitra.postMessage({preview: token})
        }
        """, ["line": line, "code": code, "token": previewID])
    } else {
      call("window.mitra.draw(line, code)", ["line": line, "code": code])
    }
  }

  func revealLine(_ line: Int, seconds: Double) {
    spokenLine = max(spokenLine, line)
    openIfNeeded()
    call("window.mitra.lineStarted(line, seconds)", ["line": line, "seconds": seconds])
  }

  func lessonCaption(_ text: String, hindi: Bool) {
    call("window.mitra.lesson(caption, hindi)", ["caption": text, "hindi": hindi])
  }

  func finishDrawing() {
    previewID += 1
    call("window.mitra.finish()")
  }

  func showPhoto(number: Int, mime: String, data: Data) {
    guard Self.photoTypes.contains(mime) else { return }
    let address = "data:\(mime);base64,\(data.base64EncodedString())"
    call("if (window.mitra.photo) window.mitra.photo(number, address)", ["number": number, "address": address])
  }

  private static let photoTypes: Set<String> = ["image/jpeg", "image/png", "image/webp", "image/gif"]

  private func openIfNeeded(preview: Bool = false) {
    guard !opened, !crashed, let firstLine, preview || firstLine <= spokenLine else { return }
    opened = true
    if !autoLayout() && !isVisible { placeInitial() }
    orderFrontRegardless()
  }

  private func call(_ script: String, _ values: [String: Any] = [:]) {
    guard !crashed else { return }
    let call = Call(script: script, values: values)
    if pageIsReady { run(call) } else {
      calls.append(call)
      if !pageRequested { loadPage() }
    }
  }

  private func run(_ call: Call) {
    web.callAsyncJavaScript(call.script, arguments: call.values, in: nil, in: .page)
  }

  private var pageRequested = false
  private func loadPage() {
    if !pageRequested { buildContent() }
    pageRequested = true
    pageIsReady = false
    guard let page else { return }
    web.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
  }

  private func buildContent() {
    let content = NSView(frame: CGRect(origin: .zero, size: frame.size))
    content.wantsLayer = true
    content.layer?.backgroundColor = NSColor.clear.cgColor

    web.frame = content.bounds
    web.autoresizingMask = [.width, .height]
    web.underPageBackgroundColor = .clear
    web.setValue(false, forKey: "drawsBackground")

    let bar = DragBar(
      frame: CGRect(x: 0, y: content.bounds.maxY - Self.barHeight, width: content.bounds.width, height: Self.barHeight))
    bar.autoresizingMask = [.width, .minYMargin]
    bar.onMoved = { [weak self] in
      self?.movedByUser = true
      self?.movedByVoice = false
    }
    bar.onDoubleClick = { [weak self] in self?.onTile() }
    bar.toolTip = "Drag to move. Double-click to arrange visuals."
    let handle = NSView(frame: CGRect(x: bar.bounds.midX-25, y: 17, width: 50, height: 5))
    handle.wantsLayer = true
    handle.layer?.cornerRadius = 2.5
    handle.layer?.backgroundColor = NSColor(white: 0.52, alpha: 0.85).cgColor
    handle.autoresizingMask = [.minXMargin,.maxXMargin]
    bar.addSubview(handle)
    bar.addSubview(FirstClickButton.close("Close widget", target: self, action: #selector(closePressed)))
    func control(_ symbol: String, _ label: String, offset: CGFloat, action: Selector) -> FirstClickButton {
      let button = FirstClickButton(image: NSImage(systemSymbolName: symbol, accessibilityDescription: label) ?? NSImage(),
                                    target: self, action: action)
      button.frame = CGRect(x: bar.bounds.width-offset, y: 2, width: 26, height: 26)
      button.autoresizingMask = [.minXMargin]
      button.toolTip = label
      button.setAccessibilityLabel(label)
      button.isBordered = false
      button.wantsLayer = true
      button.layer?.backgroundColor = NSColor(white: 0.10, alpha: 0.93).cgColor
      button.layer?.cornerRadius = 13
      button.contentTintColor = .white
      bar.addSubview(button)
      return button
    }
    _ = control("rectangle.split.2x1", "Arrange or snap visuals", offset: 95, action: #selector(layoutMenu(_:)))
    markButton = control("pencil.tip", "Mark a part to ask about it", offset: 64, action: #selector(toggleMark))
    _ = control("arrow.up.left.and.arrow.down.right", "Fit to content", offset: 33, action: #selector(fitWidget))
    let grip = WidgetGrip(frame: CGRect(x: content.bounds.maxX-32, y: 4, width: 28, height: 28))
    grip.autoresizingMask = [.minXMargin,.maxYMargin]
    grip.toolTip = "Drag to resize"
    grip.onResize = { [weak self] in
      self?.userSized = true
      self?.movedByUser = true
      self?.movedByVoice = false
    }

    content.addSubview(web)
    content.addSubview(bar)
    content.addSubview(grip)
    contentView = content
  }

  private func activeScreen() -> NSScreen? {
    if movedByUser, let match = NSScreen.screens.first(where: { $0.visibleFrame.intersects(frame.insetBy(dx: 40, dy: 40)) }) {
      return match
    }
    return preferredScreen ?? NSScreen.main
  }

  private func placeInitial() {
    if movedByUser, NSScreen.screens.contains(where: { $0.visibleFrame.intersects(frame.insetBy(dx: 40, dy: 40)) }) {
      return
    }
    movedByUser = false
    guard let screen = activeScreen() else { return }
    let start = CGSize(width: cardWidth(on: screen), height: Self.initialCardHeight)
    let target =
      besideAnchor(start, on: screen)
      ?? column.map { keptColumnFrame(column: $0, size: start, in: screen.visibleFrame, avoiding: kept(), margin: Self.margin) }
      ?? widgetFrame(corner: corner, size: start, in: screen.visibleFrame, margin: Self.margin)
    setFrame(target, display: true)
  }

  /// Find its place again at its present size: something it must keep clear of has changed.
  func reposition() {
    guard !movedByUser, isVisible, let screen = activeScreen() else { return }
    let size = frame.size
    let target =
      besideAnchor(size, on: screen)
      ?? column.map { keptColumnFrame(column: $0, size: size, in: screen.visibleFrame, avoiding: kept(), margin: Self.margin) }
      ?? widgetFrame(corner: corner, size: size, in: screen.visibleFrame, margin: Self.margin)
    if target != frame { setFrame(target, display: true, animate: true) }
  }

  private func resizeTo(height: CGFloat, loneFigure: Bool) {
    guard let screen = activeScreen() else { return }
    lastLoneFigure = loneFigure
    lastMeasuredHeight = height
    if userSized || autoLayout() { return }
    let room = screen.visibleFrame.insetBy(dx: Self.margin, dy: Self.margin)
    let newSize: CGSize
    if loneFigure {
      let figure = figureSize(widgetSize, in: screen.visibleFrame, margin: Self.margin)
      newSize = CGSize(width: min(figure.width, room.width), height: min(figure.height, room.height))
    } else {
      lastMeasuredHeight = height
      let width = min(cardWidth(on: screen), room.width)
      let clampedHeight = min(max(ceil(height), Self.minCardHeight), room.height)
      newSize = CGSize(width: width, height: clampedHeight)
    }
    if abs(frame.width - newSize.width) < 1 && abs(frame.height - newSize.height) < 1 { return }
    // Next to its anchor, it grows downwards from the anchor's top, unless the user moved it.
    if !movedByUser, let beside = besideAnchor(newSize, on: screen) {
      setFrame(beside, display: true)
      onResized()
      return
    }
    let target: CGRect
    if let column, !movedByUser {
      // A column keeps its top under the menu bar and grows downwards.
      target = keptColumnFrame(column: column, size: newSize, in: screen.visibleFrame, avoiding: kept(), margin: Self.margin)
    } else {
      target = resizedWidgetFrame(
        current: frame, newSize: newSize, corner: corner,
        in: screen.visibleFrame, margin: Self.margin, movedByUser: movedByUser)
    }
    setFrame(target, display: true)
    onResized()
  }

  @objc private func closePressed() {
    orderOut(nil)
    onClosed()
  }

  override func orderOut(_ sender: Any?) {
    previewID += 1
    clearMark()
    super.orderOut(sender)
    if movedByVoice { (movedByUser, movedByVoice, userSized) = (false, false, false) }
    if !pageAnchors.isEmpty {
      pageAnchors = [:]
      onAnchorsChanged()
    }
  }
}

extension WidgetWindow: VoiceMovable {
  /// From here on it counts as moved by the user, so nothing the AI draws next pushes it away.
  func moveByVoice(to frame: CGRect, on screen: NSScreen) {
    (movedByUser, movedByVoice) = (true, true)
    preferredScreen = screen
    setFrame(frame, display: true, animate: true)
  }
}

extension WidgetWindow: WKScriptMessageHandler {
  func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
    if let note = message.body as? [String: Any] {
      if let id = note["focus"] as? String {
        guard marking, isVisible else { return }
        markedPart = isAnchorName(id) ? id : nil
        return
      }
      if let frame = note["frame"] as? Int {
        if isVisible && frame == frameID { onFrame(frame) }
        return
      }
      if let token = note["preview"] as? Int {
        if token == previewID { openIfNeeded(preview: true) }
        return
      }
      if let action = note["lessonAction"] as? String {
        onLessonAction(action)
        return
      }
      if let number = note["open"] as? Int {
        onOpen(number)
        return
      }
      if let parts = note["anchors"] as? [String: Any] {
        anchorsArrived(parts)
        return
      }
      if let resize = note["resize"] as? [String: Any],
        let rawHeight = resize["height"] as? NSNumber
      {
        let loneFigure = (resize["loneFigure"] as? Bool) ?? false
        resizeTo(height: CGFloat(rawHeight.doubleValue), loneFigure: loneFigure)
        return
      }
    }
    guard message.body as? String == "ready" else { return }
    pageIsReady = true
    for call in calls { run(call) }
    calls = []
  }
}

extension WidgetWindow {
  /// Only names the helper would accept, and boxes of four sane numbers, inside the page.
  fileprivate func anchorsArrived(_ parts: [String: Any]) {
    var next: [String: CGRect] = [:]
    let page = web.bounds
    for (name, value) in parts.prefix(80) {
      guard isAnchorName(name), let box = value as? [NSNumber], box.count == 4 else { continue }
      let v = box.map { CGFloat($0.doubleValue) }
      guard v.allSatisfy(\.isFinite), v[2] >= 1, v[3] >= 1 else { continue }
      let rect = CGRect(x: v[0], y: v[1], width: v[2], height: v[3]).intersection(page)
      if !rect.isNull, !rect.isEmpty { next[name] = rect }
    }
    guard next != pageAnchors else { return }
    pageAnchors = next
    onAnchorsChanged()
  }
}

extension WidgetWindow: WKNavigationDelegate {
  func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
    action.request.url?.standardizedFileURL == page?.standardizedFileURL ? .allow : .cancel
  }

  func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
    calls = []
    crashed = true
    let wasShowing = isVisible
    orderOut(nil)
    loadPage()
    // Counts as closed, so the app stops sending changes to a drawing that is no longer there and
    // the next answer opens a fresh widget.
    if wasShowing { onClosed() }
  }
}
