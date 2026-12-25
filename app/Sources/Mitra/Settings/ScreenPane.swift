// Settings > Screen: whether Mitra may look, and the apps it never sees.

import AppKit
import SwiftUI

struct ScreenPane: View {
  let model: SettingsModel
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    let store = model.store
    Form {
      Section {
        LabeledContent {
          if !model.permissions.screenRecording {
            Button("Open System Settings") { model.permissions.openScreenRecording() }
          }
        } label: {
          Label(model.permissions.screenRecording ? "Display access allowed" : "Choose a window each time",
                systemImage: model.permissions.screenRecording ? "display" : "macwindow")
        }
        Label("Try “Point to Settings” or “Explain my screen”.", systemImage: "text.viewfinder")
          .foregroundStyle(.secondary)
      } header: {
        Text("On-device text recognition")
      } footer: {
        Text("Use More → Explain a window to share one window. Reading the full display requires Screen Recording permission.")
      }
      Section {
        if model.chosenModel.service == .sarvam {
          Label("Mitra never sends screenshots to Sarvam", systemImage: "lock.shield")
        } else {
          Toggle("Share screenshots with " + model.chosenModel.service.name, isOn: Bindable(model.store).sharesScreen)
          if store.canShareScreen && !model.permissions.screenRecording {
            Text("Allow Screen Recording in System Settings, then reopen Mitra.")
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
