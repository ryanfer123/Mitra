import SwiftUI
import Carbon
import AVFoundation

import MitraCore

@MainActor
final class LocalCommands: NSObject, ObservableObject {
    private lazy var scene: DrawingPanel = {
        let drawing = DrawingPanel()
        drawing.onClosed = { [weak self] in
            if self?.presenting == true { self?.stop() }
        }
        drawing.onLessonAction = { [weak self] action in
            guard let self, !busy, !lesson.isEmpty else { return }
            switch action {
            case "stop": if presenting { stop() }
            case "en", "hi": playLesson(hindi: action == "hi")
            default: break
            }
        }
        return drawing
    }()
    @Published private(set) var lesson: [String] = []
    private var offlineLesson: OfflineLesson?
    private var presenting = false
    private var hindi = false
    private var shortcut: EventHotKeyRef?
    private var dictationKey: EventHotKeyRef?
    var desktopRequest: (DesktopRequest,String) -> Void = { _,_ in }
    weak var sarvamSettings: SettingsStore?
    @discardableResult func requireSarvam() -> Bool {
        guard useCloud() else {
            finish(sarvamSettings?.loadingAccounts == true ? "Waiting for Keychain. Check for a macOS prompt for Mitra, then try again." : SarvamClient.connect)
            show()
            return false
        }
        return true
    }
    var focusTimer: FocusTimer?
    var onDictation: (Bool) -> Void = { _ in }

    func enableDictationShortcut(_ enable: Bool) -> Bool {
        if !enable, let key = dictationKey {
            UnregisterEventHotKey(key)
            dictationKey = nil
        }
        guard enable, dictationKey == nil else { return true }
        let id = EventHotKeyID(signature: 0x4d495452, id: 2)
        return RegisterEventHotKey(UInt32(kVK_Space), UInt32(optionKey | shiftKey), id,
                                   GetApplicationEventTarget(), 0, &dictationKey) == noErr
    }
    private var localShortcut: Any?
    private weak var dock: DockPanel?
    var indicate: (AgentState) -> Void = { _ in }
    private var strip: DictationPanel?
    var meter: @MainActor @Sendable (Float) -> Void = { _ in }
    private let voice = Voice()
    let answers = AnswerSession()
    var onVoiceGuide: () -> Void = {}
    var onWindowRead: () -> Void = {}
    var onLocalScreen: (LocalScreen) -> Void = { _ in }
    let tools = MacToolSession()
    var screenExclusions: () -> Set<String> = { [] }
    private var selectingAreaOrFolder = false
    func hideForSelection() {
        selectingAreaOrFolder = true
        dock?.closeHome()
        selectingAreaOrFolder = false
    }
    func homeClosed() {
        // Hovering over the notch later must never redisplay a private result.
        if !selectingAreaOrFolder, tools.source != nil { dismissTool() }
    }
    weak var cloud: MitraCloud?
    var useCloud: () -> Bool = { false }
    @Published var query = "" {
        didSet {
            if draftNeedsHelper && oldValue != query { draftNeedsHelper = false }
        }
    }
    @Published var message = ""
    @Published var listening = false
    @Published var inputLevel: Float = 0
    @Published var prompt = "Starting microphone…"
    private var inputID = UUID()
    private let microphone = MicRecorder()
    private var samples = Data()
    private var transcription: Task<Void,Never>?
    private var recordingLimit: Task<Void,Never>?
    private(set) var recordingTask = false
    private var testingMic = false
    @Published var activeLine: String?
    @Published var busy = false
    @Published var focus = UUID()
    // The helper can restart before its first ready event. Keep the original
    // deadline across retries so the status doesn't flicker back to "starting".
    @Published private(set) var startupDelayed = false
    @Published private(set) var draftNeedsHelper = false
    private var launchDelay: Task<Void, Never>?
    @Published var startingVoice = false {
        didSet {
            guard oldValue != startingVoice else { return }
            launchDelay?.cancel()
            launchDelay = nil
            if startingVoice {
                launchDelay = Task { [weak self] in
                    do { try await Task.sleep(for: .seconds(4)) } catch { return }
                    self?.startupDelayed = true
                }
            } else {
                startupDelayed = false
            }
        }
    }
    @Published var holdAvailable = false
    @Published var hint = "⌥ Space"

