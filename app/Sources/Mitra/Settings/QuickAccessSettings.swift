import MitraCore
import SwiftUI

extension QuickAction {
    var label: (title: String, symbol: String, hint: String) {
        switch self {
        case .folder: ("Scan folder", "folder", "Compare sizes and reveal files in Finder")
        case .capture: ("Capture text", "text.viewfinder", "Drag to select text. Recognition stays on your Mac.")
        case .clipboard: ("Read clipboard", "list.clipboard", "Review copied text before sending it to Sarvam for speech")
        case .document: ("Read a document", "doc.viewfinder", "Choose a document for Sarvam to read")
        case .timer: ("Focus timer", "timer", "Choose a duration or manage your timer")
        case .downloads: ("Scan Downloads", "arrow.down.circle", "Compare file sizes in Downloads")
        case .image: ("Read image text", "photo", "Recognize text in a copied image")
        case .window: ("Explain a window", "macwindow", "Choose a window for Mitra to explain")
        case .screen: ("Explain my screen", "display", "Explain the text on your screen")
        case .translate: ("Translate a phrase", "character.bubble", "Edit a sample translation request")
        case .guide: ("Make a visual guide", "rectangle.3.group", "Edit a sample request for an illustrated guide")
        case .weather: ("Weather forecast", "cloud.sun", "Edit a sample forecast request")
        }
    }
}

struct QuickAccessSettings: View {
    @AppStorage(QuickAccess.key) private var shortcuts = QuickAccess()
    private let positions = ["First button", "Second button", "Third button"]

    var body: some View {
        Section {
            ForEach(positions.indices, id: \.self) { index in
                Picker(positions[index], selection: Binding(
                    get: { shortcuts.actions[index] },
                    set: { shortcuts.assign($0, to: index) }
                )) {
                    ForEach(QuickAction.allCases, id: \.self) { action in
                        Label(action.label.title, systemImage: action.label.symbol).tag(action)
                    }
                }
                .help("Choosing a button already in use swaps its position.")
            }
        } header: {
            HStack {
                Text("Quick access")
                Spacer()
                Button("Reset buttons") { shortcuts = QuickAccess() }
                    .buttonStyle(.link)
                    .disabled(shortcuts == QuickAccess())
            }
        }
    }
}

struct QuickAccessLabel: View {
    let action: QuickAction
    var highlighted = false

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: action.label.symbol).font(.system(size: 14, weight: .medium))
                .foregroundStyle(highlighted ? MitraMark.accent : .white.opacity(0.82))
                .frame(width: 18).accessibilityHidden(true)
            Text(action.label.title).font(.system(size: 12.5, weight: .medium))
                .lineLimit(1).minimumScaleFactor(0.9)
        }
        .foregroundStyle(.white.opacity(highlighted ? 1 : 0.80))
        .padding(.horizontal, 4).frame(height: 32)
        .background(.white.opacity(highlighted ? 0.10 : 0), in: RoundedRectangle(cornerRadius: 7))
        .contentShape(Rectangle())
    }
}

struct QuickAccessPreview: View {
    @AppStorage(QuickAccess.key) private var shortcuts = QuickAccess()

    var body: some View {
        HStack(spacing: 0) {
            ForEach(shortcuts.actions, id: \.self) { action in
                QuickAccessLabel(action: action)
                if action == .timer {
                    Image(systemName: "chevron.down").font(.caption2).foregroundStyle(.white.opacity(0.8))
                }
                Spacer(minLength: 2)
            }
            CoworkLabel()
        }
        .padding(.horizontal, 1).frame(width: 560, height: 36)
        .accessibilityHidden(true)
    }
}

struct CoworkLabel: View {
    var highlighted = false
    var body: some View {
        Label("Cowork", systemImage: "waveform.and.mic")
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(highlighted ? .white : MitraMark.accent)
            .frame(height: 32).contentShape(Rectangle())
    }
}
