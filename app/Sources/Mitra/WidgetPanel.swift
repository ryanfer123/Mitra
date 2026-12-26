// Live cards under the menu bar, such as a GitHub build, that keep updating while the user works.
//
//   helper ── widget.update ──▶ AppController ──▶ WidgetPanel.update ──▶ the card changes
//   the user clicks ✕          ──▶ onClosed(id) ──▶ widget.closed ──▶ the helper stops checking
//
//   ┌────────────────────────────────────┐
//   │ ◌  mitra                  2m 14s  │   ◌ turns while it runs, then ✓ green or ✕ red
//   │    Fix login on Safari             │
//   │    ◌ Deploy              running   │   running and failed jobs come first
//   │    ✓ Lint                    18s   │
//   └────────────────────────────────────┘
//
// The window never takes typing away from the app in front, and the cards' words come from GitHub, so
// they are only ever shown as plain text. MitraCore/LiveWidget.swift holds the rules.

import AppKit
import MitraCore
import Observation
import SwiftUI

@MainActor @Observable
final class LiveWidgetsModel {
  var list = LiveWidgetList()
  /// How wide the cards are. "Make it bigger" changes it.
  var size: WidgetSize = .medium
}

@MainActor
final class WidgetPanel: NSPanel {
  /// The user closed a card.
  var onClosed: (String) -> Void = { _ in }

  private static let margin: CGFloat = 14
  private let model = LiveWidgetsModel()
  private var hosting: FirstClickHostingView<LiveCards>!
  /// Its top left corner after "move it to the left", until the last card closes. Nil: top right.
  private var movedTo: CGPoint?

  init() {
    super.init(
      contentRect: CGRect(x: 0, y: 0, width: liveCardWidth(.medium), height: 100),
      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    level = .floating
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
    isOpaque = false
    backgroundColor = .clear
    hasShadow = false  // each card has its own soft shadow
    hidesOnDeactivate = false
    isReleasedWhenClosed = false
    animationBehavior = .utilityWindow
    title = "Mitra live cards"
    hosting = FirstClickHostingView(
      rootView: LiveCards(
        model: model,
        open: { NSWorkspace.shared.open($0) },
        close: { [weak self] id in self?.close(id) }))
    contentView = hosting
  }

  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }

  /// Where the cards are now, so drawings can stay clear of them. Nil while none is shown.
  var shownFrame: CGRect? { isVisible ? frame : nil }

  /// The cards on screen, for the list the AI gets (WidgetDesk). Their ids are already "build:owner/name".
  var open: [OpenWidget] {
    guard isVisible else { return [] }
    return model.list.widgets.map { OpenWidget(id: $0.id, title: $0.title, state: $0.state.rawValue, size: model.size) }
  }

  /// Show or change a card. Returns true when this update finished its build.
  @discardableResult
  func update(_ widget: LiveWidget) -> Bool {
    let finished = model.list.update(widget)
    refit()
    return finished
  }

  func closeAll() {
    for widget in model.list.widgets { close(widget.id) }
  }

  /// A new size, asked for by voice.
  func resize(to size: WidgetSize) {
    model.size = size
    refit()
  }

  func close(_ id: String) {
    guard model.list.close(id) else { return }
    onClosed(id)
    refit()
  }

  /// As tall as its cards, in the top right corner under the menu bar of the display in use, or where
  /// the user sent it. Called after every update, so a moved card must not jump back here.
  private func refit() {
    guard !model.list.widgets.isEmpty else {
      movedTo = nil
      model.size = .medium
      return orderOut(nil)
    }
    hosting.layoutSubtreeIfNeeded()
    let height = max(60, hosting.fittingSize.height)
    let mouse = NSEvent.mouseLocation
    let screen =
      isVisible ? (self.screen ?? NSScreen.main) : (NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main)
    guard let visible = screen?.visibleFrame else { return }
    let size = CGSize(width: liveCardWidth(model.size), height: height)
    let target: CGRect
    if let movedTo {
      // As if it hung from that corner: a new card grows downwards, but never off the screen.
      let hanging = CGPoint(x: movedTo.x + size.width / 2, y: movedTo.y - size.height / 2)
      target = placedFrames([size], at: .point(hanging), in: visible, margin: Self.margin)[0]
    } else {
      target = placedFrames([size], at: .spot(.topRight), in: visible, margin: Self.margin)[0]
    }
    setFrame(target, display: true)
    orderFrontRegardless()
  }
}

extension WidgetPanel: VoiceMovable {
  func moveByVoice(to frame: CGRect, on screen: NSScreen) {
    movedTo = CGPoint(x: frame.minX, y: frame.maxY)
    setFrame(frame, display: true, animate: true)
  }
}

// ---- the cards ----

struct LiveCards: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  let model: LiveWidgetsModel
  let open: (URL) -> Void
  let close: (String) -> Void

  var body: some View {
    VStack(spacing: 10) {
      ForEach(model.list.widgets) { widget in
        LiveCard(widget: widget, open: open, close: { close(widget.id) })
          .transition(reduceMotion ? .identity : .opacity)
      }
    }
    .padding(10)  // room for the shadows
    .frame(width: liveCardWidth(model.size), alignment: .top)
    .fixedSize(horizontal: false, vertical: true)
    .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: model.list.widgets.map(\.id))
  }
}

