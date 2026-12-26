import AppKit
import MitraCore
import SwiftUI

/// Separate from an assistant turn. A draft never enters chat history or starts a tool.
@MainActor
final class NotchDictation {
  enum Phase: Equatable {
    case idle, listening, recorded, preparing, review(String, String?, Bool), inserting, problem(String)
  }
  private let microphone = MicRecorder()
  private let target = TextTyper()
  private var phase = Phase.idle
  private var samples = Data()
  private var window: DraftPanel?
  private var task: Task<Void, Never>?
  private var timeout: Task<Void, Never>?
  private var source: NSRunningApplication?
  private var context = DictationClip.Context.plain
  private var started = Date()
  private var sessionID = UUID()
  var changed: () -> Void = {}
  var allowed: () -> Bool = { false }
  var active: Bool { phase != .idle }

  func cancel() {
    guard active else { return }
    sessionID = UUID()
    task?.cancel()
    timeout?.cancel()
    microphone.stop()
    source = nil
    samples = Data()
    phase = .idle
    window?.orderOut(nil)
    window = nil
    changed()
  }

  func begin() {
    guard !active else { return }
    guard allowed() else { return problem("Dictation is unavailable in this app.") }
    if microphone.requestIfNeeded({ [weak self] granted in
      guard let self, !self.active else { return }
      self.problem(granted ? "Hold Shift, Option and Space to dictate." : MicRecorder.deniedMessage)
    }) { return }
    source = NSWorkspace.shared.frontmostApplication
    target.remember(readSelection: false, hidden: false)
    guard target.box?.state != .password else { return problem("Dictation is off in password fields.") }
    context = DraftDestination.context(for: source?.bundleIdentifier)
    let id = sessionID
    microphone.onFailed = { [weak self] message in
      guard let self, self.sessionID == id else { return }
      self.problem(message)
    }
    microphone.onAudio = { [weak self] part in
      guard let self, self.phase == .listening else { return }
      if self.samples.count + part.count > 960000 { self.problem("Dictate up to 30 seconds at a time.") }
      else { self.samples.append(part) }
    }
    started = Date()
    present(.listening)
    microphone.start()
    guard phase == .listening else { return }
    timeout = Task { [weak self] in
      try? await Task.sleep(for: .seconds(29))
      guard !Task.isCancelled, let self, self.phase == .listening else { return }
      self.pendingReview()
    }
  }

  private func pendingReview() {
    for piece in microphone.finish() { samples.append(piece) }
    present(.recorded)
  }

  func finish(using settings: SettingsStore) {
    guard phase == .listening || phase == .recorded else { return }
    timeout?.cancel()
    if phase == .listening { for piece in microphone.finish() { samples.append(piece) } }
    guard samples.count >= 8000 else { return problem("Hold Shift, Option and Space while you speak.") }
    guard allowed(), target.box?.state != .password else { return cancel() }
    let clip = samples
    samples = Data()
    let id = sessionID
    present(.preparing)
    task = Task { [weak self] in
      guard let self, self.sessionID == id else { return }
      do {
        guard let key = settings.keys.sarvam, !key.isEmpty else {
          return self.problem("Connect Sarvam in Settings to dictate.")
        }
        var request = try DictationClip.request(pcm: clip, context: context)
        request.setValue(key, forHTTPHeaderField: "api-subscription-key")
        request.timeoutInterval = 15
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.timeoutIntervalForResource = 22
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let (data, response) = try await session.data(for: request, delegate: NoMitraRedirect())
        guard !Task.isCancelled, self.sessionID == id else { return }
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200: break
        case 401, 403: return problem("Check your Sarvam Dictate access in Settings.")
        case 429: return problem("Sarvam is busy. Try again in a moment.")
        default: return problem("Sarvam couldn’t transcribe this recording.")
        }
        let result = try DictationClip.parse(data)
        let name = canInsert(result.text) ? source?.localizedName : nil
        present(.review(result.text, name, result.degraded))
        if name != nil { watchFocus() }
      } catch {
        guard !Task.isCancelled, self.sessionID == id else { return }
        problem(error as? DictationClip.Failure == .noSpeech ? "No speech detected." : "Couldn’t finish dictation. Try again.")
      }
    }
  }

  private func watchFocus() {
    timeout = Task { [weak self] in
      while !Task.isCancelled {
        try? await Task.sleep(for: .milliseconds(500))
        guard !Task.isCancelled, let self, case .review(let text, _, let raw) = self.phase else { return }
        if !self.canInsert(text) {
          self.present(.review(text, nil, raw))
          return
        }
      }
    }
  }

  private func canInsert(_ text: String) -> Bool {
    guard allowed(), source?.isTerminated == false, let app = target.bundleID else { return false }
    return DraftDestination.permitsInsertion(text, bundle: app, box: target.box, sameField: target.isSameBoxActive)
  }

  private func insert() {
    guard case .review(let text, .some, let raw) = phase else { return }
    guard canInsert(text) else { return present(.review(text, nil, raw)) }
    timeout?.cancel()
    present(.inserting)
    task = Task { [weak self] in
      guard !Task.isCancelled, let self else { return }
      let ok = self.canInsert(text) ? await self.target.paste(text) : false
      guard !Task.isCancelled else { return }
      if ok { self.cancel() } else { self.present(.review(text, nil, raw)) }
    }
  }

  private func copy() {
    guard case .review(let text, _, _) = phase else { return }
    let board = NSPasteboard.general
    board.clearContents()
    if board.setString(text, forType: .string) { cancel() }
  }

  private func problem(_ message: String) {
    microphone.stop()
    samples = Data()
    timeout?.cancel()
    present(.problem(message))
    timeout = Task { [weak self] in
      try? await Task.sleep(for: .seconds(5))
      if !Task.isCancelled { self?.cancel() }
    }
  }

  private func present(_ value: Phase) {
    let first = !active
    phase = value
    if first { changed() }
    let panel = window ?? DraftPanel(contentRect: .zero, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    window = panel
    panel.showAtNotch(title:"Mitra dictation") { width in
      DraftView(phase: value, width: width,
      started: started, insert: { [weak self] in self?.insert() }, copy: { [weak self] in self?.copy() },
      cancel: { [weak self] in self?.cancel() })
    }
  }
}

