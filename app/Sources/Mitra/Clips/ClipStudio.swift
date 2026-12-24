// Turns a take (MitraCore/Take.swift) into pictures, in a web page nobody sees.
//
//   take ──▶ clip.html in a hidden web view ──▶ thumbnail, or coded video pictures ──▶ ClipFile
//
// The page is the panel's own renderer with a pretend clock (panel/src/clip/page.ts), so 30 seconds of clip
// are drawn as fast as the Mac can, not in 30 seconds. It is loaded from the app's own files and has no
// network, like the drawing panel. The web view goes away when the work is done, so it costs nothing after.

import AppKit
import MitraCore
import WebKit

@MainActor
final class ClipStudio: NSObject {
  /// What the page says about a clip before it is made.
  struct Plan: Decodable, Sendable {
    struct Spoken: Decodable, Sendable {
      let line: Int
      /// Where in the clip this sentence starts, and how long it lasts, in seconds.
      let at: Double
      let seconds: Double
    }
    let title: String
    let seconds: Double
    let frames: Int
    let fps: Int
    let size: Int
    let voice: [Spoken]
  }

  /// Some finished pictures. The clip is done when `done` is true.
  struct Batch: Decodable, Sendable {
    struct Piece: Decodable, Sendable {
      let frame: Int
      let key: Bool
      let data: Data
    }
    let pieces: [Piece]
    /// How the video is coded. It comes once, with the first pieces.
    let config: Data?
    let progress: Double
    let done: Bool
  }

  struct Broken: Error {}

  private let page: URL?
  private var web: WKWebView?
  private var corner: NSPanel?
  private var hurry: (any NSObjectProtocol)?
  private var loading: CheckedContinuation<Void, any Error>?

  init(page: URL? = Bundle.main.resourceURL?.appending(path: "panel/clip.html")) {
    self.page = page
  }

  /// A small picture of the finished model, as a JPEG.
  func thumbnail(of take: Take, width: Int, height: Int) async throws -> Data {
    _ = try await load(take)
    let address: String = try await ask("return await window.clip.still(width, height)", ["width": width, "height": height])
    guard let comma = address.firstIndex(of: ","), let jpeg = Data(base64Encoded: String(address[address.index(after: comma)...]))
    else { throw Broken() }
    return jpeg
  }

  /// Get ready to make this take's clip.
  func load(_ take: Take) async throws -> Plan {
    try await open(dark: take.dark)
    let json = String(decoding: try JSONEncoder().encode(take), as: UTF8.self)
    return try decode(try await ask("return JSON.stringify(window.clip.load(JSON.parse(take)))", ["take": json]))
  }

  /// Draw for about a quarter of a second and hand over what is ready. Usually that is something, but the
  /// batch is empty while the coder catches up.
  func next() async throws -> Batch {
    let batch: Batch = try decode(try await ask("return JSON.stringify(await window.clip.encode(250))"))
    if batch.pieces.isEmpty { try await Task.sleep(for: .milliseconds(8)) }
    return batch
  }

  /// Nothing more to make for now: give the memory back.
  func close() {
    web?.navigationDelegate = nil
    web?.stopLoading()
    web = nil
    corner?.orderOut(nil)
    corner = nil
    if let hurry { ProcessInfo.processInfo.endActivity(hurry) }
    hurry = nil
    finishLoading(throwing: Broken())
  }

  // ---- the hidden page ----

  private func open(dark: Bool) async throws {
    let look = NSAppearance(named: dark ? .darkAqua : .aqua)
    if let web {
      web.appearance = look
      return
    }
    guard let page else { throw Broken() }
    let settings = WKWebViewConfiguration()
    settings.websiteDataStore = .nonPersistent()
    settings.preferences.javaScriptCanOpenWindowsAutomatically = false
    // The same size as LAYOUT in panel/src/clip/paint.ts. The page draws at 2.4 times that.
    let new = WKWebView(frame: CGRect(x: 0, y: 0, width: 450, height: 450), configuration: settings)
    new.appearance = look
    new.navigationDelegate = self
    web = new
    keepAwake(new)
    try await withCheckedThrowingContinuation { continuation in
      loading = continuation
      new.loadFileURL(page, allowingReadAccessTo: page.deletingLastPathComponent())
    }
  }

