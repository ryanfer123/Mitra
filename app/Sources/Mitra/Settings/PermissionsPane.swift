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
