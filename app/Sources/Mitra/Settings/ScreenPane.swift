// Settings > Screen: whether Mitra may look, and the apps it never sees.

import AppKit
import SwiftUI

struct ScreenPane: View {
  let model: SettingsModel
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var checkTask: Task<Void, Never>?

  private var accessLabel: String {
    if model.permissions.checkingScreen { return "Checking display access…" }
    switch model.permissions.screenCheck {
    case .allowed: return "Display access verified"
    case .denied: return "macOS denied display access"
    case .unavailable: return "Display check unavailable"
    case nil: return model.permissions.screenRecording ? "Display access allowed" : "Check display access"
    }
  }

  private var accessHelp: String {
    switch model.permissions.screenCheck {
    case .allowed: "macOS listed a display. The check took no screenshot."
    case .denied: "If Mitra is already enabled in Screen & System Audio Recording, remove the old entry and add this copy again."
    case .unavailable: "macOS couldn’t list a display. Try again or use More → Explain a window."
    case nil: "Check Access asks macOS for available displays without taking a screenshot. For one window, use More → Explain a window."
    }
  }

  var body: some View {
    let store = model.store
    Form {
      Section {
        HStack {
          Label(accessLabel, systemImage: model.permissions.screenCheck == .denied ? "exclamationmark.triangle" : "display")
            .fixedSize(horizontal: false, vertical: true)
          Spacer()
          if model.permissions.checkingScreen {
            ProgressView().controlSize(.small)
          } else {
            Button("Check Access") {
              checkTask = Task { await model.permissions.checkScreenAccess() }
            }
            .fixedSize()
          }
          if model.permissions.screenCheck == .denied ||
              (!model.permissions.screenRecording && model.permissions.screenCheck != .allowed) {
            Button("System Settings…") { model.permissions.openScreenRecording() }.fixedSize()
          }
        }
        Label("Try “Point to Settings” or “Explain my screen”.", systemImage: "text.viewfinder")
          .foregroundStyle(.secondary)
      } header: {
        Text("On-device text recognition")
      } footer: {
        Text(accessHelp).fixedSize(horizontal: false, vertical: true)
        if model.permissions.screenCheck == .denied {
          Button("Show this copy of Mitra in Finder") {
            NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
          }.buttonStyle(.link)
        }
      }
      Section {
        if model.chosenModel.service == .sarvam {
          Label("Mitra never sends screenshots to Sarvam", systemImage: "lock.shield")
        } else {
          Toggle("Share screenshots with " + model.chosenModel.service.name, isOn: Bindable(model.store).sharesScreen)
          if store.canShareScreen && !model.permissions.screenRecording {
            Text("Automatic sharing is paused until macOS confirms screen access.")
              .font(.callout).foregroundStyle(.secondary)
          }
        }
      } header: {
        Text("Model access")
      } footer: {
        if model.chosenModel.service == .sarvam {
          Text("Voice requests can still send audio to Sarvam for transcription.")
        } else {
          Text("When enabled, Mitra sends screenshots with your spoken question and after each guided step. It does not save these screenshots.")
        }
      }
      Section {
        ForEach(store.blockedApps) { app in
          BlockedAppRow(app: app) { store.unblock(app) }
        }
        if store.blockedApps.isEmpty {
          Text("No apps excluded").foregroundStyle(.secondary)
        }
        Button("Add App…", systemImage: "plus", action: addApps).buttonStyle(.borderless)
      } header: {
        Text("Excluded apps")
      } footer: {
        Text("Mitra excludes these apps from screen questions and the window picker.")
      }
    }
    .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: store.blockedApps)
    .animation(reduceMotion ? nil : .smooth(duration: 0.25), value: store.sharesScreen)
    .onDisappear {
      checkTask?.cancel()
      model.permissions.clearScreenCheck()
    }
  }

  /// Lets the user pick one or more apps, starting in /Applications.
  private func addApps() {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.application]
    panel.allowsMultipleSelection = true
    panel.directoryURL = URL(fileURLWithPath: "/Applications")
    panel.prompt = "Add"
    guard panel.runModal() == .OK else { return }
    // An app without a bundle ID can't be matched later, so it is skipped.
    model.store.block(
      panel.urls.compactMap { url in
        guard let bundle = Bundle(url: url), let id = bundle.bundleIdentifier else { return nil }
        let name =
          bundle.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
          ?? bundle.object(forInfoDictionaryKey: "CFBundleName") as? String
          ?? url.deletingPathExtension().lastPathComponent
        return BlockedApp(id: id, name: name)
      })
  }
}

/// One line of the blocked list: the app's icon (if it is installed here), its name, and a remove button.
private struct BlockedAppRow: View {
  let app: BlockedApp
  let onRemove: () -> Void

  var body: some View {
    HStack(spacing: 8) {
      icon.frame(width: 20, height: 20)
      Text(app.name)
      Spacer()
      Button("Remove \(app.name)", systemImage: "minus.circle", action: onRemove)
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .foregroundStyle(.secondary)
    }
  }

  /// The real icon when macOS can find the app, otherwise a plain window symbol.
  @ViewBuilder private var icon: some View {
    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.id) {
      Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable()
    } else {
      Image(systemName: "macwindow").foregroundStyle(.secondary)
    }
  }
}
