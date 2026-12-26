// Settings > Voice: every voice with a play button, so the user can pick by ear.

import MitraCore
import SwiftUI

struct VoicePane: View {
  let model: SettingsModel

  private var filter: String { model.voiceSearch }
  private var search: Binding<String> {
    Binding(get: { model.voiceSearch }, set: { model.voiceSearch = $0 })
  }
  private var voices: [VoiceChoice] {
    let query = filter.trimmingCharacters(in: .whitespaces)
    return VoiceChoice.all.filter {
      query.isEmpty || ($0.fullName + " " + $0.group.rawValue).localizedCaseInsensitiveContains(query)
    }
  }

  var body: some View {
    Form {
      if filter.isEmpty {
        Section {
          Toggle("Dictate into other apps", isOn: Bindable(model.store).dictateAtCursor)
            .disabled(model.store.keys.sarvam == nil && !model.store.dictateAtCursor)
          if model.store.shortcutUnavailable {
            Text("Shift, Option and Space are in use by another app.").foregroundStyle(.secondary)
          }
        } footer: {
          if model.store.keys.sarvam == nil {
            Text("Connect Sarvam in Accounts to use dictation.")
          } else {
            Text("Hold Shift, Option and Space to record. Release to send audio to Sarvam and review the draft.")
          }
        }
      }
      Section {
        HStack(spacing: 14) {
          Text(model.voice.fullName)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityLabel("Selected voice, \(model.voice.fullName)")
          Spacer()
          Button {
            model.preview.toggle(model.voice.id)
          } label: {
            if model.preview.loading == model.voice.id {
              Text("Cancel")
            } else if model.preview.playing == model.voice.id {
              Text("Stop")
            } else {
              Text("Listen")
            }
          }.buttonSizing(.flexible).frame(width: 76)
            .accessibilityLabel(model.preview.loading == model.voice.id ? "Cancel voice preview" :
              (model.preview.playing == model.voice.id ? "Stop selected voice" : "Preview selected voice"))
        }.padding(.vertical, 6)
        MissingKeyNotice(model: model, service: model.voice.service, who: model.voice.name)
        HStack {
          Image(systemName: "magnifyingglass").foregroundStyle(.secondary).accessibilityHidden(true)
          TextField("Find a voice or style", text: search).textFieldStyle(.plain)
          if !filter.isEmpty {
            Button { model.voiceSearch = "" } label: { Image(systemName: "xmark.circle.fill") }
              .buttonStyle(.plain).accessibilityLabel("Clear search")
          }
        }.padding(.vertical, 3)
      }
      if voices.isEmpty {
        ContentUnavailableView {
          Text("No matching voices")
        } actions: {
          Button("Show all voices") { model.voiceSearch = "" }
        }
      }
      ForEach(VoiceChoice.Group.allCases, id: \.self) { group in
        let choices = voices.filter { $0.group == group }
        if !choices.isEmpty {
          Section {
            ForEach(choices) { voice in
              VoiceRow(voice: voice, isChosen: voice.id == model.voice.id, preview: model.preview) {
                model.preview.stop()
                model.store.voiceId = voice.id
                model.voiceSearch = ""
              }
            }
          } header: {
            Text(group.rawValue)
          } footer: {
            if group == .narration {
              Text("Requires access to Sarvam’s latest TTS model. Mitra uses the standard voice if access ends.")
            }
          }
        }
      }
    }
  }
}

private struct VoiceRow: View {
  let voice: VoiceChoice
  let isChosen: Bool
  let preview: VoicePreview
  let choose: () -> Void

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  private var isPlaying: Bool { preview.playing == voice.id }
  private var isLoading: Bool { preview.loading == voice.id }

  var body: some View {
    HStack(spacing: 10) {
      playButton
      Button(action: choose) {
        HStack {
          VStack(alignment: .leading, spacing: 2) {
            Text(voice.style ?? voice.name)
            if let problem = preview.problem, problem.voiceId == voice.id {
              Label(problem.message, systemImage: "exclamationmark.triangle")
                .font(.callout).foregroundStyle(.primary)
            } else if voice.service == .fish {
              Text("Fish Audio").font(.callout).foregroundStyle(.secondary)
            }
          }
          Spacer()
          Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(.tint).opacity(isChosen ? 1 : 0)
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .help(voice.group == .narration ? "This voice may take longer to start." : (voice.note ?? voice.fullName))
      .accessibilityLabel(voice.fullName)
      .accessibilityHint(preview.problem?.voiceId == voice.id ? (preview.problem?.message ?? "") : (voice.note ?? ""))
      .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
  }

  private var playButton: some View {
    Button { preview.toggle(voice.id) } label: {
      ZStack {
        Image(systemName: isPlaying ? "stop.circle.fill" : "play.circle")
          .font(.system(size: 19, weight: .regular))
          .symbolRenderingMode(.monochrome)
          .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
          .opacity(isLoading ? 0 : 1)
        if isLoading { ProgressView().controlSize(.small) }
      }
      .frame(width: 30, height: 30)
      .contentShape(Circle())
    }
    .buttonStyle(.plain)
    .foregroundStyle(isPlaying || isChosen ? AnyShapeStyle(Color.settingsAccent) : AnyShapeStyle(.secondary))
    .help(isPlaying || isLoading ? "Stop" : "Hear this voice")
    .accessibilityLabel(isPlaying || isLoading ? "Stop \(voice.fullName)" : "Hear \(voice.fullName)")
  }
}
