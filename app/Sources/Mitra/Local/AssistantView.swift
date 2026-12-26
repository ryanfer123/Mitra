import MitraCore
import SwiftUI

struct AssistantView: View {
    @ObservedObject var model: LocalCommands
    @ObservedObject private var answers: AnswerSession
    init(model: LocalCommands) {
        self.model = model
        self.answers = model.answers
    }
    @Environment(\.isStill) private var isStill
    @AppStorage(QuickAccess.key) private var shortcuts = QuickAccess()
    @State private var hovered: String?
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let accent = MitraMark.accent

    @Environment(\.colorSchemeContrast) private var contrast

    private var showTools: Bool { !answers.visible && model.message.isEmpty }
    private var hasQuery: Bool { !model.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var active: Bool { model.listening || model.activeLine != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            composer
            if showTools && !active && !model.busy && !hasQuery {
                examples.transition(.opacity)
            }
            if answers.visible {
                HStack(spacing: 10) {
                    Image(systemName: "bubble.left.and.bubble.right").foregroundStyle(accent)
                    Text(answers.card.title.isEmpty ? answers.card.question : answers.card.title)
                        .lineLimit(1).help(answers.card.question)
                    Spacer()
                    Button("New chat") { answers.close(); model.query = ""; focused = true }
                        .foregroundStyle(accent).frame(minHeight: 27)
                }.font(.system(size: 13, weight: .medium))
            } else if !model.message.isEmpty {
                result
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .tint(accent)
        .colorScheme(.dark)
        .animation(reduceMotion ? nil : .easeOut(duration: 0.2), value: model.message.isEmpty)
        .onChange(of: model.listening) { _, active in
            if !active { focused = true }
        }
        .task(id: model.focus) {
            // Let AppKit finish assigning the panel’s initial first responder.
            try? await Task.sleep(for: .milliseconds(90))
            guard !Task.isCancelled, NSApp.keyWindow is DockPanel, !model.busy else { return }
            focused = true
        }
    }

    private var examples: some View {
        HStack(spacing: 8) {
            ForEach(LessonPreview.allCases, id: \.self) { lesson in
                let highlight = hovered == lesson.title
                Button { model.run(lesson.prompt) } label: {
                    HStack(spacing: 10) {
                        lesson.illustration
                            .scaleEffect(highlight && !reduceMotion ? 1.045 : 1)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(lesson.title).font(.system(size: 13, weight: .medium))
                            Text(lesson.detail).font(.system(size: 12))
                                .foregroundStyle(highlight ? accent : .white.opacity(0.68))
                        }.lineLimit(1).minimumScaleFactor(0.9)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(6)
                    .background(.white.opacity(highlight ? 0.085 : 0), in: RoundedRectangle(cornerRadius: 12))
                    .contentShape(Rectangle())
                }
                .help(lesson.prompt)
                .accessibilityLabel(lesson == .cycle ? "Water cycle quiz" : lesson.title)
                .accessibilityHint(lesson.prompt)
                .onHover { inside in
                    if inside { hovered = lesson.title } else if highlight { hovered = nil }
                }
                .animation(reduceMotion || isStill ? nil : .easeOut(duration: 0.16), value: highlight)
            }
        }
        .padding(.horizontal,-5)
    }

    private var voiceStatus: some View {
                HStack(spacing: 5) {
                    if active {
                        Image(systemName: "waveform")
                            .symbolEffect(.variableColor, isActive: !reduceMotion)
                        Text(model.listening ? "Listening" : "Speaking")
                    } else if model.cloud?.useHosted == true && !answers.screenSession {
                        Label("Hosted Sarvam", systemImage: "cloud").foregroundStyle(accent)
                    } else if answers.screenSession {
                        Label("Screen text on this Mac", systemImage: "lock").foregroundStyle(accent)
                    } else if model.startingVoice {
                        Image(systemName: "desktopcomputer").foregroundStyle(accent)
                        Text(model.startupDelayed ? "On this Mac" : "Local tools ready")
                    } else if model.holdAvailable {
                        HStack(spacing: 4) {
                            Text("Hold")
                            KeyCap("⌃")
                            KeyCap("⌥")
                            Text("to talk")
                        }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("Hold Control and Option to talk")
                    } else {
                        Text(model.hint)
                    }
                }
                .font(.system(size: 12, weight: .medium))
                .lineLimit(1)
                .foregroundStyle(active ? accent : .white.opacity(0.74))
                .accessibilityElement(children: .combine)
    }

    private var composer: some View {
        let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        return VStack(spacing: 5) {
            inputRow
                .background(shape.fill(Color(red: 0.139, green: 0.155, blue: 0.199)))
                .overlay(shape.strokeBorder(
                    focused ? accent : .white.opacity(contrast == .increased ? 0.7 : 0.38),
                    lineWidth: focused || contrast == .increased ? 1.5 : 1
                ).allowsHitTesting(false))
            if model.draftNeedsHelper {
                launchNotice(model.startingVoice
                    ? "Not sent. Your question will stay here while Sarvam connects."
                    : "Sarvam is ready. Press Return to send your question.")
            } else if model.startupDelayed && showTools && !active && model.cloud?.useHosted != true {
                launchNotice("Sarvam is taking longer than usual. Lessons and Mac tools are available.")
            }
            if showTools { tools }
        }
        .animation(reduceMotion || isStill ? nil : .easeOut(duration: 0.16), value: focused)
        .disabled(model.busy)
    }

    private func launchNotice(_ text: String) -> some View {
        Label(text, systemImage: model.startingVoice ? "clock" : "checkmark.circle")
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.white.opacity(0.83))
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4).padding(.top, 5)
    }

