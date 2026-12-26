// The floating window that plays a YouTube video, with YouTube's own player inside.
//
//   AppController ── play(id, title), control(action), mitra(isBusy:) ──▶ VideoPanel ──▶ player page
//   AppController ◀── onMessage ── "This video can't be played"
//   VideoPanel    ◀── {playing: true}, {error: 150}, {title: "…"} ── player page
//
// When it plays and when it pauses is decided by VideoRules (MitraCore/Videos.swift). The player page
// is separate from the drawing panel, because that one may never reach the internet. It receives only
// the 11 characters of a video ID, and keeps no cookies after Mitra quits.

import AppKit
import MitraCore
import WebKit

@MainActor
final class VideoPanel: NSPanel {
  /// Something to tell the user, ready to show.
  var onMessage: (String) -> Void = { _ in }
  /// Opens a page in the user's browser.
  var openInBrowser: (URL) -> Void = { NSWorkspace.shared.open($0) }

  private static let barHeight: CGFloat = 28
  private static let margin: CGFloat = 24
  /// YouTube only wants to know which app its player runs in. Nothing is loaded from this address.
  private static let home = URL(string: "https://app.mitra.mac")!

  private lazy var web: WKWebView = {
    let settings = WKWebViewConfiguration()
    settings.websiteDataStore = .nonPersistent()
    settings.mediaTypesRequiringUserActionForPlayback = []  // it may start without a click
    let view = PanelWebView(frame: .zero, configuration: settings)
    settings.userContentController.add(self, name: "video")
    view.navigationDelegate = self
    view.uiDelegate = self
    return view
  }()
  private var playerBuilt = false
  private let name = NSTextField(labelWithString: "")
  private var rules = VideoRules()
  private var video: VideoID?
  private var movedByUser = false
  /// It was put there by voice, so only until it closes. See VoiceMovable.
  private var movedByVoice = false

  init() {
    super.init(
      contentRect: CGRect(x: 0, y: 0, width: 560, height: 315 + Self.barHeight),
      styleMask: [.borderless, .nonactivatingPanel, .resizable], backing: .buffered, defer: false)
    level = .floating
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    isOpaque = false
    backgroundColor = .clear
    hasShadow = true
    hidesOnDeactivate = false
    isReleasedWhenClosed = false
    animationBehavior = .utilityWindow
    minSize = CGSize(width: 320, height: 200 + Self.barHeight)  // YouTube's player needs this much room
    title = "Mitra video"  // for VoiceOver; it isn't shown
  }