private extension LiveState {
  var tint: Color {
    switch self {
    case .waiting: .secondary
    case .running: Color(red: 0.98, green: 0.69, blue: 0.23)
    case .passed: Color(red: 0.20, green: 0.78, blue: 0.35)
    case .failed: Color(red: 1.0, green: 0.27, blue: 0.23)
    case .stopped: .secondary
    }
  }

  var symbol: String {
    switch self {
    case .waiting: "clock"
    case .running: "circle.dotted"
    case .passed: "checkmark.circle.fill"
    case .failed: "xmark.circle.fill"
    case .stopped: "stop.circle"
    }
  }

  var words: String {
    switch self {
    case .waiting: "waiting"
    case .running: "running"
    case .passed: "passed"
    case .failed: "failed"
    case .stopped: "stopped"
    }
  }
}

/// The state's mark. While running, a small arc turns, the way Xcode shows a build.
private struct StateMark: View {
  let state: LiveState
  let size: CGFloat

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    if state == .running {
      TimelineView(.animation(paused: reduceMotion)) { timeline in
        let angle = timeline.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1) * 360
        ZStack {
          Circle().stroke(state.tint.opacity(0.22), lineWidth: size / 7)
          Circle().trim(from: 0, to: 0.3).stroke(state.tint, style: StrokeStyle(lineWidth: size / 7, lineCap: .round))
            .rotationEffect(.degrees(reduceMotion ? 0 : angle))
        }
        .frame(width: size * 0.82, height: size * 0.82)
        .frame(width: size, height: size)
      }
    } else {
      Image(systemName: state.symbol)
        .font(.system(size: size * 0.86, weight: .semibold))
        .foregroundStyle(state.tint)
        .frame(width: size, height: size)
        .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
    }
  }
}

private struct LiveCard: View {
  let widget: LiveWidget
  let open: (URL) -> Void
  let close: () -> Void

  @State private var controls = false
  @State private var hide: Task<Void, Never>?
  @AppStorage(CardToolbarLayout.key) private var layout = CardToolbarLayout.side.rawValue
  @AppStorage(CardToolbarLayout.autoHideKey) private var autoHide = true
  @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver

  var body: some View {
    let side = layout == CardToolbarLayout.side.rawValue
    let visible = !autoHide || controls || voiceOver || CardToolbar.accessible
    Group {
      if let link = widget.link {
        Button { open(link) } label: { content }
          .buttonStyle(.plain)
          .help("Open build on GitHub")
      } else {
        content
      }
    }
    .overlay(alignment: side ? .topTrailing : .topLeading) {
      if visible {
        Button(action: close) {
          Image(systemName: "xmark").font(.system(size: 12, weight: .medium))
            .frame(width: 28, height: 28).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("Close build")
        .accessibilityLabel("Close \(widget.title)")
        .padding(5)
      }
    }
    .onHover { inside in
      hide?.cancel()
      if inside {
        controls = true
      } else {
        hide = Task {
          do { try await Task.sleep(for: .milliseconds(450)) } catch { return }
          controls = false
        }
      }
    }
    .onDisappear { hide?.cancel() }
  }

  private var content: some View {
    HStack(alignment: .top, spacing: 12) {
      StateMark(state: widget.state, size: 22)
      VStack(alignment: .leading, spacing: 3) {
        HStack(alignment: .firstTextBaseline) {
          Text(widget.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
          Spacer(minLength: 8)
          TimelineView(.periodic(from: .now, by: 1)) { timeline in
            Text(widget.elapsed(now: timeline.date) ?? widget.state.words)
              .font(.system(size: 12, weight: .medium).monospacedDigit())
              .foregroundStyle(.secondary)
          }
        }
        if let subtitle = widget.subtitle {
          Text(subtitle).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
        }
        if !widget.rows.isEmpty {
          VStack(alignment: .leading, spacing: 5) {
            ForEach(Array(widget.rows.enumerated()), id: \.offset) { _, row in
              HStack(spacing: 7) {
                StateMark(state: row.state, size: 13)
                Text(row.label).font(.system(size: 12)).lineLimit(1)
                Spacer(minLength: 8)
                Text(row.detail ?? row.state.words)
                  .font(.system(size: 11, weight: .medium).monospacedDigit())
                  .foregroundStyle(row.state == .failed ? row.state.tint : .secondary)
              }
            }
          }
          .padding(.top, 8)
          .overlay(alignment: .top) {
            GeometryReader { proxy in
              let total = CGFloat(widget.rows.count)
              let passed = CGFloat(widget.rows.filter { $0.state == .passed }.count)
              Capsule().fill(.secondary.opacity(0.16))
                .overlay(alignment: .leading) {
                  Capsule().fill(widget.state.tint)
                    .frame(width: proxy.size.width * passed / max(total, 1))
                }
            }
            .frame(height: 3)
            .accessibilityLabel("Steps passed")
            .accessibilityValue("\(widget.rows.filter { $0.state == .passed }.count) of \(widget.rows.count)")
          }
          .padding(.top, 8)
        }
      }
    }
    .padding(layout == CardToolbarLayout.side.rawValue ? .trailing : .leading, 22)
    .padding(14)
    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    .shadow(color: .black.opacity(0.16), radius: 7, y: 3)
    .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
    .accessibilityElement(children: .combine)
    .accessibilityLabel("\(widget.title), build \(widget.state.words)")
  }
}
