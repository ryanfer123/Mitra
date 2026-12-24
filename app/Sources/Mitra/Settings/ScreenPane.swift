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
        Toggle("Let Mitra see my screen", isOn: Bindable(model.store).sharesScreen)
          .disabled(model.chosenModel.service == .sarvam)
        if store.canShareScreen && !model.permissions.screenRecording {
          LabeledContent {
            Button("Open System Settings") { model.permissions.openScreenRecording() }
          } label: {
            Label {
              Text("macOS doesn't allow it yet")
              Text("Switch on Mitra under Screen Recording, then reopen it.").font(.callout).foregroundStyle(.secondary)
            } icon: {
              Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            }
          }
        }
      } footer: {
        Text(
          model.chosenModel.service == .sarvam ? "Sarvam receives no screenshots. Ask “Explain my screen” or “Point to Settings” for local text recognition on the display under your pointer. These commands use Screen Recording permission and respect the exclusions below." : "Mitra looks only while you hold the keys, and after each step when it guides you through something. The pictures go to \(model.chosenModel.service.name) with your question and aren't saved on this Mac."
        )
      }
      Section {
        ForEach(store.blockedApps) { app in
          BlockedAppRow(app: app) { store.unblock(app) }
        }
        Button("Add App…", systemImage: "plus", action: addApps).buttonStyle(.borderless)
      } header: {
        Text("Never show these apps")
      } footer: {
        Text("Their windows are left out of every picture.")
      }
      .disabled(!store.sharesScreen && model.chosenModel.service != .sarvam)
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

  /// The real icon when macOS can find the app, otherwise a dashed placeholder.
  @ViewBuilder private var icon: some View {
    if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.id) {
      Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable()
    } else {
      Image(systemName: "app.dashed").foregroundStyle(.tertiary)
    }
  }
}