    var practiceShortcut: () -> Bool = { false }

    private func openFromKeyboard() {
        if !practiceShortcut() { toggle() }
    }

    func start(in dock: DockPanel, openLauncher: Bool) {
        self.dock = dock
        answers.settings = sarvamSettings
        voice.settings = sarvamSettings
        voice.failed = { [weak self] warning in
            self?.message = warning
            self?.show()
        }
        dock.model.local = self
        answers.onSpeech = { [weak self] text, start in
            guard let self else { return }
            voice.stop()
            if let text {
                voice.speak(text.enumerated().map { ("answer-\(start + $0.offset)", $0.element) })
            }
        }
        answers.onFollowUp = { [weak self] in
            guard let self else { return }
            if answers.card.error != nil { query = answers.card.question }
            show()
        }
        voice.highlight = { [weak self] id in
            guard let self else { return }
            self.activeLine = id
            self.answers.spokenLine = id.flatMap { $0.hasPrefix("answer-") ? Int($0.dropFirst(7)) : nil }
            self.indicate(id == nil ? .idle : .speaking)
            guard self.presenting else { return }
            if let id, let index = Int(id), self.lesson.indices.contains(index) {
                self.scene.lessonCaption(self.lesson[index], hindi: self.hindi)
                self.scene.revealLine(index, seconds: 2.0)
            } else {
                self.presenting = false
                // Stopping a local explanation should still leave the whole model available.
                self.scene.revealLine(self.lesson.count - 1, seconds: 0)
                self.scene.finishDrawing()
                self.scene.lessonCaption("", hindi: self.hindi)
            }
        }
        var events = [kEventHotKeyPressed, kEventHotKeyReleased].map {
            EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32($0))
        }
        InstallEventHandler(GetApplicationEventTarget(), { _, event, context in
            var key = EventHotKeyID()
            guard let context, let event,
                  GetEventParameter(event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                                    nil, MemoryLayout<EventHotKeyID>.size, nil, &key) == noErr,
                  key.signature == 0x4d495452 else { return OSStatus(eventNotHandledErr) }
            let owner = Unmanaged<LocalCommands>.fromOpaque(context).takeUnretainedValue()
            let pressed = GetEventKind(event) == UInt32(kEventHotKeyPressed)
            let id = key.id
            Task { @MainActor in
                if id == 2 { owner.onDictation(pressed) }
                else if id == 1 && pressed { owner.openFromKeyboard() }
            }
            return noErr
        }, 2, &events, Unmanaged.passUnretained(self).toOpaque(), nil)
        let id = EventHotKeyID(signature: 0x4d495452, id: 1)
        if RegisterEventHotKey(UInt32(kVK_Space), UInt32(optionKey), id,
                               GetApplicationEventTarget(), 0, &shortcut) != noErr {
            hint = "Menu bar"
        }
        // A focused web widget can receive the key directly instead of a Carbon event.
        localShortcut = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard event.keyCode == kVK_Space,
                  event.modifierFlags.intersection([.option, .command, .control, .shift]) == .option
            else { return event }
            if !event.isARepeat { self?.openFromKeyboard() }
            return nil
        }
        if openLauncher { show() }
    }

    func closeLauncher() { dock?.closeHome() }

    func tryLesson(_ topic:String, hindi:Bool) {
        run("Show me " + topic + (hindi ? " in Hindi" : " in English"))
    }

    func show() {
        guard let dock else { return }
        dock.openHome()
        dock.makeKeyAndOrderFront(nil)
        focus = UUID()
    }

    func toggle() {
        guard !busy, let dock else { return }
        if dock.homeIsOpen { dock.closeHome() } else { show() }
    }

    func stop() {
        answers.cancel()
        recordingLimit?.cancel()
        transcription?.cancel()
        transcription = nil
        microphone.stop()
        samples.removeAll()
        if listening { indicate(.idle) }
        strip?.orderOut(nil)
        strip = nil
        inputID = UUID()
        listening = false
        inputLevel = 0
        meter(0)
        voice.stop()
    }

    func playLesson(hindi: Bool) {
        guard requireSarvam() else { return }
        stop()
        self.hindi = hindi
        tools.clear()
        busy = false
        let content = hindi ? offlineLesson?.hi : offlineLesson?.en
        message = hindi ? (offlineLesson?.hindiTitle ?? "शनि ग्रह") : (offlineLesson?.title ?? "Saturn")
        lesson = content?.speech ?? Saturn.narration(hindi: hindi)
        scene.resetPlacement()
        dock?.closeHome()
        scene.startDrawing()
        let drawing = content.map { [$0.lines] } ?? Saturn.drawing(hindi: hindi)
        for (line, statements) in drawing.enumerated() {
            for code in statements { scene.draw(line: line, code: code) }
        }
        presenting = true
        let lines = lesson.enumerated().map { (String($0.offset), $0.element) }
        voice.speak(lines, language: hindi ? "hi-IN" : "en-IN")
    }

    func narrate() {
        guard requireSarvam() else { return }
        if !lesson.isEmpty { playLesson(hindi: hindi); return }
        stop()
        switch tools.result {
        case .report(_, let groups):
            guard approveSpeech("Only file categories, counts and sizes are shared.") else { return }
            voice.speak(groups.map { group in
                let size = ByteCountFormatter.string(fromByteCount: group.bytes, countStyle: .file)
                let count = group.entries.count
                return (group.id, "\(group.id). \(count) \(count == 1 ? "file" : "files"), using \(size).")
            })
        case .text(let text):
            guard approveSpeech("The entire displayed text will be sent, including any private details.") else { return }
            voice.speak([("text", text)])
        default:
            dock?.closeHome()
            voice.speak([("text", message)])
        }
    }

    private func approveSpeech(_ detail:String) -> Bool {
        let alert = NSAlert()
        alert.messageText = "Read aloud with Sarvam?"
        alert.informativeText = detail
        alert.addButton(withTitle:"Send and read")
        alert.addButton(withTitle:"Cancel")
        return alert.runModal() == .alertFirstButtonReturn
    }

    func stopFromCaption() {
        if transcription != nil { stop(); show(); return }
        guard listening, transcription == nil, let settings = sarvamSettings else { return }
        recordingLimit?.cancel()
        for part in microphone.finish() { samples.append(part) }
        guard (8000...960000).contains(samples.count) else {
            stop(); finish("Speak for a moment, up to 29 seconds."); show(); return
        }
        let clip = samples
        samples = Data()
        let id = inputID
        prompt = "Transcribing with Sarvam…"
        indicate(.thinking)
        transcription = Task { [weak self] in
            do {
                let data = try await SarvamClient.send(DictationClip.request(pcm:clip,context:.plain),using:settings)
                let result = try DictationClip.parse(data)
                guard let self, inputID == id, !Task.isCancelled else { return }
                let execute = recordingTask && !testingMic && !result.degraded
                stop()
                query = result.text
                if execute { run(result.text,spoken:true) }
                else { show() }
            } catch {
                guard let self, inputID == id, !Task.isCancelled else { return }
                stop()
                finish(error as? DictationClip.Failure == .noSpeech ? "No speech detected." : SarvamClient.message(error))
                show()
            }
        }
    }

    func dictate(testing: Bool = false, cowork: Bool = false) {
        guard !busy else { return }
        if listening { stopFromCaption(); return }
        guard requireSarvam() else { return }
        stop()
        if microphone.requestIfNeeded({ [weak self] allowed in
            self?.finish(allowed ? "Tap the microphone again." : MicRecorder.deniedMessage)
            self?.show()
        }) { return }
        let id = inputID
        recordingTask = cowork
        testingMic = testing
        transcription = nil
        prompt = cowork ? "Tell Sarvam what to do. Stop to run." : "Speak to Sarvam. Stop to review."
        listening = true
        query = ""
        let display = dock?.screen ?? NSScreen.main
        dock?.closeHome()
        indicate(.listening)
        if let display {
            strip = DictationPanel(model:self,screen:display)
            strip?.orderFrontRegardless()
        }
        microphone.onAudio = { [weak self] part in
            guard let self, inputID == id, listening, transcription == nil else { return }
            guard samples.count + part.count <= 960000 else {
                stop(); finish("Keep your request under 29 seconds."); show(); return
            }
            samples.append(part)
        }
        microphone.onLevel = { [weak self] level in self?.inputLevel = level; self?.meter(level) }
        microphone.onFailed = { [weak self] message in
            guard let self, inputID == id else { return }
            stop(); finish(message); show()
        }
        microphone.start()
        recordingLimit = Task { [weak self] in
            try? await Task.sleep(for:.seconds(29))
            guard let self, inputID == id, !Task.isCancelled else { return }
            recordingTask = false // Never auto-run a truncated request.
            stopFromCaption()
        }
    }

    func finish(_ text: String) {
        if !lesson.isEmpty { scene.closeAll() }
        lesson = []
        offlineLesson = nil
        tools.clear()
        message = text
        busy = false
        focus = UUID()
    }

    func explainWindow() {
        guard requireSarvam() else { return }
        stop()
        answers.close()
        query = ""
        finish("")
        dock?.closeHome()
        onWindowRead()
    }

    func explainLocally(_ text: String, source: String = "screen") {
        stop()
        answers.close()
        let screen = dock?.screen
        finish("")
        dock?.closeHome()
        guard requireSarvam() else { return }
        let preview = NSAlert()
        preview.messageText = "Explain this text with Sarvam?"
        preview.informativeText = "Only the text below will be sent. Remove anything private before continuing."
        let editor = NSTextView(frame:NSRect(x:0,y:0,width:410,height:170))
        editor.isRichText = false
        editor.string = String(text.prefix(3600))
        let scroll = NSScrollView(frame:editor.frame)
        scroll.documentView = editor
        scroll.hasVerticalScroller = true
        preview.accessoryView = scroll
        preview.addButton(withTitle:"Send to Sarvam")
        preview.addButton(withTitle:"Cancel")
        NSApp.activate()
        guard preview.runModal() == .alertFirstButtonReturn, !editor.string.isEmpty else { show(); return }
        answers.ask("Explain this \(source)",read:false,screen:screen,screenText:String(editor.string.prefix(3600)))
    }

    func run(_ raw: String, spoken: Bool = false) {
        guard !busy else { return }
        guard requireSarvam() else { return }
        let input = Cowork.task(raw)
        stop()
        if input.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
            .range(of: #"^(?:please )?(?:(?:how (?:do|can) i|help me) (?:change|switch|choose) (?:your|mitra['’]s|the) voice|(?:show|open)(?: me)? (?:the )?(?:mitra['’]s? )?voice settings)$"#, options: [.regularExpression, .caseInsensitive]) != nil {
            answers.close()
            query = ""
            finish("")
            onVoiceGuide()
            return
        }
        if input.range(of: #"^(?:please )?explain (?:a|this) window[.!?]?$"#, options: [.regularExpression, .caseInsensitive]) != nil {
            query = ""
            explainWindow()
            return
        }
        if let request = DesktopRequest(raw) {
            answers.close()
            if case .invalidSequence = request {
                query = raw
                finish(WorkspaceSequence.correction(for: raw))
                return
            }
            query = ""
            finish("")
            dock?.closeHome()
            desktopRequest(request,raw)
            return
        }
        if let intent = LocalScreen(input) {
            answers.close()
            query = ""
            finish("")
            dock?.closeHome()
            onLocalScreen(intent)
            return
        }
        let command = Command(input)
        if case .unknown = command {
            if ChartRequest(input) != nil || answers.screenSession {
                query = ""
                dock?.closeHome()
                answers.ask(input, read: spoken, screen: dock?.screen)
                return
            }
            askSarvam(input)
            return
        }
        if let tool = MacTool(command: command) {
            query = ""
            startTool(tool)
            return
        }
        if case .open(let name) = command {
            answers.close()
            query = ""
            finish("")
            dock?.closeHome()
            desktopRequest(.launchApps([name]),raw)
        } else { askSarvam(input) }
    }

    private func askSarvam(_ input:String) {
        answers.close()
        finish("")
        if startingVoice {
            query = input
            draftNeedsHelper = true
            show()
            return
        }
        query = ""
        dock?.actions.reply(input)
    }
}
