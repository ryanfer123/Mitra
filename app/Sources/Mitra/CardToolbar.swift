import AppKit
import MitraCore

/// The same on-screen space is reserved whether or not the tools are showing.
/// Tracking areas remain active while a different app owns keyboard focus.
final class CardToolbar: NSView {
  let move = DragBar()
  let grip = WidgetGrip()
  let close = FirstClickButton()
  let arrange = FirstClickButton()
  let mark = FirstClickButton()
  let fit = FirstClickButton()
  let more = FirstClickButton()
  var onLayoutChange: () -> Void = {}
  var figure = false { didSet { if figure != oldValue { needsLayout = true } } }
  var marking = false {
    didSet {
      mark.configure(marking ? "eraser" : "pencil.and.scribble", marking ? "Clear annotation" : "Annotate a part to ask about it")
      refreshVisibility()
    }
  }
  var menuOpen = false { didSet { refreshVisibility() } }

  private let page: NSView
  private let row = DragBar()
  private let handle = NSView()
  private var regions: [NSTrackingArea] = []
  private var hideTask: Task<Void, Never>?
  private var edgeCheck: Task<Void, Never>?
  private var lastHover = false
  private var style = CardToolbarLayout.current
  private var autoHide = CardToolbarLayout.autoHide
  private var dragging = false
  private var keyboardFocus = false
  private var accessObservers: [NSKeyValueObservation] = []
  private var geometry: CardToolbarGeometry {
    CardToolbarGeometry(size: bounds.size, style: style, figure: figure)
  }
  private var vertical: Bool { style == .side }
  private let graphite = NSColor(srgbRed: 0.14, green: 0.17, blue: 0.22, alpha: 1)