  /// Typing must keep going to the app the user is in. Clicks work without this.
  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }

  // ---- what the app can ask for ----

  /// Open this video, in place of the one before. It starts as soon as Mitra is quiet.
  func play(_ id: VideoID, title: String) {
    if !playerBuilt { buildContent(); playerBuilt = true }
    video = id
    name.stringValue = title
    rules.opened()
    web.loadHTMLString(Self.page(for: id, play: rules.shouldPlay), baseURL: Self.home)
    if !isVisible { place() }
    orderFrontRegardless()
  }

  /// The open video, for the list the AI gets (WidgetDesk). Nil while there is none.
  var open: OpenWidget? {
    guard video != nil, isVisible else { return nil }
    let room = (screen ?? NSScreen.main)?.visibleFrame ?? frame
    return OpenWidget(
      id: "video", title: name.stringValue, state: rules.isPlayingForUser ? "playing" : "paused",
      size: videoSizeName(width: frame.width, in: room, bar: Self.barHeight))
  }

  /// Where the video window is, or where it will open next. Widgets can stand beside it.
  var placementFrame: CGRect? {
    if isVisible { return frame }
    let mouse = NSEvent.mouseLocation
    guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main
    else { return nil }
    let room = screen.visibleFrame.insetBy(dx: Self.margin, dy: Self.margin)
    let size = movedByUser ? frame.size : videoSize(in: screen.visibleFrame, bar: Self.barHeight, margin: Self.margin)
    return CGRect(origin: CGPoint(x: room.minX, y: room.minY), size: size)
  }

  func control(_ action: VideoAction) {
    guard video != nil else { return }
    rules.asked(for: action)
    apply()
  }

  /// A new size, asked for by voice.
  func resize(to size: WidgetSize) {
    guard video != nil, let screen = screen ?? NSScreen.main else { return }
    let target = videoSize(size, in: screen.visibleFrame, bar: Self.barHeight, margin: Self.margin)
    setFrame(resizedInPlace(frame, to: target, in: screen.visibleFrame, margin: Self.margin), display: true, animate: true)
  }

  /// Mitra began or stopped listening, thinking or speaking.
  func mitra(isBusy: Bool) {
    rules.mitra(isBusy: isBusy)
    apply()
  }

  func closeVideo() {
    guard video != nil else { return }
    video = nil
    rules.closed()
    orderOut(nil)
    if movedByVoice { (movedByUser, movedByVoice) = (false, false) }
    web.loadHTMLString("", baseURL: nil)  // an empty page, so no sound can go on
  }

  // ---- the player ----

  private func apply() {
    guard video != nil else { return }
    web.callAsyncJavaScript(
      "if (window.want) window.want(play)", arguments: ["play": rules.shouldPlay], in: nil, in: .page)
  }

  /// `wanted` remembers the last order, because YouTube's player needs about a second to load and
  /// ignores everything until it is ready.
  private static func page(for id: VideoID, play: Bool) -> String {
    """
    <!doctype html><meta name="referrer" content="strict-origin-when-cross-origin">
    <style>html, body { margin: 0; height: 100%; background: #000; overflow: hidden }
    iframe { display: block; width: 100%; height: 100% }</style>
    <div id="player"></div>
    <script>
      const tell = (note) => webkit.messageHandlers.video.postMessage(note);
      let player, ready = false, wanted = \(play), nudged = false;
      // If the player won't start with sound (an autoplay rule), start it muted and turn the sound
      // back on a moment later. Asked to play means it plays, without a click.
      const nudge = () => setTimeout(() => {
        if (!ready || !wanted || nudged) return;
        const state = player.getPlayerState();
        if (state === 1 || state === 3) return;  // playing or loading already
        nudged = true;
        player.mute();
        player.playVideo();
      }, 1200);
      const obey = () => {
        if (!ready) return;
        if (wanted) { player.playVideo(); nudge(); } else player.pauseVideo();
      };
      window.want = (play) => { if (play !== wanted) { wanted = play; obey(); } };
      function onYouTubeIframeAPIReady() {
        player = new YT.Player("player", {
          width: "100%", height: "100%", videoId: "\(id.text)",
          playerVars: { playsinline: 1, fs: 0, rel: 0, origin: "\(home.absoluteString)" },
          events: {
            onReady: () => {
              ready = true;
              if (wanted) obey();
              // The app may have changed its mind while the player loaded, so it answers this.
              tell({ ready: true, title: player.getVideoData().title });
            },
            onStateChange: ({ data }) => {
              if (data === 1 && nudged && player.isMuted()) setTimeout(() => player.unMute(), 300);
              // 0 ended, 1 playing, 2 paused. The others are steps on the way to one of these.
              if (data > 2 || data < 0) return;
              wanted = data === 1;
              tell({ playing: wanted });
            },
            onError: ({ data }) => tell({ error: data }),
          },
        });
      }
    </script>
    <script src="https://www.youtube.com/iframe_api" onerror="tell({ error: 5 })"></script>
    """
  }

  private func failed(_ problem: VideoProblem) {
    guard let video else { return }
    closeVideo()
    switch problem {
    case .onlyOnYouTube: openInBrowser(video.page)
    case .cannotPlay: onMessage("This video can't be played.")
    }
  }

  // ---- the window ----

  private func buildContent() {
    let size = frame.size
    let content = NSView(frame: CGRect(origin: .zero, size: size))
    // The bar sits above the player, so nothing ever covers the video.
    web.frame = CGRect(x: 0, y: 0, width: size.width, height: size.height - Self.barHeight)
    web.autoresizingMask = [.width, .height]
    web.underPageBackgroundColor = .black

    let bar = VideoTitleBar(
      frame: CGRect(x: 0, y: size.height - Self.barHeight, width: size.width, height: Self.barHeight))
    bar.autoresizingMask = [.width, .minYMargin]
    bar.onMoved = { [weak self] in
      self?.movedByUser = true
      self?.movedByVoice = false
    }
    bar.close.target = self
    bar.close.action = #selector(closePressed)
    name.font = .systemFont(ofSize: 12, weight: .medium)
    name.lineBreakMode = .byTruncatingTail
    name.frame = CGRect(x: 36, y: 6, width: size.width - 72, height: 16)
    name.allowsExpansionToolTips = true
    name.autoresizingMask = [.width]
    bar.addSubview(name)

    content.addSubview(web)
    content.addSubview(bar)
    let glass = NSGlassEffectView(frame: content.frame)
    glass.cornerRadius = 16
    glass.tintColor = NSColor.windowBackgroundColor.withAlphaComponent(0.6)
    glass.contentView = content
    contentView = glass
  }

  /// The lower left of the display in use, because drawings and cards open on the right.
  private func place() {
    if movedByUser, NSScreen.screens.contains(where: { $0.visibleFrame.intersects(frame.insetBy(dx: 60, dy: 60)) }) {
      return
    }
    movedByUser = false
    let mouse = NSEvent.mouseLocation
    guard let screen = NSScreen.screens.first(where: { NSMouseInRect(mouse, $0.frame, false) }) ?? NSScreen.main
    else { return }
    let room = screen.visibleFrame.insetBy(dx: Self.margin, dy: Self.margin)
    let size = videoSize(in: screen.visibleFrame, bar: Self.barHeight, margin: Self.margin)
    setFrame(CGRect(origin: CGPoint(x: room.minX, y: room.minY), size: size), display: true)
  }

  @objc private func closePressed() { closeVideo() }
}

