// The small cards that hang under the notch when Mitra acts on the Mac:
//
//   ╭──────────────────────────────────────╮
//   │ Quit Docker?                         │   approval: made by code from the action's own values.
//   │ Work that isn't saved may be lost.   │   Only a mouse click counts, never a spoken yes or a
//   │                   [Cancel]  [ Quit ] │   key, and the button wakes up after 0.6 s so a click
//   ╰──────────────────────────────────────╯   already on its way can't press it.
//
//   ╭──────────────────────────────────────╮
//   │ Text ready to copy                  ✕  │   copy: when there was no text box to type into.
//   │ ┌──────────────────────────────────┐ │
//   │ │ Running 10 minutes late, sorry!  │ │
//   │ └──────────────────────────────────┘ │
//   │                            [ Copy ]  │
//   ╰──────────────────────────────────────╯
//
// One card at a time. They never take the keyboard from the app in front. An approval card leaves
// after a click, Esc, or 2 minutes; holding the keys to talk does not remove it.

import AppKit
import MitraCore
import Observation
import SwiftUI

@MainActor
final class ActionCards {
  /// Something waits for the user's click (or shows text to copy), so another card must wait. A
  /// "done, with Undo" card never blocks: it simply makes room.
  var isBusy: Bool { isShowing && !showingDone }
  var isShowing: Bool { panel != nil || review != nil }
  private(set) var review: MacTaskView? { didSet { onChanged() } }

  private var showingDone = false

  /// A card appeared or went. The notch's own cards hang at the same place, so they make room.
  var onChanged: @MainActor () -> Void = {}

  private var panel: CardPanel? {
    didSet { if (oldValue == nil) != (panel == nil) { onChanged() } }
  }
  /// Counts the cards shown, so a card's own delayed close never closes a newer card.
  private var shownCount = 0
  private var decide: (@MainActor (Bool?) -> Void)?
  private var expiry: Task<Void, Never>?

  /// Ask for a click. `then` gets true for the button, false for Cancel or Esc, nil when nobody clicked
  /// in 2 minutes.
  func ask(_ ask: Ask, inNotch: Bool = false, then: @escaping @MainActor (Bool?) -> Void) {
    close(answer: false)
    let model = CardModel()
    decide = then
    let mine = shownCount + 1
    let finish: @MainActor (Bool) -> Void = { [weak self] yes in
      guard !yes || model.armed else { return }
      self?.close(answer: yes, onlyCard: mine)
    }
    if inNotch, ask.code == nil, ask.warning == nil {
      shownCount = mine
      review = MacTaskView(title:ask.title,detail:ask.details,button:ask.button,
        stop:{ finish(false) }, approve:{ finish(true) }, enabled:{ model.armed })
      Task { @MainActor in
        try? await Task.sleep(for:.milliseconds(600))
        model.armed = true
      }
    } else {
      show(ApprovalCard(ask:ask,model:model,answer:finish),model:model)
    }
    expiry = Task { [weak self] in
      try? await Task.sleep(for: .seconds(120))
      if !Task.isCancelled { self?.close(answer: nil) }
    }
  }

  /// Show text with a Copy button, for when there was no text box to type into.
  func showCopy(_ text: String) {
    close(answer: false)
    let model = CardModel()
    let mine = shownCount + 1
    show(CopyCard(text: text, model: model) { [weak self] in self?.close(answer: nil, onlyCard: mine) }, model: model)
    expiry = Task { [weak self] in
      try? await Task.sleep(for: .seconds(120))
      if !Task.isCancelled { self?.close(answer: nil) }
    }
  }

