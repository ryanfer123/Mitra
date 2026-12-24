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
      Section("Answers") {
        Picker(selection: Bindable(model.store).model) {
          ForEach([KeyService.sarvam, .openai, .anthropic], id: \.self) { service in
            Section(service.name) {
              ForEach(ModelChoice.all.filter { $0.service == service }) { Text($0.label).tag($0.id) }
            }
          }
        } label: {
          Text("Model")
          Text(choice.note)
        }
        // Unless the card above already says so.
        if model.nextStep != .addKey(choice.service) {
          MissingKeyNotice(model: model, service: choice.service, who: choice.label)
        }
        speedPicker(choice)
      }
      Section {
        TextField("City", text: $city, prompt: Text("Not set"))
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
        Text("Mitra uses it when you ask about the weather. Its name goes to the AI and to Open-Meteo, a weather service.")
      }
    }
  }

  private func saveCity() { model.store.city = cleanCity(city) }

  /// Normal or Fast. A model without a fast mode shows Normal, greyed out, and says why. The user's
  /// choice is kept, so it is back when they pick another model.
  private func speedPicker(_ choice: ModelChoice) -> some View {
    Picker(selection: Binding(get: { choice.hasFast && model.store.fast }, set: { model.store.fast = $0 })) {
      Text("Normal").tag(false)
      Text("Fast").tag(true)
    } label: {
      Text("Speed")
      Text(choice.hasFast ? "Fast answers sooner, at twice the price." : "\(choice.label) has no fast mode.")
    }
    .pickerStyle(.segmented)
    .disabled(!choice.hasFast)
  }
}