  init(frame: CGRect, page: NSView) {
    self.page = page
    super.init(frame: frame)
    row.isHidden = autoHide && !Self.accessible
    grip.isHidden = row.isHidden
    addSubview(page)
    addSubview(move)
    addSubview(row)
    addSubview(grip)
    row.wantsLayer = true
    row.layer?.backgroundColor = graphite.cgColor
    row.layer?.cornerRadius = 11
    row.layer?.cornerCurve = .continuous
    move.toolTip = "Drag to move. Double-click to arrange visuals."
    row.onDoubleClick = { [weak self] in self?.move.onDoubleClick?() }
    row.onMoved = { [weak self] in self?.move.onMoved() }
    grip.toolTip = "Drag to resize"
    let dragState: (Bool) -> Void = { [weak self] active in
      self?.dragging = active
      self?.refreshVisibility()
    }
    move.onDrag = dragState
    row.onDrag = dragState
    grip.onDrag = dragState
    handle.wantsLayer = true
    handle.layer?.cornerRadius = 2
    close.configure("xmark", "Close visual")
    arrange.configure("rectangle.split.2x1", "Arrange or snap visuals")
    mark.configure("pencil.and.scribble", "Annotate a part to ask about it")
    fit.configure("arrow.up.left.and.arrow.down.right", "Fit to content")
    more.configure("ellipsis.circle", "More visual controls")
    for button in [close, arrange, mark, fit, more] {
      row.addSubview(button)
      button.onFocus = { [weak self] focused in
        self?.keyboardFocus = focused
        self?.refreshVisibility()
      }
    }
    let center = NotificationCenter.default
    center.addObserver(self, selector: #selector(settingsChanged), name: .mitraCardToolbarChanged, object: nil)
    accessObservers = [\.isVoiceOverEnabled, \.isSwitchControlEnabled].map { key in
      NSWorkspace.shared.observe(key) { [weak self] _, _ in
        Task { @MainActor in self?.refreshVisibility() }
      }
    }
    needsLayout = true
  }

  required init?(coder: NSCoder) { nil }

  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    let center = NotificationCenter.default
    for name in [NSWindow.didBecomeKeyNotification, NSWindow.didResignKeyNotification] {
      center.removeObserver(self, name: name, object: nil)
      if let window { center.addObserver(self, selector: #selector(refreshVisibility), name: name, object: window) }
    }
    center.removeObserver(self, name: NSWindow.didChangeOcclusionStateNotification, object: nil)
    if let window {
      center.addObserver(self, selector: #selector(visibilityChanged), name: NSWindow.didChangeOcclusionStateNotification, object: window)
    }
    visibilityChanged()
  }

  /// AppKit can omit tracking events over the WebKit surface of a panel
  /// in another app's Space. Check only when the card is on screen.
  @objc private func visibilityChanged() {
    edgeCheck?.cancel()
    edgeCheck = nil
    refreshVisibility()
    guard autoHide, window?.occlusionState.contains(.visible) == true else { return }
    edgeCheck = Task { [weak self] in
      while !Task.isCancelled {
        do { try await Task.sleep(for: .milliseconds(120)) } catch { return }
        guard let self else { return }
        if self.lastHover != self.pointerAtEdge { self.refreshVisibility() }
      }
    }
  }

  @objc private func settingsChanged() {
    let previous = style
    style = .current
    autoHide = CardToolbarLayout.autoHide
    if style != previous {
      needsLayout = true
      layoutSubtreeIfNeeded()
      onLayoutChange()
    }
    visibilityChanged()
  }

  override func layout() {
    super.layout()
    let g = geometry
    page.frame = g.page
    move.frame = g.handle
    row.frame = g.tools
    grip.frame = g.grip
    let compact = g.layout == .compact
    let buttons = compact ? [close, mark, more] : [close, arrange, mark, fit]
    for button in [close, arrange, mark, fit, more] { button.isHidden = !buttons.contains(button) }
    let unit = vertical ? row.bounds.height / CGFloat(buttons.count) : 36
    for (i, button) in buttons.enumerated() {
      let x = vertical || i == 0 ? 0 : row.bounds.width - unit * CGFloat(buttons.count - i)
      let y = vertical ? row.bounds.height - unit * CGFloat(i + 1) : 0
      button.frame = CGRect(x: x, y: y, width: 36, height: unit)
    }
    let parent = vertical || row.isHidden ? move : row
    if handle.superview !== parent { parent.addSubview(handle) }
    let midX = vertical ? move.bounds.midX : (close.frame.maxX + buttons[1].frame.minX) / 2
    handle.frame = CGRect(x: floor(midX) - 22, y: parent.bounds.midY - 2, width: 44, height: 4)
    handle.layer?.backgroundColor = parent === move ? graphite.cgColor : NSColor(white: 0.82, alpha: 1).cgColor
    updateRegions()
  }

  private func updateRegions() {
    let g = geometry
    let areas = [g.reveal, g.grip.insetBy(dx: -4, dy: -4), g.handle]
    guard regions.map(\.rect) != areas else { return }
    regions.forEach(removeTrackingArea)
    regions = areas.map { NSTrackingArea(rect: $0, options: [.activeAlways, .mouseEnteredAndExited, .enabledDuringMouseDrag], owner: self) }
    regions.forEach(addTrackingArea)
    refreshVisibility()
  }

  override func mouseEntered(with event: NSEvent) { refreshVisibility() }
  override func mouseExited(with event: NSEvent) { refreshVisibility() }

  private var pointerAtEdge: Bool {
    guard let window else { return false }
    let point = convert(window.mouseLocationOutsideOfEventStream, from: nil)
    return regions.contains { $0.rect.contains(point) }
  }

  @objc private func refreshVisibility() {
    // An editable unit value can keep the panel key indefinitely. Only focus
    // within the tools themselves should pin a toolbar over a working card.
    lastHover = pointerAtEdge
    let focused = keyboardFocus && window?.isKeyWindow == true
    if !autoHide || lastHover || marking || dragging || menuOpen || focused || Self.accessible {
      hideTask?.cancel()
      if row.isHidden { needsLayout = true }
      row.isHidden = false
      grip.isHidden = false
    } else if !row.isHidden {
      hideTask?.cancel()
      hideTask = Task { [weak self] in
        do { try await Task.sleep(for: .milliseconds(450)) } catch { return }
        self?.row.isHidden = true
        self?.grip.isHidden = true
        self?.needsLayout = true
      }
    }
  }

  static var accessible: Bool {
    NSWorkspace.shared.isVoiceOverEnabled || NSWorkspace.shared.isSwitchControlEnabled
  }
}

extension FirstClickButton {
  func configure(_ symbol: String, _ name: String) {
    image = NSImage(systemSymbolName: symbol, accessibilityDescription: name)?
      .withSymbolConfiguration(.init(pointSize: 15, weight: .medium))
    title = ""
    imagePosition = .imageOnly
    isBordered = false
    contentTintColor = .white
    toolTip = name
    setAccessibilityLabel(name)
  }
}
