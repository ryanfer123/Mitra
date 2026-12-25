// The pieces that more than one Settings pane uses.

import AppKit
import MitraCore
import SwiftUI

extension Color {
  static let settingsAccent = Color(nsColor: NSColor(name: nil) { appearance in
    appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
      ? NSColor(srgbRed: 0.66, green: 0.74, blue: 1, alpha: 1)
      : NSColor(srgbRed: 0.19, green: 0.26, blue: 0.68, alpha: 1)
  })
}

/// The top of the window: whether Mitra is ready, or else the one thing to do next.
struct StatusCard: View {
  let model: SettingsModel
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    let step = model.nextStep
    HStack(spacing: 14) {
      Image(systemName: symbol(step))
        .font(.system(size: 21, weight: .medium))
        .foregroundStyle(Color.settingsAccent)
        .frame(width: 28)
        .accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 4) {
        Text(title(step)).font(.title3.weight(.semibold))
        Text(detail(step)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      }
      .id(step)
      .transition(.opacity)
      Spacer(minLength: 8)
      action(step)
    }
    .padding(.vertical, 6)
    .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: step)
  }

  private func symbol(_ step: SetupStep) -> String {
    switch step {
    case .addKey: "key"
    case .fixKey: "exclamationmark.triangle"
    case .allowMicrophone: "mic"
    case .allowAccessibility: "accessibility"
    case .ready: "checkmark.circle"
    }
  }

  private func title(_ step: SetupStep) -> String {
    switch step {
    case .addKey(let service): "Add your \(service.name) key"
    case .fixKey(let service): "\(service.name) didn't accept your key"
    case .allowMicrophone: "Allow the microphone"
    case .allowAccessibility: "Optional Accessibility access"
    case .ready: "Ready for voice questions"
    }
  }

  private func detail(_ step: SetupStep) -> String {
    switch step {
    case .addKey(.sarvam): "Sarvam recognizes your speech, translates text and helps Mitra plan visual answers."
    case .addKey(let service): "\(model.chosenModel.label) answers through your own \(service.name) account."
    case .fixKey: "Check the key or replace it with a new one."
    case .allowMicrophone: "Use your microphone for dictation and hold to talk."
    case .allowAccessibility: "Hold to talk already works. Allow Mac actions and cancel with Esc or another shortcut in any app."
    case .ready: "Hold Control and Option while you speak. Release to send."
    }
  }

  /// On the Accounts pane the key's box is already in view, so there is nothing to press.
  @ViewBuilder private func action(_ step: SetupStep) -> some View {
    switch step {
    case .addKey(let service): if model.pane != .accounts { Button("Add Key…") { model.addKey(service) } }
    case .fixKey(let service): if model.pane != .accounts { Button("Change Key…") { model.addKey(service) } }
    case .allowMicrophone: Button("Allow…") { model.permissions.allowMicrophone() }
    case .allowAccessibility: Button("Open System Settings") { model.permissions.openAccessibility() }
    case .ready: EmptyView()
    }
  }
}

/// "Claude Opus 5.5 needs an Anthropic key", with the way to add one. It shows under a choice that
/// won't work yet, and only there.
struct MissingKeyNotice: View {
  let model: SettingsModel
  let service: KeyService
  let who: String

  var body: some View {
    if model.isMissing(service) {
      HStack {
        Label {
          Text("\(who) needs \(service.article) \(service.name) key.")
        } icon: {
          Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
        }
        Spacer()
        Button("Add Key…") { model.addKey(service) }
      }
    }
  }
}

extension KeyService {
  var name: String {
    switch self {
    case .sarvam: "Sarvam"
    case .openai: "OpenAI"
    case .anthropic: "Anthropic"
    case .brave: "Brave Search"
    case .fish: "Fish Audio"
    }
  }

  var article: String { self == .openai || self == .anthropic ? "an" : "a" }

  /// What Mitra does with it.
  var purpose: String {
    switch self {
    case .sarvam: "Speech, translation and visual guidance"
    case .openai: "GPT models"
    case .anthropic: "Claude models"
    case .brave: "Searches the web, news and videos"
    case .fish: "The voice Ethan"
    }
  }

  /// Where the user makes a key. The same pages as in .env.example.
  var keyPage: URL {
    switch self {
    case .sarvam: URL(string: "https://dashboard.sarvam.ai")!
    case .openai: URL(string: "https://platform.openai.com/api-keys")!
    case .anthropic: URL(string: "https://platform.claude.com/settings/keys")!
    case .brave: URL(string: "https://api-dashboard.search.brave.com")!
    case .fish: URL(string: "https://fish.audio")!
    }
  }
}