  /// "Reminder: Call mum, Sat 20 Dec, 18:00  [Undo]" for 8 seconds, so a misheard time is easy to fix.
  /// Gives false, and shows nothing, while another card waits for a click: that card must stay.
  @discardableResult
  func showDone(_ text: String, undo: @escaping @MainActor () -> Bool) -> Bool {
    guard !isBusy else { return false }
    close(answer: false)
    let model = CardModel()
    showingDone = true
    let mine = shownCount + 1
    show(DoneCard(text: text, model: model) { [weak self] in
      if undo() { model.undone = true }
      Task {
        try? await Task.sleep(for: .seconds(1.2))
        self?.close(answer: nil, onlyCard: mine)
      }
    }, model: model)
    expiry = Task { [weak self] in
      try? await Task.sleep(for: .seconds(8))
      if !Task.isCancelled { self?.close(answer: nil) }
    }
    return true
  }

  /// Esc, or the helper restarted: an approval counts as cancelled, and nothing runs.
  func dismiss() { close(answer: false) }

  private func show(_ card: some View, model: CardModel) {
    let panel = CardPanel(AnyView(Appearing(model: model, content: card)), model: model)
    self.panel = panel
    shownCount += 1
    panel.present()
    // The button wakes up a moment after the card appears.
    Task {
      try? await Task.sleep(for: .milliseconds(600))
      model.armed = true
    }
  }

  /// With `onlyCard`, closes only if that card is still the one showing.
  private func close(answer: Bool?, onlyCard: Int? = nil) {
    if let onlyCard, onlyCard != shownCount || !isShowing { return }
    showingDone = false
    expiry?.cancel()
    expiry = nil
    let waiting = decide
    decide = nil
    if review != nil { review = nil }
    panel?.vanish()
    panel = nil
    waiting?(answer)
  }
}

@MainActor @Observable
private final class CardModel {
  /// The card is on screen. Fades and drops in when this turns true, and out when it turns false.
  var shown = false
  var armed = false
  var copied = false
  var undone = false
}

/// Fades in and settles 8 points down, the way the notch's own panels arrive. Only fades with Reduce Motion.
private struct Appearing<Content: View>: View {
  let model: CardModel
  let content: Content
  @Environment(\.accessibilityReduceMotion) private var calm

  var body: some View {
    content
      .opacity(model.shown ? 1 : 0)
      .offset(y: model.shown || calm ? 0 : -8)
      .animation(.spring(response: 0.32, dampingFraction: 0.86), value: model.shown)
  }
}

@MainActor
private final class CardPanel: NSPanel {
  private let hosting: NSHostingView<AnyView>
  private let model: CardModel

  init(_ view: AnyView, model: CardModel) {
    hosting = NSHostingView(rootView: view)
    self.model = model
    super.init(
      contentRect: CGRect(x: 0, y: 0, width: 380, height: 160), styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 1)
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    isOpaque = false
    backgroundColor = .clear
    hasShadow = false
    hidesOnDeactivate = false
    isReleasedWhenClosed = false
    becomesKeyOnlyIfNeeded = true
    animationBehavior = .none
    title = "Mitra"
    contentView = hosting
  }

  // So a selection in the copy card works once clicked. It never becomes key by itself.
  override var canBecomeKey: Bool { true }
  override var canBecomeMain: Bool { false }
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

  /// Hangs just under the notch of the screen the mouse is on.
  func present() {
    hosting.layoutSubtreeIfNeeded()
    let size = hosting.fittingSize
    guard
      let screen = NSScreen.screens.first(where: { NSMouseInRect(NSEvent.mouseLocation, $0.frame, false) }) ?? NSScreen.main
    else { return }
    let top = screen.frame.maxY - max(screen.safeAreaInsets.top, 24) - 4
    setFrame(CGRect(x: screen.frame.midX - size.width / 2, y: top - size.height, width: size.width, height: size.height), display: true)
    orderFrontRegardless()
    Task { @MainActor [model] in model.shown = true }
  }

  func vanish() {
    model.shown = false
    // Held strongly until it is off screen: nothing else keeps it alive once the cards let go, and
    // it may be inside its own button's click right now.
    Task { @MainActor in
      try? await Task.sleep(for: .milliseconds(220))
      self.orderOut(nil)
    }
  }
}

