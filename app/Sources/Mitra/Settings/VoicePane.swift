// Settings > Voice: every voice with a play button, so the user can pick by ear.

import MitraCore
import SwiftUI

struct VoicePane: View {
  let model: SettingsModel

  var body: some View {
    Form {
      Section {
        LabeledContent {
          Text(model.voice.fullName)
        } label: {
          Text("Mitra's voice")
        }
        MissingKeyNotice(model: model, service: model.voice.service, who: model.voice.name)
      } footer: {
        Text("Press play to hear a voice, and click its name to choose it.")
      }
      ForEach(VoiceChoice.Group.allCases, id: \.self) { group in
        Section(group.rawValue) {
          ForEach(VoiceChoice.all.filter { $0.group == group }) { voice in
            VoiceRow(voice: voice, isChosen: voice.id == model.voice.id, preview: model.preview) {
              model.store.voiceId = voice.id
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
          .contentTransition(.symbolEffect(.replace))
          .opacity(isLoading ? 0 : 1)
        if isLoading { ProgressView().controlSize(.small) }
      }
      .frame(width: 24, height: 24)
      .contentShape(Circle())
    }
    .buttonStyle(.plain)
    .foregroundStyle(isPlaying ? AnyShapeStyle(.tint) : AnyShapeStyle(.secondary))
    .help(isPlaying ? "Stop" : "Hear this voice")
    .accessibilityLabel(isPlaying || isLoading ? "Stop \(voice.fullName)" : "Hear \(voice.fullName)")
  }
}