    private var inputRow: some View {
        let hint = answers.visible && !answers.card.hosted ? "Ask about this answer…" : "Ask anything…"
        return HStack(spacing: 8) {
            if isStill {
                // ImageRenderer cannot paint the AppKit field editor.
                Text(model.query.isEmpty ? hint : model.query)
                    .font(.system(size: 18))
                    .foregroundStyle(.white.opacity(model.query.isEmpty ? 0.68 : 1))
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                TextField(hint, text: $model.query, prompt: Text(hint).foregroundColor(.white.opacity(0.68)))
                    .focused($focused).textFieldStyle(.plain).font(.system(size: 18))
                    .onSubmit { submit() }
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .contentShape(Rectangle())
                    .onTapGesture { focused = true }
            }
            if !hasQuery && !model.busy { voiceStatus }
            if model.busy {
                ProgressView().controlSize(.small).frame(width: 36)
                    .accessibilityLabel("Working")
            } else {
                if !model.query.isEmpty && !model.listening {
                    Button { model.query = ""; focused = true } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.white.opacity(0.68))
                            .frame(width: 26, height: 32).contentShape(Rectangle())
                    }.accessibilityLabel("Clear command").help("Clear command")
                }
                if hasQuery && !model.listening {
                    let waiting = model.draftNeedsHelper && model.startingVoice
                    Button(action: submit) { actionIcon("arrow.up") }
                        .disabled(waiting)
                        .opacity(waiting ? 0.5 : 1)
                        .accessibilityLabel(waiting ? "Waiting for Sarvam" : "Ask Mitra")
                        .help(waiting ? "Edit your question or wait for Sarvam" : "Ask Mitra (Return)")
                } else {
                    Button { model.dictate() } label: {
                        actionIcon(model.listening ? "stop.fill" : "mic.fill")
                    }
                    .accessibilityLabel(model.listening ? "Stop dictation" : "Dictate a question")
                    .help(model.listening ? "Stop dictation" : "Dictate in English, then press Return")
                    .contextMenu {
                        Button("Test microphone with spoken sample") { model.dictate(testing: true) }
                    }
                }
            }
        }
        .padding(.leading, 16).padding(.trailing, 9)
        .frame(height: 60)
    }

    private func actionIcon(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .contentTransition(.symbolEffect(.replace))
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(MitraMark.surface)
            .frame(width: 38, height: 38)
            .background(model.listening ? MitraMark.teal : accent, in: Circle())
            .contentShape(Circle())
    }

    private var tools: some View {
        HStack(spacing: 0) {
            ForEach(shortcuts.actions, id: \.self) { action in
                shortcut(action)
                Spacer(minLength: 2)
            }
            Menu {
                if !shortcuts.actions.contains(.mac) {
                    Menu("Cowork", systemImage: "square.grid.2x2") { CoworkMenu(compose: compose) }
                }
                menuButton(.document, "Read a document…")
                if !shortcuts.actions.contains(.timer), model.focusTimer != nil {
                    Menu("Focus timer", systemImage: "timer") { timerChoices }
                }
                if shortcuts.actions.contains(where: { ![.mac, .document, .timer].contains($0) }) {
                    Divider()
                }
                Menu("Files and screen", systemImage: "macwindow") {
                    menuButton(.folder, "Scan folder…")
                    menuButton(.capture)
                    menuButton(.clipboard)
                    menuButton(.downloads)
                    menuButton(.image, "Read text in copied image")
                    menuButton(.window, "Explain a window…")
                    menuButton(.screen)
                    Button("Point to text on screen…", systemImage: "text.viewfinder") { compose("Point to ") }
                }
                Menu("Language and lessons", systemImage: "book") {
                    Button("Water cycle quiz", systemImage: "cloud.rain") { model.run("Show the water cycle") }
                    Button("जल चक्र हिन्दी में", systemImage: "cloud.rain") { model.run("Show the water cycle in Hindi") }
                    menuButton(.translate, "Translate a phrase…")
                    menuButton(.guide, "Make a visual guide…")
                    Button("How do rainbows form?", systemImage: "rainbow") { model.run("Explain visually how a rainbow forms") }
                }
                Menu("3D models", systemImage: "cube") {
                    Button("Electric motor cutaway", systemImage: "bolt") { model.run("Draw a 3D electric motor") }
                    Button("Earth and Moon", systemImage: "moon.stars") { model.run("Show the Moon orbiting Earth in 3D") }
                    Button("Water molecule", systemImage: "atom") { model.run("Draw a 3D water molecule") }
                    Button("Methane molecule", systemImage: "atom") { model.run("Draw a 3D methane molecule") }
                    Button("Carbon dioxide molecule", systemImage: "atom") { model.run("Draw a 3D carbon dioxide molecule") }
                    Button("Saturn in 3D", systemImage: "globe") { model.run("Saturn") }
                }
                if model.useCloud() && model.cloud?.useHosted != true {
                    Menu("Quick tools", systemImage: "wrench.and.screwdriver") {
                        Button("Convert units…", systemImage: "ruler") { compose("Convert 32 degrees Celsius to Fahrenheit") }
                        Button("Compare local times…", systemImage: "clock") { compose("Compare times in Mumbai, London and New York") }
                        Button("Identify a language…", systemImage: "character.magnify") { compose("What language is this: तुम्ही कसे आहात?") }
                    }
                }
                Menu("Examples", systemImage: "text.bubble") {
                    menuButton(.weather, "Weather forecast…")
                    Button("Chart monthly sales…", systemImage: "chart.bar") { compose("Chart sales: Jan 32, Feb 48, Mar 41, Apr 67") }
                    Button("Compare fruit in Hindi…", systemImage: "tablecells") {
                        compose("Compare apples and oranges by taste and texture in a table. Explain in Hindi.")
                    }
                    Button("Plan a Tokyo trip…", systemImage: "map") { compose("Plan four days in Tokyo with a map and photos for each day.") }
                    Button("Compare trains and flights", systemImage: "airplane") { model.run("Compare trains and flights for a weekend trip.") }
                }
                if let cloud = model.cloud, !cloud.examples.isEmpty {
                    Menu("Shared library", systemImage: "books.vertical") {
                        ForEach(cloud.examples.prefix(7)) { example in
                            Button(example.title) { compose(example.prompt) }
                        }
                        if cloud.examples.count > 7 {
                            Menu("Show more") {
                                ForEach(cloud.examples.dropFirst(7)) { example in
                                    Button(example.title) { compose(example.prompt) }
                                }
                            }
                        }
                    }
                }
            } label: {
                Label("More", systemImage: "ellipsis.circle")
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(accent)
            }
            .menuStyle(.borderlessButton).fixedSize().help("Browse tools and examples")
        }
        .padding(.horizontal, 1).frame(height: 36)
    }

    private func compose(_ text: String) {
        model.query = text
        focused = true
    }

    private func submit() {
        guard hasQuery, !model.busy, !model.listening,
              !(model.draftNeedsHelper && model.startingVoice) else { return }
        model.run(model.query)
    }

    @ViewBuilder private var timerChoices: some View {
        if let clock = model.focusTimer {
            switch clock.session {
            case .idle, .finished:
                ForEach([15, 25, 45, 60], id: \.self) { minutes in
                    Button("Focus for \(minutes) minutes") { model.run("Focus for \(minutes) minutes") }
                }
            case .running, .paused:
                Button(clock.session.concentrating ? "Pause focus" : "Resume focus") {
                    model.run(clock.session.concentrating ? "Pause focus" : "Resume focus")
                }
                Button("End focus") { model.run("End focus") }
            }
        }
    }

    @ViewBuilder private func menuButton(_ action: QuickAction, _ title: String? = nil) -> some View {
        if !shortcuts.actions.contains(action) {
            Button(title ?? action.label.title, systemImage: action.label.symbol) { perform(action) }
        }
    }

    private func shortcut(_ action: QuickAction) -> some View {
        let title = action.label.title
        let label = QuickAccessLabel(action: action, highlighted: hovered == title)
        return Group {
            if action == .mac {
                Menu { CoworkMenu(compose: compose) } label: { label }
                    .menuStyle(.borderlessButton).fixedSize()
            } else if action == .timer {
                Menu { timerChoices } label: { label }
                    .menuStyle(.borderlessButton).fixedSize()
                    .disabled(model.focusTimer == nil)
            } else {
                Button { perform(action) } label: { label }
            }
        }
        .onHover { inside in
            if inside { hovered = title } else if hovered == title { hovered = nil }
        }
        .animation(reduceMotion || isStill ? nil : .easeOut(duration: 0.14), value: hovered)
        .help(action.label.hint)
        .accessibilityLabel(title)
        .accessibilityHint(action.label.hint)
    }

    private func perform(_ action: QuickAction) {
        switch action {
        case .folder: model.startTool(.folder(nil))
        case .capture: model.startTool(.capture)
        case .clipboard: model.startTool(.clipboard)
        case .document: model.run("Read a document")
        case .mac, .timer: break // These buttons open menus.
        case .downloads:
            model.startTool(.folder(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")))
        case .image: model.startTool(.clipboardImage)
        case .window: model.explainWindow()
        case .screen: model.run("Explain my screen")
        case .translate: compose("Translate Where is the nearest station? into Hindi")
        case .guide: compose("Explain visually how a rainbow forms")
        case .weather: compose("Show me the weather in Mumbai this week")
        }
    }

    private var result: some View {
        VStack(alignment: .leading, spacing: 12) {
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(model.message).textSelection(.enabled).lineSpacing(3)
                            .font(.system(size: 14, weight: .medium))
                        ForEach(model.lesson.indices, id: \.self) { index in
                            Text(model.lesson[index]).font(.system(size: 14)).lineSpacing(2)
                                .foregroundStyle(model.activeLine == String(index) ? accent : .white.opacity(0.76))
                                .fixedSize(horizontal: false, vertical: true)
                                .id(String(index))
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: model.lesson.isEmpty && model.message.count < 90 ? 42 : 150)
                .onChange(of: model.activeLine) { _, id in
                    if let id { proxy.scrollTo(id, anchor: .center) }
                }
            }
            HStack(spacing: 18) {
                if model.activeLine == nil {
                    Button(model.lesson.isEmpty ? "Read aloud" : "Replay") { model.narrate() }
                } else {
                    Button("Stop audio") { model.stop() }
                }
                if !model.lesson.isEmpty {
                    Button("English") { model.playLesson(hindi: false) }
                    Button("हिन्दी") { model.playLesson(hindi: true) }
                }
                Spacer()
                Button("Clear") { model.stop(); model.finish("") }
            }.font(.system(size: 13, weight: .semibold)).foregroundStyle(accent).disabled(model.busy)
        }
    }
}
