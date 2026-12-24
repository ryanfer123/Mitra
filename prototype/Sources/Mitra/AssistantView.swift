import SwiftUI

struct AssistantView: View {
    @ObservedObject var model: Delegate
    @FocusState private var focused: Bool
    private let mint = Color(red: 0.54, green: 0.95, blue: 0.79)

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                Image(systemName: "waveform").foregroundStyle(mint)
                    .symbolEffect(.variableColor, isActive: model.listening)
                Text("Mitra").font(.headline)
                Text(model.listening ? "Listening…" : "Local mode").foregroundStyle(.secondary)
                Spacer()
                Text(model.hint).foregroundStyle(.secondary)
                Button { model.toggle() } label: { Image(systemName: "xmark.circle.fill") }
                    .keyboardShortcut(.cancelAction).help("Hide Mitra")
            }
            HStack(spacing: 12) {
                TextField("Try “Open Safari”", text: $model.query)
                    .textFieldStyle(.plain).font(.system(size: 17)).focused($focused)
                    .onSubmit { model.run(model.query) }
                Button { model.dictate() } label: {
                    Image(systemName: model.listening ? "stop.fill" : "mic.fill")
                        .foregroundStyle(model.listening ? .red : .white)
                }.help("Dictate in English, then press Return")
                Button { model.run(model.query) } label: {
                    Image(systemName: "arrow.up.circle.fill").font(.system(size: 26)).foregroundStyle(mint)
                }.disabled(model.query.isEmpty).help("Run command")
            }
            .padding(.horizontal, 14).frame(height: 48)
            .background(.white.opacity(0.075), in: RoundedRectangle(cornerRadius: 14))
            HStack(spacing: 10) {
                action("Scan folder", "folder")
                action("Capture text", "viewfinder")
                action("Read clipboard", "speaker.wave.2")
                Spacer()
                if model.busy { ProgressView().controlSize(.small) }
            }
            if !model.message.isEmpty {
                Divider()
                ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(model.message).textSelection(.enabled).lineSpacing(3)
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
                                        .foregroundStyle(model.activeLine == group.id ? mint : .white)
                                    ProgressView(value: Double(group.bytes),
                                                 total: Double(max(1, model.groups.first?.bytes ?? 1)))
                                        .tint(model.activeLine == group.id ? mint : .gray)
                                        .frame(width: 130)
                                    Spacer()
                                    Text(ByteCountFormatter.string(fromByteCount: group.bytes, countStyle: .file))
                                        .foregroundStyle(mint).monospacedDigit()
                                }
                            }.id(group.id)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading)
                }.onChange(of: model.activeLine) { _, id in
                    if let id { withAnimation { proxy.scrollTo(id, anchor: .center) } }
                }
                }
                HStack {
                    if model.activeLine == nil {
                        Button("Read aloud") { model.narrate() }
                    } else {
                        Button("Stop audio") { model.stop() }
                    }
                    Spacer()
                    Button("Clear") { model.stop(); model.finish("") }
                }.foregroundStyle(mint)
            }
        }
        .padding(20).frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.062, green: 0.069, blue: 0.08), in: RoundedRectangle(cornerRadius: 25))
        .overlay(RoundedRectangle(cornerRadius: 25).strokeBorder(.white.opacity(0.15)))
        .buttonStyle(.plain).preferredColorScheme(.dark)
        .disabled(model.busy)
        .onChange(of: model.focus, initial: true) { focused = true }
    }

    private func action(_ title: String, _ icon: String) -> some View {
        Button { model.run(title) } label: {
            Label(title, systemImage: icon).font(.system(size: 12, weight: .medium))
                .padding(.horizontal, 10).padding(.vertical, 7)
                .background(.white.opacity(0.065), in: Capsule())
        }
    }
}