final class DraftPanel: NSPanel {
  func showAtNotch<V:View>(title: String, content make: (CGFloat) -> V) {
    guard let screen = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) ?? NSScreen.main else { return }
    let panel = self
    panel.hidesOnDeactivate = false
    panel.isReleasedWhenClosed = false
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.hasShadow = false
    panel.level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 6)
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    panel.title = title
    let notch = notchPlace(frame:screen.frame,safeTop:screen.safeAreaInsets.top,left:screen.auxiliaryTopLeftArea,right:screen.auxiliaryTopRightArea)
    let content = FirstClickHostingView(rootView: make(min(490,screen.frame.width-24)))
    panel.contentView = content
    let size = content.fittingSize
    let top = notch.hasNotch ? notch.rect.minY : screen.visibleFrame.maxY
    panel.setFrame(CGRect(x: notch.rect.midX-size.width/2, y:top-size.height, width:size.width,height:size.height), display:true)
    panel.orderFrontRegardless()
  }
  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
}

final class NoMitraRedirect: NSObject, URLSessionTaskDelegate {
  func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
    newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
    completionHandler(nil)
  }
}

struct DraftView: View {
  let phase: NotchDictation.Phase
  var width: CGFloat = 490
  var started = Date()
  var insert: () -> Void = {}
  var copy: () -> Void = {}
  var cancel: () -> Void = {}
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      switch phase {
      case .review(let text, let name, let raw):
        if raw { Text("Unedited transcript").font(.callout).foregroundStyle(.white.opacity(0.78)) }
        ViewThatFits(in: .vertical) {
          draft(text)
          ScrollView { draft(text) }.frame(height: 164)
        }.frame(maxHeight: 164, alignment: .topLeading).fixedSize(horizontal: false, vertical: true)
        HStack(spacing: 18) {
          Button("Discard", action: cancel).keyboardShortcut(.cancelAction)
          Spacer(minLength: 0)
          if let name {
            Button("Copy", action: copy)
            primary("Insert in " + name, action: insert)
          } else {
            primary("Copy", action: copy)
          }
        }
      case .listening:
        HStack(spacing: 12) {
          Text("Listening").fontWeight(.medium)
          Text(started, style: .timer).monospacedDigit().foregroundStyle(.white.opacity(0.78))
          Spacer()
          Button("Cancel", action: cancel)
        }
      case .problem(let message):
        HStack { Text(message).fixedSize(horizontal:false, vertical:true); Spacer(); Button("Close", action: cancel) }
      case .recorded:
        HStack { Text("Release the keys to review your recording."); Spacer(); Button("Discard", action: cancel) }
      case .preparing:
        HStack { Text("Preparing draft…"); Spacer(); Button("Cancel", action: cancel) }
      case .inserting: Text("Inserting text…")
      case .idle: EmptyView()
      }
    }
    .buttonStyle(.plain)
    .font(.system(size: 15))
    .padding(.horizontal, 20).padding(.vertical, 16)
    .frame(width:width, alignment:.leading)
    .foregroundStyle(.white)
    .background(.black, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
    .preferredColorScheme(.dark)
  }
  private func draft(_ text: String) -> some View {
    Text(verbatim: text).font(.system(size:17)).lineSpacing(3)
      .fixedSize(horizontal:false, vertical:true).frame(maxWidth:.infinity, alignment:.leading)
  }
  private func primary(_ title: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Text(title).lineLimit(1).fontWeight(.medium).foregroundStyle(.black)
        .padding(.horizontal,14).frame(height:34)
        .background(Color(red:0.73,green:0.82,blue:1),in:RoundedRectangle(cornerRadius:9))
        .contentShape(Rectangle())
    }
  }
}
