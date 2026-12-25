import SwiftUI

struct AssistantView: View {
    @ObservedObject var model: LocalCommands
    let greeting: String
    @ObservedObject private var answers: AnswerSession
    init(model: LocalCommands, greeting: String) {
        self.model = model
        self.greeting = greeting
        self.answers = model.answers
    }
    @Environment(\.isStill) private var isStill
    @State private var hovered: String?
    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private let amber = Color(red: 1, green: 0.69, blue: 0.42)

    @Environment(\.colorSchemeContrast) private var contrast

    private var showTools: Bool { !answers.visible && model.message.isEmpty }
    private var hasQuery: Bool { !model.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    private var active: Bool { model.listening || model.activeLine != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text(answers.visible ? (answers.card.hosted ? "New question" : "Follow up") : model.message.isEmpty ? greeting : "Your answer")
                    .foregroundStyle(.white)
                    .font(.system(size: 21, weight: .semibold)).tracking(-0.4)
                    .lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 6)
                HStack(spacing: 5) {
                    if active {
                        Image(systemName: "waveform")
                            .symbolEffect(.variableColor, isActive: !reduceMotion)
                        Text(model.listening ? "Listening" : "Speaking")
                    } else if model.cloud?.useHosted == true && !answers.screenSession {
                        Label("Hosted Sarvam", systemImage: "cloud").foregroundStyle(amber)
                    } else if answers.screenSession {
                        Label("Screen text · On Mac", systemImage: "lock").foregroundStyle(amber)
                    } else if model.startingVoice {
                        Image(systemName: "waveform").foregroundStyle(amber)
                        Text("Starting Sarvam…")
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
                }.fixedSize().layoutPriority(1)
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(active ? amber : .white.opacity(0.78))

            composer
            if answers.visible {
                HStack(spacing: 10) {
                    Image(systemName: "bubble.left.and.bubble.right").foregroundStyle(amber)
                    Text(answers.card.title.isEmpty ? answers.card.question : answers.card.title)
                        .lineLimit(1).help(answers.card.question)
                    Spacer()
                    Button("New chat") { answers.close(); model.query = ""; focused = true }
                        .foregroundStyle(amber).frame(minHeight: 27)
                }.font(.system(size: 13, weight: .medium))
            } else if !model.message.isEmpty {
                result
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(.white)
        .tint(amber)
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

    private var composer: some View {
        let shape = RoundedRectangle(cornerRadius: 19, style: .continuous)
        return VStack(spacing: 0) {
            inputRow
            if showTools {
                Rectangle().fill(.white.opacity(contrast == .increased ? 0.4 : 0.10))
                    .frame(height: 1).padding(.horizontal, 13)
                tools
            }
        }
        .background {
            shape.fill(LinearGradient(colors: [Color(white: 0.155), Color(white: 0.095)],
                                      startPoint: .top, endPoint: .bottom))
            shape.fill(RadialGradient(colors: [amber.opacity(focused ? 0.10 : 0.04), .clear],
                                      center: .topTrailing, startRadius: 0, endRadius: 130))
            shape.strokeBorder(focused ? amber.opacity(contrast == .increased ? 1 : 0.55)
                                       : .white.opacity(contrast == .increased ? 0.65 : 0.18),
                               lineWidth: contrast == .increased ? 2 : 1)
        }
        .animation(reduceMotion || isStill ? nil : .easeOut(duration: 0.16), value: focused)
        .disabled(model.busy)
    }

    private var inputRow: some View {
        let hint = answers.visible && !answers.card.hosted ? "Ask about this answer…" : "Ask anything…"
        return HStack(spacing: 8) {
            if isStill {
                // ImageRenderer cannot paint the AppKit field editor.
                Text(model.query.isEmpty ? hint : model.query)
                    .font(.system(size: 17))
                    .foregroundStyle(.white.opacity(model.query.isEmpty ? 0.68 : 1))
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                TextField(hint, text: $model.query, prompt: Text(hint).foregroundColor(.white.opacity(0.68)))
                    .focused($focused).textFieldStyle(.plain).font(.system(size: 17))
                    .onSubmit { submit() }
                    .frame(maxWidth: .infinity, minHeight: 38)
                    .contentShape(Rectangle())
                    .onTapGesture { focused = true }
            }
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
                    Button(action: submit) { actionIcon("arrow.up") }
                        .accessibilityLabel("Ask Mitra").help("Ask Mitra (Return)")
                } else {
                    Button { model.dictate() } label: {
                        actionIcon(model.listening ? "stop.fill" : "waveform")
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
        .frame(height: 54)
    }

    private func actionIcon(_ symbol: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(.black)
            .frame(width: 36, height: 36)
            .background(LinearGradient(colors: [Color(red: 1, green: 0.84, blue: 0.66), amber],
                                       startPoint: .top, endPoint: .bottom), in: Circle())
            .shadow(color: amber.opacity(model.listening ? 0.42 : 0.12), radius: 7)
            .contentShape(Circle())
    }

    private var tools: some View {
        HStack(spacing: 0) {
            shortcut("Scan folder", "folder")
            Spacer(minLength: 2)
            shortcut("Capture text", "text.viewfinder")
            Spacer(minLength: 2)
            shortcut("Read clipboard", "speaker.wave.2")
            Spacer(minLength: 2)
            Menu {
                Section("Interactive 3D") {
                    Button("Electric motor cutaway") { model.run("Draw a 3D electric motor") }
                    Button("Earth and Moon") { model.run("Show the Moon orbiting Earth in 3D") }
                    Button("Water molecule") { model.run("Draw a 3D water molecule") }
                    Button("Methane molecule") { model.run("Draw a 3D methane molecule") }
                    Button("Carbon dioxide molecule") { model.run("Draw a 3D carbon dioxide molecule") }
                    Button("Saturn in 3D") { model.run("Saturn") }
                }
                Section("On this Mac") {
                    Button("Explain a window…") { model.explainWindow() }
                    Button("Explain my screen") { model.run("Explain my screen") }
                    Button("Point to text on screen…") { compose("Point to ") }
                }
                if let cloud = model.cloud, !cloud.examples.isEmpty {
                    Section("Shared library") {
                        ForEach(cloud.examples) { example in
                            Button(example.title) { compose(example.prompt) }
                        }
                    }
                }
                Section("Explore") {
                    Button("Chart monthly sales…") { compose("Chart sales: Jan 32, Feb 48, Mar 41, Apr 67") }
                    Button("Compare fruit in Hindi…") {
                        compose("Compare apples and oranges by taste and texture in a table. Explain in Hindi.")
                    }
                    Button("Plan a Tokyo trip…") { compose("Plan four days in Tokyo with a map and photos for each day.") }
                    Button("How do rainbows form?") { model.run("How do rainbows form? Explain in three steps.") }
                    Button("Compare trains and flights") { model.run("Compare trains and flights for a weekend trip.") }
                }
            } label: {
                Label("Visuals", systemImage: "cube")
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(amber)
            }
            .menuStyle(.borderlessButton).fixedSize().help("Explore 3D models, screen tools and examples")
        }
        .padding(.horizontal, 9).frame(height: 37)
    }

    private func compose(_ text: String) {
        model.query = text
        focused = true
    }

    private func submit() {
        guard hasQuery, !model.busy, !model.listening else { return }
        model.run(model.query)
    }

    private func shortcut(_ title: String, _ symbol: String) -> some View {
        Button { model.run(title) } label: {
            HStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 12, weight: .medium))
                    .foregroundStyle(hovered == title ? amber : .white.opacity(0.76))
                Text(title).font(.system(size: 12, weight: .medium)).lineLimit(1)
            }
            .foregroundStyle(.white.opacity(hovered == title ? 1 : 0.86))
            .padding(.horizontal, 4).frame(height: 29)
            .background(.white.opacity(hovered == title ? 0.10 : 0), in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
        }
        .onHover { inside in
            if inside { hovered = title } else if hovered == title { hovered = nil }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: hovered)
        .disabled(model.busy)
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
                                .foregroundStyle(model.activeLine == String(index) ? amber : .white.opacity(0.76))
                                .fixedSize(horizontal: false, vertical: true)
                                .id(String(index))
                        }
                        ForEach(model.groups) { group in
                            DisclosureGroup {
                                ForEach(group.files, id: \.self) { url in
                                    Button(url.lastPathComponent) {
                                        NSWorkspace.shared.activateFileViewerSelecting([url])
                                    }.lineLimit(1).help("Show in Finder")
                                }
                            } label: {
                                HStack {
                                    Text("\(group.id) · \(group.files.count)")
                                    Spacer()
                                    ProgressView(value: Double(group.bytes),
                                                 total: Double(max(1, model.groups.first?.bytes ?? 1)))
                                        .frame(width: 148)
                                    Text(ByteCountFormatter.string(fromByteCount: group.bytes, countStyle: .file))
                                        .monospacedDigit().frame(width: 90, alignment: .trailing)
                                }.foregroundStyle(model.activeLine == group.id ? amber : .white)
                            }.id(group.id)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }
                .frame(height: model.groups.isEmpty && model.lesson.isEmpty && model.message.count < 90 ? 42 : 150)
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
                if model.hasCapture {
                    Button("Explain on Mac") { model.explainLocally(model.message) }
                }
                if !model.lesson.isEmpty {
                    Button("English") { model.playLesson(hindi: false) }
                    Button("हिन्दी") { model.playLesson(hindi: true) }
                }
                Spacer()
                Button("Clear") { model.stop(); model.finish("") }
            }.font(.system(size: 13, weight: .semibold)).foregroundStyle(amber).disabled(model.busy)
        }
    }
}
