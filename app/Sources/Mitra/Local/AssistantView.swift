import MitraCore
import SwiftUI

struct AssistantView: View {
    @ObservedObject var model: LocalCommands
    @ObservedObject private var answers: AnswerSession
    let newChat: () -> Void
    init(model: LocalCommands, newChat: @escaping () -> Void) {
        self.newChat = newChat
        self.model = model
        self.answers = model.answers
    }
    @Environment(\.isStill) private var isStill
    @AppStorage(QuickAccess.key) private var shortcuts = QuickAccess()
    @State private var hovered: String?
    @State private var choosingDuration = false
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
            if answers.visible {
                HStack(spacing: 10) {
                    Image(systemName: "bubble.left.and.bubble.right").foregroundStyle(accent)
                    Text(answers.card.title.isEmpty ? answers.card.question : answers.card.title)
                        .lineLimit(1).help(answers.card.question)
                    Spacer()
                    Button("New chat", action: newChat)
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

    private var voiceStatus: some View {
                HStack(spacing: 5) {
                    if active {
                        Image(systemName: "waveform")
                            .symbolEffect(.variableColor, isActive: !reduceMotion)
                        Text(model.listening ? "Listening" : "Speaking")
                    } else if answers.screenSession {
                        Label("Sarvam · shared text", systemImage: "lock").foregroundStyle(accent)
                    } else if model.startingVoice {
                        Image(systemName: "desktopcomputer").foregroundStyle(accent)
                        Text(model.sarvamSettings?.loadingAccounts == true ? "Waiting for Keychain" : "Connecting to Sarvam")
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

    private var waitingForDirectVoice: Bool {
        model.draftNeedsHelper && model.startingVoice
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
                launchNotice(waitingForDirectVoice
                    ? "Not sent. Your question stays here while voice settings load."
                    : "Press Return to submit your question.")
            } else if model.startupDelayed && showTools && !active {
                launchNotice(model.sarvamSettings?.loadingAccounts == true
                    ? "Check for a macOS Keychain prompt for Mitra."
                    : "Waiting for Sarvam. You can keep typing.")
            }
            if showTools && !hasQuery && !active {
                if !isStill && model.sarvamSettings?.needsSetup == true {
                    HStack {
                        Text("Connect Sarvam to start").foregroundStyle(.white.opacity(0.8))
                        Spacer()
                        Button("Open Accounts", action:answers.onSettings).foregroundStyle(accent)
                    }.font(.system(size:13,weight:.medium)).padding(.horizontal,6).frame(minHeight:36)
                } else if choosingDuration && model.focusTimer?.session == .idle {
                    HStack(spacing: 10) {
                        Text("Focus for")
                        ForEach([15, 25, 45, 60], id: \.self) { minutes in
                            Button("\(minutes) min") {
                                choosingDuration = false
                                model.run("Focus for \(minutes) minutes")
                            }.frame(minWidth: 68, minHeight: 36).foregroundStyle(accent)
                        }
                        Spacer()
                        Button("Cancel") { choosingDuration = false }.frame(minHeight: 36)
                    }.font(.system(size: 13, weight: .medium))
                } else { tools }
            }
        }
        .animation(reduceMotion || isStill ? nil : .easeOut(duration: 0.16), value: focused)
        .disabled(model.busy)
    }

    private func launchNotice(_ text: String) -> some View {
        Label(text, systemImage: model.draftNeedsHelper && !waitingForDirectVoice ? "checkmark.circle" : "clock")
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(.white.opacity(0.83))
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4).padding(.top, 5)
    }

    private var inputRow: some View {
        let hint = answers.visible && !answers.card.hosted ? "Ask about this answer…" : "Ask anything…"
        return HStack(alignment:.bottom,spacing: 8) {
            if isStill {
                // ImageRenderer cannot paint the AppKit field editor.
                Text(model.query.isEmpty ? hint : model.query)
                    .font(.system(size: 18))
                    .foregroundStyle(.white.opacity(model.query.isEmpty ? 0.68 : 1))
                    .lineLimit(1...6)
                    .fixedSize(horizontal:false,vertical:true)
                    .frame(maxWidth: .infinity, minHeight:38, alignment: .leading)
            } else {
                TextField(hint, text: $model.query, prompt: Text(hint).foregroundColor(.white.opacity(0.68)), axis:.vertical)
                    .focused($focused).textFieldStyle(.plain).font(.system(size: 18))
                    .lineLimit(1...6)
                    .fixedSize(horizontal:false,vertical:true)
                    .onKeyPress(.return, phases:.down) { key in
                        if key.modifiers.contains(.shift), let editor = NSApp.keyWindow?.firstResponder as? NSTextView {
                            editor.insertText("\n",replacementRange:editor.selectedRange())
                            return .handled
                        }
                        guard key.modifiers.isDisjoint(with:[.control,.option,.shift]) else { return .ignored }
                        submit()
                        return .handled
                    }
                    .onSubmit { submit() }
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .contentShape(Rectangle())
                    .onTapGesture { focused = true }
            }
            if !hasQuery && !model.busy { voiceStatus.frame(height:38) }
            if model.busy {
                ProgressView().controlSize(.small).frame(width: 36)
                    .accessibilityLabel("Working")
            } else {
                if !model.query.isEmpty && !model.listening {
                    Button { model.query = ""; focused = true } label: {
                        Image(systemName: "xmark.circle.fill").foregroundStyle(.white.opacity(0.68))
                            .frame(width: 26, height: 38).contentShape(Rectangle())
                    }.accessibilityLabel("Clear command").help("Clear command")
                }
                if hasQuery && !model.listening {
                    let waiting = waitingForDirectVoice
                    Button(action: submit) { actionIcon("arrow.up") }
                        .disabled(waiting)
                        .opacity(waiting ? 0.5 : 1)
                        .accessibilityLabel(waiting ? "Waiting for voice settings" : "Ask Mitra")
                        .help(waiting ? "Edit your question or wait for voice settings" : "Ask Mitra (Return)")
                } else {
                    Button { model.dictate() } label: {
                        actionIcon(model.listening ? "stop.fill" : "mic.fill")
                    }
                    .accessibilityLabel(model.listening ? "Stop dictation" : "Dictate a question")
                    .help(model.listening ? "Stop dictation" : "Dictate with Sarvam, then press Return")
                    .contextMenu {
                        Button("Test Sarvam dictation") { model.dictate(testing: true) }
                    }
                }
            }
        }
        .padding(.leading, 16).padding(.trailing, 9)
        .padding(.vertical,11)
        .frame(minHeight: 60)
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
            ForEach(shortcuts.actions.filter { $0 != .timer || model.focusTimer?.session == .idle }, id: \.self) { action in
                shortcut(action)
                Spacer(minLength: 2)
            }
            Button {
                model.dictate(cowork: true)
            } label: {
                CoworkLabel(highlighted: hovered == "Cowork")
            }
            .disabled(hasQuery || model.listening)
            .opacity(hasQuery || model.listening ? 0.55 : 1)
            .onHover { inside in
                if inside { hovered = "Cowork" } else if hovered == "Cowork" { hovered = nil }
            }
            .help(hasQuery ? "Press Return to run your task" : "Speak a task. Click Stop to run it.")
            .accessibilityLabel("Cowork")
            .accessibilityHint("Speak a task, then click Stop to run it.")
        }
        .padding(.horizontal, 1).frame(height: 36)
    }

    private func compose(_ text: String) {
        model.query = text
        focused = true
    }

    private func submit() {
        guard hasQuery, !model.busy, !model.listening,
              !waitingForDirectVoice else { return }
        model.run(model.query)
    }

    private func shortcut(_ action: QuickAction) -> some View {
        let title = action.label.title
        let label = QuickAccessLabel(action: action, highlighted: hovered == title)
        return Button { perform(action) } label: { label }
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
        case .timer: choosingDuration = true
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
                if model.message == SarvamClient.connect {
                    Button("Open Accounts",action:answers.onSettings)
                } else if model.activeLine == nil {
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
