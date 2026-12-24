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

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Text(answers.visible ? "Follow up" : model.message.isEmpty ? greeting : "Your answer")
                    .foregroundStyle(.white)
                    .font(.system(size: 21, weight: .semibold, design: .rounded))
                    .lineLimit(1).minimumScaleFactor(0.8)
                Spacer()
                if model.activeLine != nil || model.listening {
                    Image(systemName: "waveform")
                        .symbolEffect(.variableColor, isActive: !reduceMotion)
                    Text(model.listening ? "Listening" : "Speaking")
                } else if model.startingVoice {
                    Image(systemName: "waveform").foregroundStyle(amber)
                    Text("Starting Sarvam…")
                } else if model.holdAvailable {
                    Text("Hold")
                    KeyCap("⌃")
                    KeyCap("⌥")
                    Text("to talk")
                } else {
                    Text(model.hint)
                }
            }
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(model.activeLine != nil || model.listening ? amber : .white.opacity(0.75))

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
            } else if model.message.isEmpty {
                HStack(spacing: 0) {
                    shortcut("Scan folder", "folder")
                    Spacer()
                    shortcut("Capture text", "text.viewfinder")
                    Spacer()
                    shortcut("Read clipboard", "speaker.wave.2")
                    Spacer()
                    Menu {
                        Button("How do rainbows form?") { model.run("How do rainbows form? Explain in three steps.") }
                        Button("Compare trains and flights") { model.run("Compare trains and flights for a weekend trip.") }
                        Divider()
                        Button("Chart monthly sales") {
                            model.query = "Chart sales: Jan 32, Feb 48, Mar 41, Apr 67"
                            focused = true
                        }
                        Button("Compare fruit in Hindi") {
                            model.query = "Compare apples and oranges by taste and texture in a table. Explain in Hindi."
                            focused = true
                        }
                        Button("Plan a Tokyo trip") {
                            model.query = "Plan four days in Tokyo with a map and photos for each day."
                            focused = true
                        }
                        Divider()
                        Button("Explain a window…") { model.explainWindow() }
                        Button("Explain my screen on this Mac") { model.run("Explain my screen") }
                        Button("Point to text on screen…") { model.query = "Point to "; focused = true }
                        Button("Electric motor cutaway") { model.run("Draw a 3D electric motor") }
                        Button("Water molecule") { model.run("Draw a 3D water molecule") }
                        Button("Saturn in 3D") { model.run("Saturn") }
                    } label: {
                        Label("Visuals", systemImage: "cube")
                            .font(.system(size: 12, weight: .semibold)).foregroundStyle(amber)
                    }.menuStyle(.borderlessButton).fixedSize().help("Try a visual question")
                }
            } else {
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
        HStack(spacing: 12) {
            let hint = answers.visible ? "Ask about this answer…" : "Ask anything…"
            if isStill {
                // ImageRenderer cannot paint the AppKit field editor.
                Text(model.query.isEmpty ? hint : model.query)
                    .font(.system(size: 16))
                    .foregroundStyle(.white.opacity(model.query.isEmpty ? 0.55 : 1))
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                TextField(hint, text: $model.query, prompt: Text(hint).foregroundColor(.white.opacity(0.62)))
                    .focused($focused).textFieldStyle(.plain).font(.system(size: 16))
                    .onSubmit { submit() }
            }
            if model.busy {
                ProgressView().controlSize(.small)
            } else if model.query.isEmpty || model.listening {
                Button { model.dictate() } label: {
                    Image(systemName: model.listening ? "stop.fill" : "waveform")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.black)
                        .frame(width: 35, height: 35)
                        .background(LinearGradient(colors: [Color(red: 1, green: 0.84, blue: 0.66), MitraMark.orange],
                                                   startPoint: .topLeading, endPoint: .bottomTrailing), in: Circle())
                        .shadow(color: MitraMark.orange.opacity(model.listening ? 0.55 : 0.22), radius: 8)
                }
                .accessibilityLabel(model.listening ? "Stop dictation" : "Dictate a question")
                .help("Dictate in English, then press Return")
                .contextMenu {
                    Button("Test microphone with spoken sample") { model.dictate(testing: true) }
                }
            } else {
                Button { model.query = ""; focused = true } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(.white.opacity(0.45))
                }.accessibilityLabel("Clear command")
                Button(action: submit) {
                    Image(systemName: "arrow.up")
                        .font(.system(size: 17, weight: .bold)).foregroundStyle(.black)
                        .frame(width: 35, height: 35).background(amber, in: Circle())
                }.accessibilityLabel("Ask Mitra")
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.16), value: model.query.isEmpty)
        .padding(.leading, 15).padding(.trailing, 8)
        .frame(height: 52)
        .background {
            let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
            shape.fill(.white.opacity(0.09))
            shape.fill(RadialGradient(colors: [MitraMark.orange.opacity(focused ? 0.16 : 0.06), .clear],
                                      center: .trailing, startRadius: 0, endRadius: 160))
            shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.15), .white.opacity(0.10),
                                                        amber.opacity(focused ? 0.64 : 0.20)],
                                             startPoint: .leading, endPoint: .trailing))
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: focused)
        .disabled(model.busy)
    }

    private func submit() {
        guard !model.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        model.run(model.query)
    }

    private func shortcut(_ title: String, _ symbol: String) -> some View {
        Button { model.run(title) } label: {
            HStack(spacing: 5) {
                Image(systemName: symbol).font(.system(size: 12, weight: .medium))
                    .foregroundStyle(hovered == title ? amber : .white.opacity(0.64))
                Text(title).font(.system(size: 12, weight: .medium)).lineLimit(1)
            }
            .foregroundStyle(.white.opacity(hovered == title ? 1 : 0.75))
            .padding(.horizontal, 4).frame(height: 27)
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
                    Button("English") { model.playSaturn(hindi: false) }
                    Button("हिन्दी") { model.playSaturn(hindi: true) }
                }
                Spacer()
                Button("Clear") { model.stop(); model.finish("") }
            }.font(.system(size: 13, weight: .semibold)).foregroundStyle(amber).disabled(model.busy)
        }
    }
}
