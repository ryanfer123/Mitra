// Settings > Accounts: the API keys, each with a mark that says whether it works, and Gmail.
//
//   Sarvam                                    ✓  ⋯      saved: change or remove it from the menu
//   Hears you, and speaks
//   ─────────────────────────────────────────────
//   OpenAI                                              open: paste, and it is checked and saved
//   [ Paste your key            ] [Cancel] [Save]
//   Get a key from OpenAI ↗

import MitraCore
import SwiftUI

struct AccountsPane: View {
  let model: SettingsModel
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    Form {
      if model.isSettingUp || model.nextStep != .ready {
        Section { StatusCard(model: model) }
      }
      Section {
        Button {
          model.left(.accounts)
          model.pane = .cloud
        } label: {
          HStack {
            Text("Mitra Cloud")
            Spacer()
            Image(systemName: "chevron.right").font(.callout).foregroundStyle(.secondary)
          }.contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityHint("Opens Cloud settings")
      }
      Section {
        ForEach(model.neededKeys, id: \.self) { KeyRow(service: $0, model: model) }
      } header: {
        Text("API keys")
      }
      .help("Keys are saved in Keychain on this Mac.")
      Section("Optional") {
        ForEach(model.optionalKeys, id: \.self) { KeyRow(service: $0, model: model) }
      }
      Section {
        LabeledContent {
          if model.gmailConnected {
            Button("Disconnect") { model.signOutOfGmail() }
          } else {
            Text("Not connected")
          }
        } label: {
          Text("Gmail")
        }
      }.help(model.gmailConnected ? "Mitra can read mail and write drafts when asked." : "Ask Mitra about your mail to connect Gmail.")
    }
    .animation(reduceMotion ? nil : .smooth(duration: 0.28), value: model.editing)
    .animation(reduceMotion ? nil : .smooth(duration: 0.28), value: model.keys.results)
  }
}

private struct KeyRow: View {
  let service: KeyService
  let model: SettingsModel
  @State private var isRemoving = false
  @State private var problem: String?

  private var isOpen: Bool { model.editing == service }
  private var saved: String? { model.store.keys[service] }

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        VStack(alignment: .leading, spacing: 2) {
          Text(service.name).fontWeight(.medium)
            .help(service.purpose)
        }
        Spacer()
        if !isOpen { state }
      }
      if isOpen { KeyBox(service: service, model: model).transition(.opacity) }
      if let problem { Text(problem).font(.callout).foregroundStyle(.orange) }
    }
    .confirmationDialog("Remove your \(service.name) key?", isPresented: $isRemoving) {
      Button("Remove Key", role: .destructive) {
        problem = model.keys.remove(service) ? nil : "macOS couldn't change the Keychain. Try again."
      }
    } message: {
      Text("Mitra forgets it. The key itself keeps working until you delete it at \(service.name).")
    }
  }

  @ViewBuilder private var state: some View {
    let result = model.keys.results[service]
    if result == .missing {
      Button("Add Key…") { model.editing = service }.accessibilityLabel("Add \(service.name) key")
    } else {
      HStack(spacing: 8) {
        if result != .refused && model.keys.isFromEnvFile(service) {
          Text("From your .env file").foregroundStyle(.secondary)
        }
        mark(result)
        if result == .refused { Button("Change Key…") { model.editing = service } }
        Menu {
          if result != .refused { Button("Change Key…") { model.editing = service } }
          if saved != nil { Button("Remove Key…", role: .destructive) { isRemoving = true } }
          Divider()
          Link("Open \(service.name)", destination: service.keyPage)
        } label: {
          Image(systemName: "ellipsis")
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .menuIndicator(.hidden)
        .fixedSize()
        .accessibilityLabel("More for \(service.name)")
      }
    }
  }

  /// Works, not accepted, or not known. A new look at a key that worked doesn't blink.
  @ViewBuilder private func mark(_ result: KeyResult?) -> some View {
    switch result {
    case .works:
      Label("Verified", systemImage: "checkmark.circle").labelStyle(MarkStyle(color: .green))
    case .refused:
      Label("Not accepted", systemImage: "exclamationmark.triangle.fill").labelStyle(MarkStyle(color: .orange))
    case .unsure:
      Label("Couldn't check", systemImage: "questionmark.circle").labelStyle(MarkStyle(color: .secondary))
        .help("\(service.name) didn't give a clear answer. Mitra uses the key all the same.")
    case .missing, nil:
      if model.keys.checking.contains(service) { ProgressView().controlSize(.small).accessibilityLabel("Checking") }
    }
  }
}

