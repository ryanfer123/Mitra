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
          Image(systemName: model.factCount == 0 ? "book.closed" : "book.pages")
            .font(.system(size: 22, weight: .medium))
            .foregroundStyle(.tint)
            .frame(width: 48, height: 48)
            .background(Color.accentColor.opacity(0.12), in: Circle())
            .accessibilityHidden(true)
          VStack(alignment: .leading, spacing: 4) {
            Text(model.factCount == 0 ? "No saved details yet" :
                 (model.factCount == 1 ? "1 saved detail" : "\(model.factCount) saved details"))
              .font(.title3.weight(.semibold)).monospacedDigit()
            Text(model.factCount == 0 ? "Try “Remember that I prefer short answers.”" :
                 "Review or edit your preferences and project notes.")
              .foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
          }
          .accessibilityElement(children: .combine)
          Spacer(minLength: 6)
          Button("Show in Finder", action: showFiles)
            .accessibilityHint("Opens your local memory folder")
        }
        .padding(.vertical, 6)
      } footer: {
        Text("Mitra stores these details as plain text on this Mac. It can include them in questions sent to your selected model.")
      }
      Section {
        Toggle(isOn: Bindable(model.store).learnsAboutMe) {
          Text("Learn from conversations")
          Text(model.store.learnsAboutMe
               ? "After each conversation, Sarvam 105B reviews your words for useful details to save."
               : "Automatic learning is off. You can still ask Mitra to remember or forget a detail.")
        }
        // Learning always uses Sarvam 105B, whatever model answers.
        if model.store.learnsAboutMe { MissingKeyNotice(model: model, service: .sarvam, who: "Learning") }
      } header: {
        Text("Automatic learning")
      } footer: {
        Text("Turning this off keeps existing details. To remove one, ask Mitra to forget it or delete its line in the file.")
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
