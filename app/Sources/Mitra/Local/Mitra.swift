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
    @Published private(set) var hasCapture = false
    weak var cloud: MitraCloud?
    var useCloud: () -> Bool = { false }
    @Published var query = ""
    @Published var message = ""
    @Published var groups: [FileGroup] = []
    @Published var listening = false
    @Published var inputLevel: Float = 0
    @Published var prompt = "Starting microphone…"
    private enum InputMode { case button, held, released }
    private var inputMode: InputMode = .button
    private var inputID = UUID()
    private let testSpeaker = AVSpeechSynthesizer()
    private var ready = false
    private var finalReceived = false
    @Published var activeLine: String?
    @Published var busy = false
    @Published var focus = UUID()
    @Published var startingVoice = false
    var canListenDuringStartup: Bool { startingVoice && Voice.canDictate }
    @Published var holdAvailable = false
    @Published var hint = "⌥ Space"
    private var capturing = false

    func start(in dock: DockPanel) {
        self.dock = dock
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
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            guard let context else { return noErr }
            let owner = Unmanaged<LocalCommands>.fromOpaque(context).takeUnretainedValue()
            Task { @MainActor in owner.toggle() }
            return noErr
        }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), nil)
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
            if !event.isARepeat { self?.toggle() }
            return nil
        }
        show()
    }

    func show() {
        guard let dock else { return }
        dock.openHome()
        dock.makeKeyAndOrderFront(nil)
        focus = UUID()
    }

    func toggle() {
        guard !capturing, let dock else { return }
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
        groups = []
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
        dock?.closeHome()
        if groups.isEmpty {
            voice.speak([("text", message)])
        } else {
            voice.speak(groups.map { group in
                let size = ByteCountFormatter.string(fromByteCount: group.bytes, countStyle: .file)
                return (group.id, "\(group.id). \(group.files.count) files, using \(size).")
            })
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
        Task {
            // Allow the final hardware buffer to arrive, then flush recognition.
            try? await Task.sleep(for: .milliseconds(120))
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

    func dictate(hold: Bool = false, testing: Bool = false) {
        guard !busy else { return }
        if listening && !hold { finishDictation(); return }
        stop()
        let id = inputID
        inputMode = hold ? .held : .button
        finalReceived = false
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
                    self.finish("\(mic) · \(partials) live updates\n\(result)")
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

    func finish(_ text: String, files: [FileGroup] = []) {
        if !lesson.isEmpty { scene.closeAll() }
        lesson = []
        offlineLesson = nil
        hasCapture = false
        groups = files
        message = text
        busy = false
        if capturing || !files.isEmpty { show() }
        capturing = false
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

    func explainLocally(_ text: String) {
        stop()
        answers.close()
        let screen = dock?.screen
        finish("")
        dock?.closeHome()
        answers.ask("Explain this screen", read: true, screen: screen, screenText: String(text.prefix(3600)))
    }

    func run(_ input: String, spoken: Bool = false) {
        guard !busy else { return }
        stop()
        if input.trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
            .range(of: #"^(?:please )?(?:(?:how (?:do|can) i|help me) (?:change|switch|choose) (?:your|mitra['’]s|the) voice|(?:show|open)(?: me)? (?:the )?(?:mitra['’]s? )?voice settings)$"#, options: [.regularExpression, .caseInsensitive]) != nil {
            answers.close()
            query = ""
            finish("")
            onVoiceGuide()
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
        if case .unknown = Command(input) {
            query = ""
            finish("")
            let hosted = cloud?.useHosted == true ? cloud : nil
            if (hosted != nil || !useCloud()), let (lesson, hindi) = OfflineLesson.match(input) {
                answers.close()
                offlineLesson = lesson
                playLesson(hindi: hindi)
                return
            }
            let screen = dock?.screen
            dock?.closeHome()
            let localQuestion = startingVoice && answers.canAnswerDuringStartup(input)
            if hosted == nil && !answers.screenSession && !localQuestion && useCloud() && ChartRequest(input) == nil {
                answers.close()
                dock?.actions.reply(input)
            } else {
                indicate(.thinking)
                answers.ask(input, read: spoken, screen: screen, hosted: hosted)
            }
            return
        }
        answers.close()
        busy = true
        query = ""
        Task {
            do {
                switch Command(input) {
                case .saturn(let hindi):
                    offlineLesson = nil
                    playLesson(hindi: hindi)
                case .open(let name):
                    guard let url = Desktop.app(named: name) else {
                        finish("Couldn’t find “\(name)”. Use the app’s full name, like Open Safari.")
                        return
                    }
                    let app = try await NSWorkspace.shared.openApplication(at: url, configuration: .init())
                    dock?.closeHome()
                    finish("")
                    app.activate()
                case .folder, .downloads:
                    var url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
                    if case .folder = Command(input) {
                        let picker = NSOpenPanel()
                        picker.canChooseDirectories = true
                        picker.canChooseFiles = false
                        picker.prompt = "Scan folder"
                        guard picker.runModal() == .OK, let selection = picker.url else { finish(""); return }
                        url = selection
                    }
                    let files = try await Desktop.scan(url)
                    let count = files.reduce(0) { $0 + $1.files.count }
                    finish("\(url.lastPathComponent) · \(count) files at top level", files: files)
                case .capture:
                    capturing = true
                    dock?.closeHome()
                    try await Task.sleep(for: .milliseconds(480))
                    let text = try await Desktop.capture()
                    finish(text)
                    hasCapture = !text.hasPrefix("Capture cancelled") && !text.hasPrefix("No text found.")

                case .read:
                    guard let text = NSPasteboard.general.string(forType: .string), !text.isEmpty else {
                        finish("Copy some text first.")
                        return
                    }
                    finish(text)
                    narrate()
                case .unknown:
                    finish("")
                }
            } catch { finish(error.localizedDescription); show() }
        }
    }
}