extension VideoPanel: VoiceMovable {
  func moveByVoice(to frame: CGRect, on screen: NSScreen) {
    (movedByUser, movedByVoice) = (true, true)
    setFrame(frame, display: true, animate: true)
  }
}

extension VideoPanel: WKScriptMessageHandler {
  /// Only our own page may speak here, never YouTube's frame inside it.
  func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
    guard video != nil, message.frameInfo.isMainFrame, let note = message.body as? [String: Any] else { return }
    if let title = note["title"] as? String, name.stringValue.isEmpty { name.stringValue = title }  // a clicked card
    // "Play X" opens the window while Mitra is still finishing its answer, so the page starts out
    // paused. By the time the player is ready Mitra is usually quiet, so tell it what we want now.
    if note["ready"] as? Bool == true { apply() }
    if let playing = note["playing"] as? Bool { rules.playerChanged(isPlaying: playing) }
    if let code = note["error"] as? Int { failed(VideoProblem(code: code)) }
  }
}

extension VideoPanel: WKNavigationDelegate, WKUIDelegate {
  /// The window itself stays on our page. YouTube's player may load what it needs inside its frame.
  func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
    guard let target = action.targetFrame else { return .allow }  // a new window: see createWebViewWith
    guard target.isMainFrame, action.navigationType != .other else {
      return target.isMainFrame && !Self.isOurs(action.request.url) ? .cancel : .allow
    }
    open(action.request.url)
    return .cancel
  }

  /// "Watch on YouTube" and other links want a new window. They open in the browser.
  func webView(
    _ webView: WKWebView, createWebViewWith configuration: WKWebViewConfiguration, for action: WKNavigationAction,
    windowFeatures: WKWindowFeatures
  ) -> WKWebView? {
    open(action.request.url)
    return nil
  }

  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { apply() }

  func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { failed(.cannotPlay) }

  private static func isOurs(_ url: URL?) -> Bool {
    url?.absoluteString == "about:blank" || url?.host() == home.host()
  }

  private func open(_ url: URL?) {
    if let url, let link = openableLink(url.absoluteString) { openInBrowser(link) }
  }
}

/// Keep YouTube's own controls and 16:9 viewport intact. Only the native
/// Close control moves to the chosen edge of the title bar.
private final class VideoTitleBar: DragBar {
  let close = FirstClickButton()
  private var hide: Task<Void, Never>?
  private var inside = false
  private var dragging = false

  override init(frame: NSRect) {
    super.init(frame: frame)
    close.configure("xmark", "Close video")
    close.contentTintColor = .labelColor
    close.isHidden = CardToolbarLayout.autoHide && !CardToolbar.accessible
    addSubview(close)
    toolTip = "Drag to move"
    onDrag = { [weak self] in self?.dragging = $0; self?.refresh() }
    addTrackingArea(NSTrackingArea(rect: .zero, options: [.inVisibleRect, .mouseEnteredAndExited, .activeAlways], owner: self))
    NotificationCenter.default.addObserver(self, selector: #selector(refresh), name: .mitraCardToolbarChanged, object: nil)
    refresh()
  }

  required init?(coder: NSCoder) { nil }
  override func mouseEntered(with event: NSEvent) { inside = true; refresh() }
  override func mouseExited(with event: NSEvent) { inside = false; refresh() }

  @objc private func refresh() {
    let side = CardToolbarLayout.current == .side
    close.frame = CGRect(x: side ? bounds.width - 34 : 4, y: 0, width: 30, height: 28)
    close.autoresizingMask = side ? [.minXMargin] : [.maxXMargin]
    hide?.cancel()
    if inside || dragging || !CardToolbarLayout.autoHide || CardToolbar.accessible {
      close.isHidden = false
    } else {
      hide = Task { [weak self] in
        do { try await Task.sleep(for: .milliseconds(450)) } catch { return }
        self?.close.isHidden = true
      }
    }
  }
}
