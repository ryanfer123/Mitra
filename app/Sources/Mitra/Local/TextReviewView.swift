import SwiftUI
import MitraCore

struct TextReviewView: View {
    let text: String
    let fromScreen: Bool
    var image = false
    let speaking: Bool
    let toggleSpeech: () -> Void
    let explain: (String) -> Void
    let retry: () -> Void
    let dismiss: () -> Void

    @Environment(\.isStill) private var still
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @FocusState private var findFocused: Bool
    @State private var finding = false
    @State private var query = ""
    @State private var selected = 0
    @State private var copied: Bool?

    var body: some View {
        let review = ReviewedText(text)
        let hits = review.matches(query)
        VStack(alignment: .leading, spacing: 7) {
            Group {
                if finding {
                    search(hits)
                } else {
                    heading(review)
                }
            }
            .frame(height: 30)
            .font(.system(size: 13, weight: .medium))

            Group {
                if still {
                    Text(verbatim: text).lineLimit(nil).lineSpacing(3).font(.system(size: 15))
                        .padding(.horizontal, 12).padding(.vertical, 9)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                } else {
                    SelectableExcerpt(text: text, hits: hits, active: selected)
                }
            }
            .frame(height: review.shortened ? 110 : 132)
            .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 10))
            .clipShape(RoundedRectangle(cornerRadius: 10))

            if review.shortened {
                Text("Explain with Sarvam uses the first \(ReviewedText.explanationLimit.formatted()) characters.")
                    .font(.system(size: 12)).foregroundStyle(.white.opacity(0.78))
                    .frame(height: 15)
            }
            controls(review)
        }
        .lineLimit(1, reservesSpace: false)
        .buttonStyle(ReviewAction())
        .animation(reduceMotion || still ? nil : .easeOut(duration: 0.14), value: finding)
        .onChange(of: text) { closeFind(); copied = nil }
        .task(id: copied) {
            guard copied != nil else { return }
            try? await Task.sleep(for: .seconds(1.8))
            if !Task.isCancelled { copied = nil }
        }
    }

    private func heading(_ review: ReviewedText) -> some View {
        HStack(spacing: 9) {
            Image(systemName: fromScreen ? "text.viewfinder" : image ? "photo" : "doc.on.clipboard")
                .foregroundStyle(MitraMark.teal).accessibilityHidden(true)
            Text(fromScreen ? "Captured text" : image ? "Copied image" : "Clipboard").font(.system(size: 15, weight: .semibold))
            Text(review.count == 1 ? "1 character" : "\(review.count.formatted()) characters")
                .foregroundStyle(.white.opacity(0.73)).monospacedDigit()
            Spacer(minLength: 4)
            Label("On Mac", systemImage: "lock")
                .font(.system(size: 12)).foregroundStyle(.white.opacity(0.76))
            Button("Find", systemImage: "magnifyingglass") { finding = true }
                .keyboardShortcut("f").help("Find in this text (⌘F)")
            Button(fromScreen ? "Capture again" : "Refresh", systemImage: "arrow.clockwise", action: retry)
                .help(fromScreen ? "Choose another area of your screen" : "Read the current clipboard")
        }
    }

    private func search(_ hits: TextMatches) -> some View {
        HStack(spacing: 5) {
            Image(systemName: "magnifyingglass").foregroundStyle(MitraMark.accent)
            TextField("Find in text", text: $query)
                .textFieldStyle(.plain).focused($findFocused)
                .onChange(of: query) { selected = 0 }
                .onSubmit { selected = hits.step(from: selected) }
                .onExitCommand { closeFind() }
                .onAppear { findFocused = true }
            if !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                Text(hits.ranges.isEmpty ? "No matches" : "\(min(selected+1, hits.ranges.count)) of \(hits.ranges.count)\(hits.more ? "+" : "")")
                    .monospacedDigit().foregroundStyle(.white.opacity(0.78))
            }
            ForEach([true, false], id: \.self) { back in
                Button { selected = hits.step(from: selected, backward: back) } label: {
                    Image(systemName: back ? "chevron.up" : "chevron.down")
                        .frame(width: 28, height: 28).contentShape(Rectangle())
                }
                .accessibilityLabel(back ? "Previous match" : "Next match")
                .disabled(hits.ranges.count < 2)
            }
            Button("Close find", action: closeFind).foregroundStyle(MitraMark.accent)
        }
    }

    private func closeFind() {
        finding = false
        selected = 0
        query = ""
    }

    private func controls(_ review: ReviewedText) -> some View {
        HStack(spacing: 9) {
            Button {
                toggleSpeech()
            } label: {
                Label(speaking ? "Stop" : "Read aloud", systemImage: speaking ? "stop.fill" : "speaker.wave.2.fill")
                    .frame(width: 112, height: 32)
                    .foregroundStyle(MitraMark.surface)
                    .background(speaking ? MitraMark.teal : MitraMark.accent, in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            Button(copied == true ? "Copied" : copied == false ? "Copy failed" : "Copy all",
                   systemImage: copied == true ? "checkmark" : "doc.on.doc") {
                let pasteboard = NSPasteboard.general
                pasteboard.clearContents()
                copied = pasteboard.setString(text, forType: .string)
            }
            .help("Copy the full plain text, including line breaks")
            Button("Explain with Sarvam", systemImage: "desktopcomputer") { explain(review.explanation) }
                .help("Review the text before sending to Sarvam")
            Spacer(minLength: 0)
            Button("Done", action: dismiss).foregroundStyle(MitraMark.accent)
        }
        .font(.system(size: 13, weight: .semibold)).frame(height: 34)
    }
}

private struct ReviewAction: ButtonStyle {
    @State private var hovered = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(MitraMark.accent)
            .padding(.horizontal, 5).frame(height: 28)
            .background(.white.opacity(configuration.isPressed ? 0.15 : hovered ? 0.08 : 0),
                        in: RoundedRectangle(cornerRadius: 7))
            .contentShape(Rectangle())
            .onHover { hovered = $0 }
    }
}

