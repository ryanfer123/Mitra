// Settings > General: whether Mitra is ready, which model answers and how fast, and the user's city.

import MitraCore
import SwiftUI

struct GeneralPane: View {
  let model: SettingsModel
  @State private var city: String

  init(model: SettingsModel) {
    self.model = model
    _city = State(initialValue: model.store.city)
  }

  var body: some View {
    let choice = model.chosenModel
    Form {
      Section { StatusCard(model: model) }
      Section("Responses") {
        Picker(selection: Bindable(model.store).model) {
          ForEach([KeyService.sarvam, .openai, .anthropic], id: \.self) { service in
            Section(service.name) {
              ForEach(ModelChoice.all.filter { $0.service == service }) { Text($0.label).tag($0.id) }
            }
          }
        } label: {
          Text("Model")
        }
        .help(choice.note)
        .accessibilityHint(choice.note)
        // Unless the card above already says so.
        if model.nextStep != .addKey(choice.service) {
          MissingKeyNotice(model: model, service: choice.service, who: choice.label)
        }
        speedPicker(choice)
        LabeledContent {
          Button("Change…") {
            model.left(.general)
            model.pane = .voice
          }
          .accessibilityLabel("Change voice")
          .help("Preview voices and choose a style")
        } label: {
          Text("Voice")
          Text(model.voice.fullName)
        }
      }
      Section("Notch") {
        Toggle(isOn: Bindable(model.store).showCodingApps) {
          Text("Show running coding apps")
          Text("Only app names and icons are shown. Hidden apps stay private.")
        }
        .help("Switch to open apps like Codex, Cursor, VS Code and Xcode from Mitra. No project or window titles are read.")
      }
      Section {
        TextField("City", text: $city, prompt: Text("Optional"))
          .onChange(of: city) { _, new in
            if new.count > 100 { city = String(new.prefix(100)) }  // the same limit cleanCity applies
          }
          .onSubmit(saveCity)
          // Saved once the user stops typing, so half a name never goes out.
          .task(id: city) {
            try? await Task.sleep(for: .seconds(0.7))
            if !Task.isCancelled { saveCity() }
          }
          .onDisappear(perform: saveCity)
      } header: {
        Text("Weather")
      } footer: {
        Text("Mitra shares this city with your model and Open-Meteo for forecasts.")
      }
    }
  }

  private func saveCity() { model.store.city = cleanCity(city) }

  /// Preserve the user's fast preference when switching to a fixed-speed model.
  @ViewBuilder private func speedPicker(_ choice: ModelChoice) -> some View {
    if choice.hasFast {
      Picker(selection: Bindable(model.store).fast) {
        Text("Standard").tag(false)
        Text("Fast").tag(true)
      } label: {
        Text("Response speed")
        Text("Fast costs twice as much per request.")
      }
      .pickerStyle(.segmented)
    } else {
      LabeledContent("Response speed", value: "Standard")
        .help("This model has one response speed.")
    }
  }
}