/// A coloured symbol and quiet words.
private struct MarkStyle: LabelStyle {
  let color: Color

  func makeBody(configuration: Configuration) -> some View {
    HStack(spacing: 4) {
      configuration.icon.foregroundStyle(color)
      configuration.title.foregroundStyle(.secondary)
    }
  }
}

/// Where a key is pasted. A pasted key is checked at once; a typed one when the user presses Return.
private struct KeyBox: View {
  let service: KeyService
  let model: SettingsModel
  @State private var text = ""
  @State private var problem: String?
  @State private var isChecking = false
  @FocusState private var isFocused: Bool

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        SecureField("\(service.name) key", text: $text, prompt: Text("Paste your key"))
          .labelsHidden()
          .textFieldStyle(.roundedBorder)
          .focused($isFocused)
          .disabled(isChecking)
          .onSubmit(submit)
          .onChange(of: text) { old, new in
            if !new.isEmpty { problem = nil }
            if looksPasted(from: old, to: new) { submit() }
          }
        // The first keys have nothing to go back to.
        if !model.isSettingUp { Button("Cancel") { model.editing = nil }.keyboardShortcut(.cancelAction) }
        Button(action: submit) {
          Text("Save").opacity(isChecking ? 0 : 1).overlay {
            if isChecking { ProgressView().controlSize(.small) }
          }
        }
        .buttonStyle(.borderedProminent)
        .disabled(isChecking || cleanKey(text) == nil)
        .accessibilityLabel(isChecking ? "Checking" : "Save")
      }
      HStack(spacing: 4) {
        if let problem {
          Text(problem).foregroundStyle(.orange)
        } else if isChecking {
          Text("Checking…").foregroundStyle(.secondary)
        }
        if !isChecking {
          Link("Get a key from \(service.name)", destination: service.keyPage)
          if service == .sarvam && model.store.keys.sarvam == nil {
            Spacer()
            Button("Import from .env…", action: importSarvam)
              .buttonStyle(.link)
              .help("Save the Sarvam key from a local file to this Mac’s Keychain.")
          }
        }
      }
      .font(.callout)
    }
    .onAppear { isFocused = true }
  }

  private func importSarvam() {
    let picker = NSOpenPanel()
    picker.title = "Choose your Sarvam .env file"
    picker.prompt = "Import key"
    picker.showsHiddenFiles = true
    picker.allowsMultipleSelection = false
    picker.canChooseDirectories = false
    guard picker.runModal() == .OK, let url = picker.url else { return }
    guard let attrs = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
      attrs.isRegularFile == true, let size = attrs.fileSize, size <= 131072,
      let source = try? String(contentsOf: url, encoding: .utf8), let key = sarvamValue(in: source)
    else {
      problem = "Choose a file with one SARVAM_API_KEY entry."
      return
    }
    save(key)
  }

  private func submit() {
    guard let key = cleanKey(text) else { return }
    save(key)
  }

  private func save(_ key: String) {
    guard !isChecking else { return }
    isChecking = true
    problem = nil
    Task {
      let result = await model.keys.submit(key, for: service)
      isChecking = false
      switch result {
      case .works, .unsure:
        text = ""
        model.keyAccepted(service)
      case .refused:
        problem = "\(service.name) doesn't know this key. Is all of it here?"
        isFocused = true
      case .missing:
        problem = "macOS couldn't save the key. Try again."
      }
    }
  }
}