/// A read-only native reader keeps selection and scrolling across speech and copy
/// updates. Temporary find highlights do not end up on the pasteboard.
private struct SelectableExcerpt: NSViewRepresentable {
    let text: String
    let hits: TextMatches
    let active: Int

    final class Coordinator {
        var hits: TextMatches?
        var active = 0
    }
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        scroll.drawsBackground = false
        scroll.borderType = .noBorder
        scroll.autohidesScrollers = true
        if let view = scroll.documentView as? NSTextView {
            view.isEditable = false
            view.isSelectable = true
            view.drawsBackground = false
            view.isRichText = false
            view.textContainerInset = NSSize(width: 7, height: 9)
            view.setAccessibilityLabel("Recognized or copied text")
        }
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        guard let view = scroll.documentView as? NSTextView else { return }
        let state = context.coordinator
        // Canonically equivalent strings can have different UTF-16 offsets.
        if !view.string.utf16.elementsEqual(text.utf16) {
            view.string = text
            view.font = .systemFont(ofSize: 15)
            view.textColor = .white
            let style = NSMutableParagraphStyle()
            style.lineSpacing = 3
            view.textStorage?.addAttribute(.paragraphStyle, value: style,
                                           range: NSRange(location: 0, length: view.string.utf16.count))
            view.scrollToBeginningOfDocument(nil)
            state.hits = nil
        }
        guard state.hits != hits || state.active != active, let layout = view.layoutManager else { return }
        state.hits = hits
        state.active = active
        layout.removeTemporaryAttribute(.backgroundColor, forCharacterRange: NSRange(location: 0, length: text.utf16.count))
        for (index, range) in hits.ranges.enumerated() {
            let color = index == active ? NSColor(red: 0.21, green: 0.39, blue: 0.67, alpha: 1)
                                        : NSColor.white.withAlphaComponent(0.16)
            layout.addTemporaryAttribute(.backgroundColor, value: color, forCharacterRange: range)
        }
        if hits.ranges.indices.contains(active) { view.scrollRangeToVisible(hits.ranges[active]) }
    }
}
