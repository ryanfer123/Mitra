// The pieces that more than one Settings pane uses.

import AppKit
import MitraCore
import SwiftUI

/// The top of the window: whether Mitra is ready, or else the one thing to do next.
struct StatusCard: View {
  let model: SettingsModel
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    let step = model.nextStep
    HStack(spacing: 14) {
      MitraMark(size: 28)
        .frame(width: 50, height: 50)
        .background(Color(white: 0.115), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
      VStack(alignment: .leading, spacing: 4) {
        Text(title(step)).font(.title3.weight(.semibold))
        if step == .ready {
          HStack(spacing: 5) {
            Text("Hold")
            SettingsKeyCap("⌃", "Control")
            SettingsKeyCap("⌥", "Option")
            Text("and talk.")
          }
          .foregroundStyle(.secondary)
          .accessibilityElement(children: .ignore)
          .accessibilityLabel("Hold Control and Option, and talk.")
        } else {
          Text(detail(step)).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
        }
      }
      .id(step)
      .transition(.opacity)
      Spacer(minLength: 8)
      action(step)
    }
    .padding(.vertical, 6)
    .animation(reduceMotion ? nil : .smooth(duration: 0.3), value: step)
  }

  private func title(_ step: SetupStep) -> String {
    switch step {
    case .addKey(let service): "Add your \(service.name) key"
    case .fixKey(let service): "\(service.name) didn't accept your key"
    case .allowMicrophone: "Allow the microphone"
    case .allowAccessibility: "Allow Accessibility"
    case .ready: "Mitra is ready"
    }
  }

  private func detail(_ step: SetupStep) -> String {
    switch step {
    case .addKey(.sarvam): "Sarvam recognizes your speech, translates text and helps Mitra plan visual answers."
    case .addKey(let service): "\(model.chosenModel.label) answers through your own \(service.name) account."
    case .fixKey: "It may have been switched off, or a part of it is missing."
    case .allowMicrophone: "Mitra listens only while you hold Control and Option."
    case .allowAccessibility: "So holding Control and Option works in every app."
    case .ready: ""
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

/// A key of the keyboard, drawn small, for light and dark windows.
struct SettingsKeyCap: View {
  let symbol: String
  let name: String

  init(_ symbol: String, _ name: String) {
    self.symbol = symbol
    self.name = name
  }

  var body: some View {
    HStack(spacing: 3) {
      Text(symbol)
      Text(name)
    }
    .font(.callout.weight(.medium))
    .foregroundStyle(.primary)
    .padding(.horizontal, 6)
    .padding(.vertical, 1.5)
    .background(.quaternary, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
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