  /// macOS slows a page down to a crawl five seconds after nobody can see it, and a clip then takes minutes.
  /// So the page sits in a window that counts as on the screen: all of it is past the bottom left corner but
  /// for one point, it is see-through, and clicks go through it.
  private func keepAwake(_ web: WKWebView) {
    hurry = ProcessInfo.processInfo.beginActivity(options: .userInitiatedAllowingIdleSystemSleep, reason: "Making a clip")
    let screen = NSScreen.screens.first?.frame ?? .zero
    let size = web.frame.size
    let window = CornerWindow(
      contentRect: CGRect(x: screen.minX + 1 - size.width, y: screen.minY + 1 - size.height, width: size.width, height: size.height),
      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    window.level = .screenSaver  // nothing covers it, so it always counts as seen
    window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    window.isOpaque = false
    window.backgroundColor = .clear
    window.hasShadow = false
    window.alphaValue = 0.01
    window.ignoresMouseEvents = true
    window.hidesOnDeactivate = false
    window.isReleasedWhenClosed = false
    window.isExcludedFromWindowsMenu = true
    window.contentView = web
    window.orderFrontRegardless()
    corner = window
  }

  /// Windows are normally pushed back onto the screen. This one belongs outside it.
  private final class CornerWindow: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
  }

  private func finishLoading(throwing problem: (any Error)? = nil) {
    guard let waiting = loading else { return }
    loading = nil
    if let problem { waiting.resume(throwing: problem) } else { waiting.resume() }
  }

  /// Every answer from the page is text, so nothing else can come out of it. A page that doesn't answer
  /// within half a minute is stuck, and is thrown away.
  private func ask(_ script: String, _ values: [String: Any] = [:]) async throws -> String {
    guard let web else { throw Broken() }
    return try await withCheckedThrowingContinuation { continuation in
      let answer = OnlyOnce(continuation)
      web.callAsyncJavaScript(script, arguments: values, in: nil, in: .page) { result in
        switch result {
        case .success(let value): answer.give((value as? String).map { .success($0) } ?? .failure(Broken()))
        case .failure(let problem): answer.give(.failure(problem))
        }
      }
      Task { [weak self] in
        try? await Task.sleep(for: .seconds(30))
        if answer.give(.failure(Broken())) { self?.close() }
      }
    }
  }

  /// The page's answer or the end of the wait, whichever comes first.
  @MainActor
  private final class OnlyOnce {
    private var waiting: CheckedContinuation<String, any Error>?
    init(_ continuation: CheckedContinuation<String, any Error>) { waiting = continuation }

    @discardableResult
    func give(_ result: Result<String, any Error>) -> Bool {
      guard let waiting else { return false }
      self.waiting = nil
      waiting.resume(with: result)
      return true
    }
  }

  private func decode<Answer: Decodable>(_ json: String) throws -> Answer {
    try JSONDecoder().decode(Answer.self, from: Data(json.utf8))
  }
}

extension ClipStudio: WKNavigationDelegate {
  func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) { finishLoading() }

  func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: any Error) {
    finishLoading(throwing: error)
  }

  func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: any Error) {
    finishLoading(throwing: error)
  }

  /// It stays on its own page.
  func webView(_ webView: WKWebView, decidePolicyFor action: WKNavigationAction) async -> WKNavigationActionPolicy {
    action.request.url?.standardizedFileURL == page?.standardizedFileURL ? .allow : .cancel
  }

  func webViewWebContentProcessDidTerminate(_ webView: WKWebView) { close() }
}
