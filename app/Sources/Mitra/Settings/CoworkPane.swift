import MitraCore
import SwiftUI

struct CoworkPane: View {
  let model: SettingsModel
  @State private var pendingFull = false

  var body: some View {
    Form {
      Section {
        ForEach(MacApproval.allCases, id: \.self) { level in
          let selected = level == model.store.macApproval
          Button {
            pendingFull = level == .full && !selected
            if !pendingFull { model.store.macApproval = level }
          } label: {
            HStack(spacing:12) {
              Image(systemName:selected ? "largecircle.fill.circle" : "circle")
                .font(.system(size:16)).foregroundStyle(selected ? Color.settingsAccent : .secondary)
                .accessibilityHidden(true)
              VStack(alignment:.leading,spacing:3) {
                Text(level.title).fontWeight(.medium)
                Text(description(level)).foregroundStyle(.secondary).font(.callout)
                  .fixedSize(horizontal:false,vertical:true)
              }
              Spacer(minLength:0)
            }.padding(.vertical,5).contentShape(Rectangle())
          }
          .buttonStyle(.plain)
          .accessibilityAddTraits(selected ? .isSelected : [])
        }
        if pendingFull {
          VStack(alignment:.leading,spacing:10) {
            Text("Mitra can change app content without asking again. Each Mac task shares your request and control labels with Sarvam.")
              .fixedSize(horizontal:false,vertical:true)
            HStack {
              Spacer()
              Button("Cancel") { pendingFull = false }
              Button("Enable full access") {
                pendingFull = false
                model.store.macApproval = .full
              }.buttonStyle(.borderedProminent)
            }
          }.padding(.vertical,5)
        }
      } header: {
        Text("Mac controls")
      } footer: {
        Text("Press Esc to stop. Unrecognized controls still need approval. Hidden apps stay excluded.")
      }
      Section {
        Toggle("Recognize text and icons", isOn: Bindable(model.store).coworkWindowRecognition)
        if model.store.coworkWindowRecognition {
          if !model.permissions.accessibility {
            Button("Open Accessibility settings", action:model.permissions.openAccessibility)
          }
          if model.permissions.localScreenAllowed {
            Label("Screen access available",systemImage:"checkmark.circle").foregroundStyle(.secondary)
          } else if model.permissions.screenCheck == .denied {
            Button("Open Screen Recording settings", action:model.permissions.openScreenRecording)
          } else {
            Button(model.permissions.checkingScreen ? "Checking…" : "Check screen access") {
              Task { await model.permissions.checkScreenAccess() }
            }.disabled(model.permissions.checkingScreen)
          }
        }
      } footer: {
        Text("Mitra rechecks the approved window as controls move. Sarvam gets status updates such as “icon found” or “search field populated”. Screenshots and field contents stay on this Mac.")
      }
      Section {
        Button {
          model.left(model.pane)
          model.pane = .permissions
        } label: {
          HStack {
            Text("Mac permissions")
            Spacer()
            Image(systemName: "chevron.right").foregroundStyle(.secondary)
          }.contentShape(Rectangle())
        }.buttonStyle(.plain)
      }
    }
  }

  private func description(_ level: MacApproval) -> String {
    switch level {
    case .ask: "Review actions before Mitra runs them."
    case .assisted: "Open named apps and navigate views. Ask before making changes."
    case .full: "Also type in empty fields and use supported controls automatically."
    }
  }
}
