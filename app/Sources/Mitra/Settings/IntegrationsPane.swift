import SwiftUI
import AVFoundation
import MitraCore
import UniformTypeIdentifiers

/// Sarvam workspace operations are deliberate user actions, never startup requests.
struct IntegrationsPane:View {
  let model:SettingsModel
  @AppStorage("MitraSarvamOrg") private var org = ""
  @AppStorage("MitraSarvamWorkspace") private var workspace = ""
  @State private var voiceSession:VoiceAgentSession?
  @State private var agents:SarvamWorkspace.Page?
  @State private var page = 0
  @State private var language = "hi-IN"
  @State private var jobID = ""
  @State private var message = ""
  @State private var task:Task<Void,Never>?
  @State private var generation = UUID()
  @State private var destination:URL?
  @State private var service = 3
  @State private var studioMode = 0
  @State private var draftAgent = ""
  @State private var versionSaved = false
  @State private var brief = ""
  @State private var originalBrief:String?
  private var ready:Bool { model.store.hasSarvam && model.keys.results[.sarvam] != .refused }

  var body:some View {
    Form {
      Picker("Service",selection:$service) {
        Text("Web search").tag(3)
        Text("Voice Agents").tag(0)
        Text("Content Studio").tag(1)
        Text("Indus Cowork").tag(2)
      }.pickerStyle(.segmented).labelsHidden().disabled(task != nil)
      if !ready {
        Button("Connect Sarvam in Accounts") { model.addKey(.sarvam) }
      } else {
        Group {
          switch service {
          case 3: webSearch
          case 0: voiceAgents
          case 1:
            Picker("Create",selection:$studioMode) {
              Text("Dub recording").tag(0)
              Text("Voiceover").tag(1)
              Text("Transcript").tag(2)
            }.onChange(of:studioMode) { message = "" }
            if studioMode == 0 { dubbing }
            else { StudioEditor(store:model.store,run:run,message:$message,transcribe:studioMode == 2) }
          default: cowork
          }
        }.disabled(task != nil)
      }
    }
    .safeAreaInset(edge:.bottom) {
      if !message.isEmpty || task != nil {
        HStack(spacing:12) {
          if task != nil { ProgressView().controlSize(.small) }
          Text(message).lineLimit(3).fixedSize(horizontal:false,vertical:true)
          Spacer()
          if task != nil { Button("Stop") { stop() }.keyboardShortcut(.cancelAction) }
        }.padding().background(.regularMaterial)
      }
    }
    .onChange(of:org) { resetPage() }
    .onChange(of:workspace) { resetPage() }
    .onChange(of:service) { message = "" }
    .onChange(of:model.store.sarvamKey) { stop(); resetPage(); draftAgent = ""; versionSaved = false; destination = nil; jobID = "" }
    .onReceive(NotificationCenter.default.publisher(for:NSWindow.willCloseNotification)) { note in
      if (note.object as? NSWindow)?.identifier == SettingsWindow.identifier { stop() }
    }
    .onDisappear { stop() }
  }

  private func resetPage() { agents = nil; page = 0; message = "" }

  private var webSearch:some View {
    Section {
      if model.store.searchAgent.isEmpty {
        Button(draftAgent.isEmpty ? "Create and deploy search agent" : "Continue setup") {
          run("Setting up Sarvam search…") {
            if draftAgent.isEmpty {
              let data = try await SarvamClient.send(SarvamWorkspace.searchSetup(.create),using:model.store)
              let agent = try JSONDecoder().decode(SarvamWorkspace.AgentID.self,from:data)
              guard SarvamWorkspace.valid(agent.id) else { throw SarvamClient.Failure.response }
              draftAgent = agent.id
            }
            if !versionSaved {
              _ = try await SarvamClient.send(SarvamWorkspace.searchSetup(.version(draftAgent)),using:model.store)
              versionSaved = true
            }
            _ = try await SarvamClient.send(SarvamWorkspace.searchSetup(.deploy(draftAgent)),using:model.store)
            model.store.searchAgent = draftAgent
            message = ""
          }
        }.buttonStyle(.borderedProminent)
        if !draftAgent.isEmpty { Text(draftAgent).textSelection(.enabled) }
      } else {
        Label("Web search enabled",systemImage:"checkmark.circle.fill").foregroundStyle(.green)
        LabeledContent("Agent ID") { Text(model.store.searchAgent).textSelection(.enabled) }
        Button("Disconnect from Mitra") {
          model.store.searchAgent = ""
          draftAgent = ""
          versionSaved = false
        }
      }
    } header: { Label("Sarvam Managed Agents",systemImage:"globe") }
    footer: {
      Text("Setup creates a search-only agent in your Sarvam account. Chat and research can send search terms to it. Charges may apply. Disconnecting leaves the agent in your dashboard.")
      Text("To see results in your browser instead, say “Search the web for monsoon in Mumbai”.")
    }
  }

