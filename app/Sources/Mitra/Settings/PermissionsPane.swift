import AppKit
import MitraCore
import SwiftUI

struct PermissionsPane: View {
  let model: SettingsModel

  var body: some View {
    Form {
      Section("macOS access") {
        HStack {
          Text("Accessibility")
          Spacer()
          if model.permissions.accessibility { Text("Allowed").foregroundStyle(.secondary) }
          else { Button("Open Accessibility",action:model.permissions.openAccessibility) }
        }
        if !model.permissions.accessibility {
          Text("Already enabled? Remove the old entry in Accessibility, add this copy, then reopen Mitra.")
            .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
          Button("Show this copy of Mitra in Finder") {
            NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
          }.buttonStyle(.link)
        }
        HStack {
          Text("Microphone")
          Spacer()
          if model.permissions.microphone { Text("Allowed").foregroundStyle(.secondary) }
          else { Button("Allow microphone",action:model.permissions.allowMicrophone) }
        }
        Button {
          model.pane = .screen
        } label: {
          HStack {
            Text("Screen access and hidden apps")
            Spacer()
            Image(systemName:"chevron.right").font(.callout).foregroundStyle(.secondary)
          }.contentShape(Rectangle())
        }.buttonStyle(.plain)
      }
    }
  }
}
