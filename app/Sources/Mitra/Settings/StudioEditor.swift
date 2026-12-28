import AVFoundation
import MitraCore
import SwiftUI
import UniformTypeIdentifiers

/// Keep outputs in memory until the user saves them. No microphone access.
struct StudioEditor: View {
  let store:SettingsStore
  let run:(String, @escaping @MainActor () async throws -> Void) -> Void
  @Binding var message:String
  let transcribe:Bool
  @State private var language = "en-IN"
  @State private var script = ""
  @State private var audio:Data?
  @State private var transcript = ""

  var body:some View {
    if transcribe {
      Section {
        Button("Choose audio…", action:chooseClip).buttonStyle(.borderedProminent)
        if !transcript.isEmpty {
          TextEditor(text:$transcript).frame(minHeight:90).font(.body)
          Button("Save text…") { save(Data(transcript.utf8),as:.plainText,name:"Transcript.txt") }
        }
      } header: { Label("Transcribe a clip",systemImage:"text.quote") }
      footer: { Text("Send one MP3 or WAV up to 30 seconds and 12 MB to Sarvam. Saaras detects the language. Charges may apply.") }
    } else {
      Section {
        Picker("Script language",selection:$language) {
          ForEach(Studio.voiceLanguages,id:\.self) { code in
            Text(code == "od-IN" ? "Odia" : Locale.current.localizedString(forLanguageCode:String(code.prefix(2))) ?? code).tag(code)
          }
        }
        LabeledContent("Voice",value:store.voiceId == "narration" ? "Ishita" : VoiceChoice.with(id:store.voiceId).fullName)
        TextEditor(text:$script).frame(minHeight:90).font(.body).accessibilityLabel("Voiceover script")
        HStack {
          Text("\(script.unicodeScalars.count) / 2500").foregroundStyle(.secondary).monospacedDigit()
          Spacer()
          if let audio {
            Button("Save WAV…") { save(audio,as:.wav,name:"Voiceover.wav") }
          } else {
            Button("Generate voiceover") {
              run("Generating audio…") {
                let request = try Studio.voiceover(script,speaker:store.voiceId,language:language)
                let data = try await SarvamClient.send(request,using:store)
                let wav = try Studio.audio(data)
                _ = try AVAudioPlayer(data:wav)
                audio = wav
                message = "Voiceover ready to save."
              }
            }.buttonStyle(.borderedProminent)
              .disabled(script.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || script.unicodeScalars.count > 2500)
          }
        }
      } header: { Label("Make a voiceover",systemImage:"waveform") }
      footer: { Text("Generate sends your script to Sarvam. Choose a speaker in Voice settings. Charges may apply.") }
      .onChange(of:script) { clearAudio() }
      .onChange(of:language) { clearAudio() }
      .onChange(of:store.voiceId) { clearAudio() }
    }
  }

  private func clearAudio() {
    if audio != nil { audio = nil; message = "" }
  }

  private func chooseClip() {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.mp3,.wav]
    panel.allowsMultipleSelection = false
    panel.message = "Send this clip to Sarvam for transcription. Charges may apply."
    panel.prompt = "Send and transcribe"
    guard panel.runModal() == .OK, let file = panel.url, file.isFileURL else { return }
    run("Checking recording…") {
      guard let size = try file.resourceValues(forKeys:[.fileSizeKey]).fileSize,
            (1...Studio.maxClipBytes).contains(size) else { message = "Choose a clip up to 12 MB."; return }
      let data = try Data(contentsOf:file)
      guard let player = try? AVAudioPlayer(data:data), player.duration > 0, player.duration <= 30 else {
        message = "Choose a playable MP3 or WAV up to 30 seconds."
        return
      }
      let request = try Studio.transcription(data,format:file.pathExtension.lowercased(),duration:player.duration)
      message = "Transcribing with Saaras…"
      let response = try await SarvamClient.send(request,using:store)
      transcript = try Studio.transcript(response)
      message = transcript.isEmpty ? "No speech detected." : "Review the text before saving."
    }
  }

  private func save(_ data:Data, as type:UTType, name:String) {
    let picker = NSSavePanel()
    picker.allowedContentTypes = [type]
    picker.nameFieldStringValue = name
    guard picker.runModal() == .OK, let url = picker.url else { return }
    do { try data.write(to:url,options:.atomic); message = "Saved " + url.lastPathComponent }
    catch { message = "Couldn’t save the file. Choose a writable folder." }
  }
}
