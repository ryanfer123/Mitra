// Settings > Memory: whether Mitra learns about the user, and where it writes that down.

import AppKit
import MitraCore
import SwiftUI

struct MemoryPane: View {
  let model: SettingsModel

  var body: some View {
    Form {
      Section {
        HStack(spacing: 14) {
          Text(model.factCount == 0 ? "No saved details" :
               (model.factCount == 1 ? "1 saved detail" : "\(model.factCount) saved details"))
            .monospacedDigit()
            .help("Try “Remember that I prefer short answers.”")
          Spacer(minLength: 6)
          Button("Show in Finder", action: showFiles)
            .help("Open the local text files to review or edit saved details.")
            .accessibilityHint("Opens your local memory folder")
        }
        .padding(.vertical, 6)
      } footer: {
        Text("Mitra saves details as plain text on this Mac and may send them to your model with your questions.")
      }
      Section {
        Toggle(isOn: Bindable(model.store).learnsAboutMe) {
          Text("Learn from conversations")
          Text("When enabled, Sarvam 105B reviews each conversation for details to save.")
        }
        .help("You can always ask Mitra to remember or forget a detail.")
        // Learning always uses Sarvam 105B, whatever model answers.
        if model.store.learnsAboutMe { MissingKeyNotice(model: model, service: .sarvam, who: "Learning") }
      } footer: {
        Text("Turning this off keeps saved details. Ask Mitra to forget them or edit the files.")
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
