import MitraCore
import SwiftUI

private extension CoworkTask {
  var label: (name: String, symbol: String) {
    switch self {
    case .mac: ("Use my Mac", "cursorarrow.click")
    case .reminder: ("Set a reminder", "checklist")
    case .trip: ("Plan a trip", "map")
    case .visual: ("Create a visual", "cube")
    case .explain: ("Explain a topic", "text.book.closed")
    }
  }
}

struct CoworkMenu: View {
  let compose: (String) -> Void
  @AppStorage(CoworkTask.key) private var selection = CoworkTask.defaults

  var body: some View {
    ForEach(CoworkTask.enabled(in: selection), id: \.self) { task in
      Button(task.label.name + "…", systemImage: task.label.symbol) { compose(task.prompt) }
    }
  }
}

struct CoworkPane: View {
  let model: SettingsModel
  @AppStorage(CoworkTask.key) private var selection = CoworkTask.defaults

  var body: some View {
    let enabled = CoworkTask.enabled(in: selection)
    Form {
      Section("Show in Cowork") {
        ForEach(CoworkTask.allCases, id: \.self) { task in
          let last = enabled == [task]
          Toggle(isOn: Binding(get: { enabled.contains(task) }, set: { _ in
            selection = CoworkTask.toggling(task, in: selection)
          })) {
            Label(task.label.name, systemImage: task.label.symbol)
          }
          .disabled(last)
          .help(last ? "Keep at least one task in Cowork." : "Show or hide this task in the menu. You can still ask for it.")
        }
      }
      Section {
        link("Dashboard shortcuts", to: .dashboard)
        link("Mac permissions", to: .permissions)
      }
    }
  }

  private func link(_ title: String, to pane: SettingsPane) -> some View {
    Button {
      model.left(model.pane)
      model.pane = pane
    } label: {
      HStack {
        Text(title)
        Spacer()
        Image(systemName: "chevron.right").foregroundStyle(.secondary)
      }.contentShape(Rectangle())
    }.buttonStyle(.plain)
  }
}
