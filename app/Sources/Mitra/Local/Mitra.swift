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
    var desktopRequest: (DesktopRequest) -> Void = { _ in }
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
    private enum InputMode { case button, cowork, held, released }
    private var inputMode: InputMode = .button
    private var inputID = UUID()
    private let testSpeaker = AVSpeechSynthesizer()
    private var ready = false
    private var finalReceived = false
    private var speechTail = SpeechTail()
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
    var canListenDuringStartup: Bool { startingVoice && Voice.canDictate }
    @Published var holdAvailable = false
    @Published var hint = "⌥ Space"

    var practiceShortcut: () -> Bool = { false }

    private func openFromKeyboard() {
        if !practiceShortcut() { toggle() }
    }

    func start(in dock: DockPanel, openLauncher: Bool) {
        self.dock = dock
        dock.model.local = self
        answers.onSpeech = { [weak self] text, start in
            guard let self else { return }
            voice.stop()
            if let text {
                voice.speak(text.enumerated().map { ("answer-\(start + $0.offset)", $0.element) })
            }
        }
        answers.onHostedSentence = { [weak self] text in
            self?.voice.enqueue([("answer-0", text)])
        }
        cloud?.stopHosted = { [weak self] in
            guard let self, answers.card.hosted else { return }
            answers.close()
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

    /// An explicit offline example always uses the bundled scene, even with a connected provider.
    func tryLesson(_ topic: String, hindi: Bool) {
        guard !busy else { show(); return }
        answers.close()
        offlineLesson = OfflineLesson.match(topic)?.0
        guard topic == "Saturn" || offlineLesson != nil else { show(); return }
        playLesson(hindi: hindi)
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
        testSpeaker.stopSpeaking(at: .immediate)
        strip?.orderOut(nil)
        strip = nil
        inputID = UUID()
        listening = false
        inputLevel = 0
        meter(0)
        voice.stop()
    }

    func playLesson(hindi: Bool) {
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
        if !lesson.isEmpty { playLesson(hindi: hindi); return }
        stop()
        switch tools.result {
        case .report(_, let groups):
            voice.speak(groups.map { group in
                let size = ByteCountFormatter.string(fromByteCount: group.bytes, countStyle: .file)
                let count = group.entries.count
                return (group.id, "\(group.id). \(count) \(count == 1 ? "file" : "files"), using \(size).")
            })
        case .text(let text):
            voice.speak([("text", text)])
        default:
            dock?.closeHome()
            voice.speak([("text", message)])
        }
    }

    var recordingTask: Bool { inputMode == .cowork || inputMode == .released }

    func stopFromCaption() {
        if inputMode == .cowork {
            inputMode = .held
            releaseHold()
        } else if inputMode != .released {
            finishDictation()
        }
    }

    func finishDictation() {
        guard listening else { return }
        stop()
        show()
    }

    func cancelHold() {
        guard listening, inputMode != .button else { return }
        stop()
        query = ""
    }

    func releaseHold() {
        guard listening, inputMode == .held else { return }
        inputMode = .released
        guard ready else {
            let reason = prompt
            stop()
            finish(reason + ". Then hold Control and Option again.")
            show()
            return
        }
        if finalReceived { submitSpeech(); return }
        let id = inputID
        let delay = speechTail.delay(hasTranscript: !query.isEmpty)
        Task {
            // Keep the full tail if another word starts just after release.
            try? await Task.sleep(for: delay)
            guard inputID == id else { return }
            let remaining = speechTail.delay(hasTranscript: !query.isEmpty) - delay
            if remaining > .zero { try? await Task.sleep(for: remaining) }
            guard inputID == id else { return }
            voice.endInput()
            indicate(.thinking)
            prompt = "Finishing…"
            try? await Task.sleep(for: .seconds(2))
            guard inputID == id else { return }
            // An incomplete recognition result can be reviewed, never run automatically.
            finishDictation()
        }
    }

    private func submitSpeech() {
        stop()
        if query.isEmpty {
            finish("No speech detected. Hold Control and Option while speaking.")
            show()
        } else {
            run(query, spoken: true)
        }
    }

    func dictate(hold: Bool = false, testing: Bool = false, cowork: Bool = false) {
        guard !busy else { return }
        if listening && !hold { finishDictation(); return }
        stop()
        let id = inputID
        inputMode = hold ? .held : (cowork ? .cowork : .button)
        finalReceived = false
        speechTail = SpeechTail()
        ready = false
        prompt = "Starting microphone…"
        listening = true
        query = ""
        let display = dock?.screen ?? NSScreen.main
        dock?.closeHome()
        indicate(.listening)
        if let display {
            strip = DictationPanel(model: self, screen: display)
            strip?.orderFrontRegardless()
        }
        var partials = 0
        var signal = false
        Task {
            guard inputID == id else { return }
            await voice.listen(status: { status in
                self.prompt = status.prompt
                self.ready = status == .ready
                if testing && self.ready {
                    Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(650))
                        guard self.inputID == id else { return }
                        let sample = AVSpeechUtterance(string: "Explain Saturn in Hindi")
                        sample.voice = AVSpeechSynthesisVoice(language: "en-US")
                        self.testSpeaker.speak(sample)
                        try? await Task.sleep(for: .seconds(5))
                        guard self.inputID == id else { return }
                        self.voice.endInput()
                        try? await Task.sleep(for: .seconds(3))
                        if self.inputID == id {
                            self.finish("Speech recognition timed out. Check the microphone input and try again.")
                            self.finishDictation()
                        }
                    }
                }
            }, level: { value in
                if value > 0.01 { signal = true }
                self.speechTail.observe(level: value)
                self.inputLevel = value
                self.meter(value)
            }) { text, done, error in
                guard self.inputID == id, !self.finalReceived else { return }
                if let text { self.query = text }
                guard done else {
                    if !self.query.isEmpty { partials += 1 }
                    return
                }
                if testing && self.ready {
                    let mic = signal ? "Input detected" : "No input detected"
                    let result = error ?? (self.query.isEmpty ? "No transcript" : self.query)
                    self.query = ""
                    self.finish("\(mic)\n\(partials) live updates\n\(result)")
                    self.finishDictation()
                } else if let error {
                    self.finish(error)
                    self.finishDictation()
                } else if self.inputMode == .button || text == nil {
                    self.finishDictation()
                } else {
                    self.finalReceived = true
                    self.voice.endInput()
                    if self.inputMode == .released { self.submitSpeech() }
                }
            }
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
        answers.ask("Explain this \(source)", read: true, screen: screen, screenText: String(text.prefix(3600)))
    }

    func run(_ raw: String, spoken: Bool = false) {
        guard !busy else { return }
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
            desktopRequest(request)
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
            query = ""
            finish("")
            let hosted = cloud?.useHosted == true ? cloud : nil
            if (startingVoice || hosted != nil || !useCloud()), let (lesson, hindi) = OfflineLesson.match(input) {
                answers.close()
                offlineLesson = lesson
                playLesson(hindi: hindi)
                return
            }
            let screen = dock?.screen
            let localQuestion = startingVoice && answers.canAnswerDuringStartup(input)
            if hosted == nil && !answers.screenSession && !localQuestion && useCloud() && ChartRequest(input) == nil {
                answers.close()
                // Don't put a turn into a stalled process's pipe. Preserve the
                // draft, including dictated text. Only a fresh Return sends it.
                if startingVoice {
                    query = input
                    draftNeedsHelper = true
                    show()
                    return
                }
                dock?.actions.reply(input)
            } else {
                dock?.closeHome()
                indicate(.thinking)
                answers.ask(input, read: spoken, screen: screen, hosted: hosted)
            }
            return
        }
        if let tool = MacTool(command: command) {
            query = ""
            startTool(tool)
            return
        }
        answers.close()
        busy = true
        query = ""
        let requestID = inputID
        Task {
            switch command {
                case .saturn(let hindi):
                    offlineLesson = nil
                    playLesson(hindi: hindi)
                case .open(let name):
                    let catalog = await AppControl.installed()
                    guard requestID == inputID else { busy = false; return }
                    switch AppControl.findInstalled(name, in:catalog) {
                    case .missing(let problem): finish(problem.text ?? "App not found.")
                    case .found(let url):
                        guard busy, !Task.isCancelled else { return }
                        let result = await AppControl.open(url, hidden:screenExclusions)
                        if result.status == .done { dock?.closeHome(); finish("") }
                        else { finish(result.text ?? "Couldn’t open the app.") }
                    }
                case .unknown, .folder, .downloads, .capture, .read, .readImage:
                    finish("")
            }
        }
    }
}