  @ViewBuilder private var voiceAgents:some View {
    Section {
      TextField("Organisation ID",text:$org)
      TextField("Workspace ID",text:$workspace)
      Button("Load deployments") { load(0) }
        .disabled(!SarvamWorkspace.valid(org) || !SarvamWorkspace.valid(workspace))
    } header: { Label("Voice Agents",systemImage:"waveform") }
    footer: { Text("Use the IDs from your Sarvam workspace. This reads deployment names and status without placing calls.") }
    if let agents {
      Section("Deployments (\(agents.total))") {
        ForEach(agents.items) { item in
          HStack {
            VStack(alignment:.leading) {
              Text(item.name ?? item.id)
              Text(item.status ?? "Unknown").foregroundStyle(.secondary).font(.callout)
            }
            Spacer()
            if let app = item.app_id, let version = item.app_version {
              Button("Talk…") { talk(item.name ?? item.id,app:app,version:version) }
                .disabled(!SarvamWorkspace.valid(app) || version < 1)
            }
          }
        }
        HStack {
          Button("Previous") { load(page-1) }.disabled(page == 0)
          Spacer()
          Button("Next") { load(page+1) }.disabled((page+1)*20 >= agents.total)
        }
      }
    }
  }

  private func talk(_ name:String,app:String,version:Int) {
    guard ready, task == nil else { return }
    guard AVCaptureDevice.authorizationStatus(for:.audio) == .authorized else {
      model.permissions.allowMicrophone()
      message = "Allow microphone access, then choose Talk again."
      return
    }
    let alert = NSAlert()
    alert.messageText = "Talk to “" + name + "”?"
    alert.informativeText = "Stream your microphone to version " + String(version) + " on Sarvam for up to 90 seconds. This agent may log audio and use its configured integrations. Charges may apply. Use headphones."
    alert.addButton(withTitle:"Start voice session")
    alert.addButton(withTitle:"Cancel")
    guard alert.runModal() == .alertFirstButtonReturn else { return }
    run("Connecting to the voice agent…") {
      let request = try AgentConversation.session(org:org,workspace:workspace,app:app,version:version)
      let data = try await SarvamClient.send(request,using:model.store)
      let socket = try AgentConversation.socket(data)
      let session = VoiceAgentSession()
      voiceSession = session
      defer { if voiceSession === session { voiceSession = nil } }
      do {
        try await session.run(socket) { message = "Microphone on · " + name }
        if !Task.isCancelled { message = "Voice session ended." }
      } catch {
        if !Task.isCancelled { message = "Voice session closed. Check the connection or the 90-second limit." }
      }
    }
  }

  private func load(_ index:Int) {
    run("Checking deployments…") {
      let request = try SarvamWorkspace.agents(org:org,workspace:workspace,offset:index*20)
      let data = try await SarvamClient.send(request,using:model.store)
      agents = try JSONDecoder().decode(SarvamWorkspace.Page.self,from:data)
      page = index
      message = agents?.total == 0 ? "No deployments in this workspace." : ""
    }
  }

  @ViewBuilder private var dubbing:some View {
    Section {
      Picker("Dub into",selection:$language) {
        ForEach(SarvamWorkspace.languages,id:\.self) { code in
          Text(Locale.current.localizedString(forLanguageCode:String(code.prefix(2))) ?? code).tag(code)
        }
      }.onChange(of:language) { destination = nil }
      Button("Choose recording…") { chooseMedia() }.buttonStyle(.borderedProminent)
    } header: { Label("Dub a recording",systemImage:"waveform.and.person.filled") }
    footer: { Text("Single speaker only. Sarvam detects the source language and uses Ishita for the audio track. Voice cloning is off. Charges may apply.") }
    Section {
      TextField("Job ID",text:$jobID).onChange(of:jobID) { destination = nil }
      HStack {
        Button("Check progress") {
          run("Checking job…") { try await monitor(jobID,language:language) }
        }.disabled(!SarvamWorkspace.valid(jobID))
        if let destination { Link("Download audio",destination:destination) }
      }
    } header: { Text("Resume a job") }
    footer: { Text("Keep the job ID to check again later. Stopping here only stops local polling. The remote job may continue.") }
  }

