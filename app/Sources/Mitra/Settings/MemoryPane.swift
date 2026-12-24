// Settings > Memory: whether Mitra learns about the user, and where it writes that down.

import AppKit
import MitraCore
import SwiftUI

struct MemoryPane: View {
  let model: SettingsModel

  var body: some View {
    Form {
      Section {
        Toggle(isOn: Bindable(model.store).learnsAboutMe) {
          Text("Learn about me as we talk")
          Text("After a conversation, Mitra writes down what matters, and corrects it when things change.")
        }
        // Learning always uses Sarvam 105B, whatever model answers.
        if model.store.learnsAboutMe { MissingKeyNotice(model: model, service: .sarvam, who: "Learning") }
      } footer: {
        Text("Sarvam 105B decides what to keep, so your words also go to Sarvam. Passwords, keys and card numbers are never saved.")
      }
      Section {
        LabeledContent {
          Button("Show in Finder", action: showFiles)
        } label: {
          Text("What Mitra knows")
          Text(model.factCount == 0 ? "Nothing yet" : "\(model.factCount) \(model.factCount == 1 ? "thing" : "things") about you and your work")
            .monospacedDigit()
        }
      } footer: {
        Text("Kept as plain text on this Mac, and read before every answer. You can change or delete any line.")
      }
    }
  }

  /// Opens the memory folder with its files selected, making it first if the helper hasn't yet.
  private func showFiles() {
    let folder = MemoryFiles.folder
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    let files = MemoryFiles.names.map { folder.appending(path: $0) }.filter { FileManager.default.fileExists(atPath: $0.path) }
    if files.isEmpty {
      NSWorkspace.shared.open(folder)
    } else {
      NSWorkspace.shared.activateFileViewerSelecting(files)
    }
  }
}