// Approval, copy and undo

private struct ApprovalCard: View {
  let ask: Ask
  let model: CardModel
  let answer: @MainActor (Bool) -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(ask.title)
        .font(.system(size: 18, weight: .semibold))
        .foregroundStyle(.white)
        .fixedSize(horizontal: false, vertical: true)
      if let details = ask.details {
        ScrollView {
          Text(details)
            .font(.system(size: 13)).lineSpacing(2)
            .foregroundStyle(.white.opacity(0.80))
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .fixedSize(horizontal: false, vertical: true)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxHeight: ask.code == nil ? 245 : 104)
        .fixedSize(horizontal: false, vertical: true)
      }
      // The red line comes before the code, so it is seen even when the code is long.
      if let warning = ask.warning {
        Label(warning, systemImage: "exclamationmark.triangle.fill")
          .font(.system(size: 12, weight: .semibold))
          .foregroundStyle(Color(red: 1, green: 0.55, blue: 0.5))
          .padding(.top, 2)
      }
      if let code = ask.code {
        // Everything that will run is on the card: up to about 24 lines at once, the rest a scroll
        // away, and the card says so.
        ScrollView {
          Text(code)
            .font(.system(size: 12, design: .monospaced))
            .foregroundStyle(.white.opacity(0.9))
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
        }
        .frame(maxHeight: 380)
        .fixedSize(horizontal: false, vertical: true)
        .background(.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .padding(.top, 4)
        let lines = code.split(separator: "\n", omittingEmptySubsequences: false).count
        if lines > 24 || code.count > 2400 {
          Text("\(lines) lines. Scroll to read all of it before you click.")
            .font(.system(size: 11))
            .foregroundStyle(.white.opacity(0.5))
        }
      }
      HStack(spacing: 8) {
        Spacer()
        Button("Cancel") { answer(false) }.buttonStyle(CardButton()).help("Cancel with Esc")
        Button(ask.button) { answer(true) }
          .buttonStyle(CardButton(primary: true))
          .disabled(!model.armed)
          .opacity(model.armed ? 1 : 0.5)
          .animation(.easeOut(duration: 0.2), value: model.armed)
      }
      .padding(.top, 10)
    }
    .padding(18)
    .frame(width: 420, alignment: .leading)
    .cardBackground()
    .accessibilityElement(children: .contain)
  }
}

private struct CopyCard: View {
  let text: String
  let model: CardModel
  let close: @MainActor () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Text("No text field selected").font(.system(size: 15, weight: .medium)).foregroundStyle(.white)
        Spacer()
        Button(action: close) {
          Image(systemName: "xmark").font(.system(size: 11, weight: .bold)).foregroundStyle(.white.opacity(0.6))
            .frame(width: 24, height: 24)
            .background(.white.opacity(0.1), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Close")
      }
      ScrollView {
        Text(text)
          .font(.system(size: 13))
          .foregroundStyle(.white.opacity(0.9))
          .textSelection(.enabled)
          .frame(maxWidth: .infinity, alignment: .leading)
          .padding(.vertical, 6)
      }
      .frame(maxHeight: 180)
      .fixedSize(horizontal: false, vertical: true)
      HStack {
        Spacer()
        let label = model.copied ? "Copied" : "Copy"
        Button(label) {
          let board = NSPasteboard.general
          board.clearContents()
          board.setString(text, forType: .string)
          model.copied = true
          Task {
            try? await Task.sleep(for: .seconds(1.2))
            close()
          }
        }
        .buttonStyle(CardButton(primary: true))
        .disabled(model.copied)
      }
    }
    .padding(18)
    .frame(width: 380, alignment: .leading)
    .cardBackground()
  }
}

private struct DoneCard: View {
  let text: String
  let model: CardModel
  let undo: @MainActor () -> Void