  private func chooseMedia() {
    let picker = NSOpenPanel()
    picker.allowedContentTypes = [.mp3,.wav,.mpeg4Movie,.quickTimeMovie]
    picker.allowsMultipleSelection = false
    picker.message = "Send one recording you have permission to dub to Sarvam. This starts a billable job."
    picker.prompt = "Send and dub"
    guard picker.runModal() == .OK, let file = picker.url, file.isFileURL,
          let mime = ["mp3":"audio/mpeg","wav":"audio/wav","mp4":"video/mp4","mov":"video/quicktime"][file.pathExtension.lowercased()] else { return }
    destination = nil
    run("Creating a dubbing job…") {
      let data = try await SarvamClient.send(SarvamWorkspace.create(language:language),using:model.store)
      let target = try SarvamWorkspace.decode(SarvamWorkspace.Upload.self,from:data)
      let request = try SarvamWorkspace.upload(target,mime:mime)
      jobID = target.job_id
      message = "Uploading the recording…"
      let client = URLSession(configuration:.ephemeral)
      defer { client.invalidateAndCancel() }
      let (_,response) = try await client.upload(for:request,fromFile:file,delegate:NoMitraRedirect())
      try Task.checkCancellation()
      guard let status = (response as? HTTPURLResponse)?.statusCode,(200...299).contains(status)
        else { throw SarvamClient.Failure.response }
      message = "Starting the dub…"
      _ = try await SarvamClient.send(SarvamWorkspace.job(target.job_id,.start),using:model.store)
      try await monitor(target.job_id,language:language)
    }
  }

  private func monitor(_ id:String,language:String) async throws {
    destination = nil
    for _ in 0..<180 {
      let data = try await SarvamClient.send(SarvamWorkspace.job(id,.progress),using:model.store)
      let status = try SarvamWorkspace.decode(SarvamWorkspace.Progress.self,from:data)
      guard status.job_id == id else { throw SarvamClient.Failure.response }
      switch status.status {
      case "queued","in_progress","not_started":
        message = (status.current_step_label ?? "Preparing audio") + " · \(status.progress)%"
      case "completed","partial_failure":
        let exports = try await SarvamClient.send(SarvamWorkspace.job(id,.exports),using:model.store)
        let files = try SarvamWorkspace.decode(SarvamWorkspace.Exports.self,from:exports)
        if let url = files.ready(for:language) {
          destination = url
          message = "Your audio is ready."
          return
        }
        if files.exports.contains(where:{$0.target_language == language && $0.status == "failed"}) {
          message = "Audio export failed. Check this job in Content Studio."
          return
        }
        message = "Waiting for the audio export…"
      default: message = "Couldn’t finish this dub. Check the job in Content Studio."; return
      }
      try await Task.sleep(for:.seconds(5))
    }
    message = "Check progress again later using this job ID."
  }

  private var cowork:some View {
    let empty = brief.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty
    return Section {
      TextEditor(text:$brief).frame(minHeight:128).font(.body).accessibilityLabel("Task brief")
      HStack {
        Button("Refine with Sarvam") {
          let goal = brief
          run("Drafting a brief…") {
            let response = try await SarvamClient.send(SarvamWorkspace.draftBrief(goal),using:model.store)
            let result = try SarvamWorkspace.brief(response)
            guard brief == goal else { return }
            originalBrief = goal
            brief = result
            message = "Review and edit the brief before copying it."
          }
        }.disabled(empty || brief.unicodeScalars.count > 3000)
        if let originalBrief {
          Button("Undo refinement") { brief = originalBrief; self.originalBrief = nil; message = "" }
        }
      }
      Button("Copy brief and open Indus Cowork") {
        NSPasteboard.general.clearContents()
        guard NSPasteboard.general.setString(brief,forType:.string) else {
          message = "Couldn’t copy the brief. Select and copy it manually."
          return
        }
        message = NSWorkspace.shared.open(URL(string:"https://indus.sarvam.ai/indus")!)
          ? "Brief copied. Paste it in Indus Cowork to continue."
          : "Brief copied. Open Indus Cowork in your browser."
      }.buttonStyle(.borderedProminent).disabled(empty)
    } header: { Label("Task brief",systemImage:"doc.on.clipboard") }
    footer: { Text("Refine sends your draft to Sarvam. Copy opens Indus Cowork for you to sign in, paste and submit. Mitra keeps your API key out of the browser.") }
  }

  private func stop() {
    guard task != nil else { return }
    generation = UUID()
    let wasTalking = voiceSession != nil
    voiceSession?.stop()
    voiceSession = nil
    task?.cancel()
    task = nil
    message = wasTalking ? "Voice session ended." : "Stopped locally. Check Sarvam for any remote changes."
  }
  private func run(_ status:String,work:@escaping @MainActor () async throws -> Void) {
    guard task == nil, ready else { return }
    message = status
    let id = UUID()
    generation = id
    task = Task { @MainActor in
      do { try await work() }
      catch { if !Task.isCancelled { message = SarvamClient.message(error) } }
      if id == generation { task = nil }
    }
  }
}
