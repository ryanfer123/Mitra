// Settings > Voice: every voice with a play button, so the user can pick by ear.

import MitraCore
import SwiftUI

struct VoicePane: View {
  let model: SettingsModel

  @State private var filter = ""
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  private let peach = Color(red: 1, green: 0.72, blue: 0.48)
  private var voices: [VoiceChoice] {
    let query = filter.trimmingCharacters(in: .whitespaces)
    return VoiceChoice.all.filter {
      query.isEmpty || ($0.fullName + " " + $0.group.rawValue).localizedCaseInsensitiveContains(query)
    }
  }

  var body: some View {
    Form {
      Section {
        HStack(spacing: 14) {
          ZStack {
            Circle().fill(peach.opacity(0.14))
            Image(systemName: "waveform").font(.system(size: 22, weight: .medium))
              .foregroundStyle(peach)
              .symbolEffect(.variableColor, isActive: !reduceMotion && model.preview.playing != nil)
          }.frame(width: 48, height: 48).accessibilityHidden(true)
          VStack(alignment: .leading, spacing: 4) {
            Text("Selected voice").font(.callout).foregroundStyle(.secondary)
            Text(model.voice.fullName).font(.system(size: 19, weight: .semibold)).lineLimit(2)
          }
          Spacer()
          Button {
            model.preview.toggle(model.voice.id)
          } label: {
            if model.preview.loading == model.voice.id {
              Label("Cancel", systemImage: "xmark")
            } else if model.preview.playing == model.voice.id {
              Label("Stop", systemImage: "stop.fill")
            } else {
              Label("Listen", systemImage: "play.fill")
            }
          }.controlSize(.large)
        }.padding(.vertical, 6)
        MissingKeyNotice(model: model, service: model.voice.service, who: model.voice.name)
        HStack {
          Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
          TextField("Find a voice or style", text: $filter).textFieldStyle(.plain)
          if !filter.isEmpty {
            Button { filter = "" } label: { Image(systemName: "xmark.circle.fill") }
              .buttonStyle(.plain).accessibilityLabel("Clear search")
          }
        }.padding(.vertical, 3)
      } footer: {
        Text("Play a sample to compare voices. Click a name to use it for direct replies.")
      }
      if voices.isEmpty {
        ContentUnavailableView.search(text: filter)
      }
      ForEach(VoiceChoice.Group.allCases, id: \.self) { group in
        let choices = voices.filter { $0.group == group }
        if !choices.isEmpty {
          Section {
            ForEach(choices) { voice in
              VoiceRow(voice: voice, isChosen: voice.id == model.voice.id, preview: model.preview) {
                model.preview.stop()
                model.store.voiceId = voice.id
              }
            }
          } header: {
            Text(group.rawValue)
          } footer: {
            if group == .narration {
              Text("Best for stories and explanations. May take longer to start. If access ends, replies use the standard voice.")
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
            Text(voice.style ?? voice.name).fontWeight(isChosen ? .semibold : .regular)
            if let problem = preview.problem, problem.voiceId == voice.id {
              Text(problem.message).font(.callout).foregroundStyle(.orange)
            } else if let note = voice.note {
              Text(note).font(.callout).foregroundStyle(.secondary)
            }
          }
          Spacer()
          Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(.tint).opacity(isChosen ? 1 : 0)
        }
        .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .accessibilityLabel(voice.fullName)
      .accessibilityHint(voice.note ?? "")
      .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
  }

  private var playButton: some View {
    Button { preview.toggle(voice.id) } label: {
      ZStack {
        Image(systemName: isPlaying ? "stop.circle.fill" : "play.circle.fill")
          .font(.system(size: 22))
          .symbolRenderingMode(.hierarchical)
          .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
          .opacity(isLoading ? 0 : 1)
        if isLoading { ProgressView().controlSize(.small) }
      }
      .frame(width: 30, height: 30)
      .contentShape(Circle())
    }
    .buttonStyle(.plain)
    .foregroundStyle(isPlaying ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
    .help(isPlaying || isLoading ? "Stop" : "Hear this voice")
    .accessibilityLabel(isPlaying || isLoading ? "Stop \(voice.fullName)" : "Hear \(voice.fullName)")
  }
}