  var body: some View {
    HStack(spacing: 12) {
      Image(systemName: model.undone ? "arrow.uturn.backward.circle.fill" : "checkmark.circle.fill")
        .font(.system(size: 18))
        .foregroundStyle(model.undone ? .white.opacity(0.6) : Color(red: 0.45, green: 0.85, blue: 0.6))
        .contentTransition(.symbolEffect(.replace))
      Text(model.undone ? "Undone" : text)
        .font(.system(size: 13, weight: .medium))
        .foregroundStyle(.white)
        .lineLimit(2)
        .fixedSize(horizontal: false, vertical: true)
      Spacer(minLength: 8)
      if !model.undone {
        Button("Undo") { undo() }
          .buttonStyle(CardButton())
          .disabled(!model.armed)
      }
    }
    .padding(.horizontal, 16)
    .padding(.vertical, 12)
    .frame(width: 360, alignment: .leading)
    .cardBackground()
    .animation(.easeOut(duration: 0.2), value: model.undone)
  }
}

private struct CardButton: ButtonStyle {
  var primary = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .font(.system(size: 13, weight: .semibold))
      .foregroundStyle(primary ? .black : .white)
      .padding(.horizontal, 16)
      .padding(.vertical, 7)
      .background(primary ? AnyShapeStyle(MitraMark.accent) : AnyShapeStyle(.white.opacity(0.095)), in: RoundedRectangle(cornerRadius: 8))
      .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
      .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
  }
}

extension View {
  /// Match the launcher surface and reserve the shadow inside the window.
  fileprivate func cardBackground() -> some View {
    background(MitraMark.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
      .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(.white.opacity(0.08), lineWidth: 1))
      .shadow(color: .black.opacity(0.20), radius: 9, y: 4)
      .padding(20)  // room for the shadow inside the window
  }
}

// Exercise the same SwiftUI views as real system actions, without performing an action.
extension ActionCards {
  static func examples(_ render: (AnyView, String) -> Void) {
    let previews: [(String, AppAction)] = [
      ("meeting", .meeting(title: "Design review", from: "2027-01-14T15:00", to: "2027-01-14T15:45",
                           place: "Studio 3", task: "Print the sketches", minutesBefore: 20)),
      ("mail", .mailDraft(subject: "Friday’s review", text: "Hi Sam,\n\nCould we meet at three on Friday?",
                          recipient: "sam@example.org")),
      ("note", .note(title: "Packing list", text: "Umbrella\nTrain tickets\nPower bank")),
    ]
    for (name, action) in previews {
      guard case .success(let review) = PlannerReview.prepare(action, now: .distantPast) else { continue }
      let model = CardModel()
      model.shown = true
      model.armed = true
      render(AnyView(ApprovalCard(ask: review.approval, model: model, answer: { _ in })), "approval-" + name)
    }
    let titles = ["Project review", "Afternoon tea", "Pick up the books", "पानी पीना", "Call home",
                  "Read the next chapter", "காலை நடை", "Weekly grocery run", "Plan the weekend by train", "Meet near the station"]
    for (i, title) in titles.enumerated() {
      let model = CardModel()
      model.shown = true
      model.armed = i != 1
      model.copied = i == 2
      model.undone = i == 5
      let ask = Ask(title: i == 0 ? "Review this script?" : "Create a reminder?",
                    details: i == 8 ? String(repeating: title + " ", count: 16) : title,
                    button: i == 0 ? "Run" : "Create",
                    code: i == 0 ? "print(2 + 2)" : nil,
                    warning: i == 0 ? "Read the code before continuing." : nil)
      render(AnyView(ApprovalCard(ask: ask, model: model, answer: { _ in })), "approval-\(i)")
      render(AnyView(CopyCard(text: i == 9 ? String(repeating: title + "\n", count: 15) : title, model: model, close: {})), "copy-\(i)")
      render(AnyView(DoneCard(text: title, model: model, undo: {})), "done-\(i)")
    }
  }
}
