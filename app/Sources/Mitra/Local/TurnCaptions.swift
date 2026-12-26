import AppKit
import MitraCore
import SwiftUI

/// Partial input stays display-only. Spoken lines appear when the player reaches them.
@MainActor final class TurnCaptions: ObservableObject {
    @Published var words = ""
    @Published var listening = false
    @Published var waiting = false
    @Published var level: Float = 0
    private var lastOrigin: CGPoint?
    @Published private(set) var reply = CaptionTranscript()
    private var panel: NSPanel?
    var stop: () -> Void = {}
    var onReply: () -> Void = {}

    func show(_ text: String, input: Bool) {
        guard !text.isEmpty else { return }
        waiting = false
        listening = input
        words = text
        if !input { onReply() }
        guard panel == nil,
              let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main
        else { return }
        let area = screen.visibleFrame
        let width = min(590, area.width - 24)
        let window = NSPanel(contentRect: NSRect(x: area.midX - width / 2, y: area.minY + 20, width: width, height: 136),
                             styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        if let origin = lastOrigin, area.contains(CGRect(origin: origin, size: window.frame.size)) {
            window.setFrameOrigin(origin)
        }
        window.hasShadow = false
        window.title = "Mitra captions"
        window.level = .floating
        window.isOpaque = false
        window.backgroundColor = .clear
        window.isReleasedWhenClosed = false
        window.hidesOnDeactivate = false
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        window.contentView = FirstClickHostingView(rootView: CaptionView(model: self) { [weak window] height in
            window?.fitCaption(height)
        })
        panel = window
        window.orderFrontRegardless()
    }

    func waitForAnswer() {
        guard listening else { reset(); return }
        reply = CaptionTranscript()
        waiting = true
        listening = false
    }

    func received(_ line: Int, _ text: String) {
        let previous = reply.current
        reply.receive(line, text)
        if let current = reply.current, current != previous { show(current, input: false) }
    }

    func playing(_ line: Int) {
        reply.start(line)
        if let text = reply.current { show(text, input: false) }
    }

    func reset() {
        if let panel { lastOrigin = panel.frame.origin }
        listening = false
        waiting = false
        panel?.orderOut(nil)
        panel = nil
        words = ""
        reply = CaptionTranscript()
    }
}

extension NSPanel {
    /// Anchor the baseline while the live text wraps. Keep the window's hit area tight
    /// so the transparent space above a short caption never blocks desktop clicks.
    func fitCaption(_ height: CGFloat) {
        guard height.isFinite, height > 0, abs(frame.height - ceil(height)) >= 1 else { return }
        var next = frame
        next.size.height = ceil(height)
        if let area = screen?.visibleFrame {
            next.origin.y = max(area.minY, min(next.minY, area.maxY - next.height))
        }
        setFrame(next, display: true)
    }
}

private struct CaptionView: View {
    @ObservedObject var model: TurnCaptions
    let resize: (CGFloat) -> Void
    var body: some View {
        CaptionStrip(words: model.words, listening: model.listening, waiting: model.waiting,
                     level: model.level, stopLabel: "Stop Mitra", stop: model.stop, resize: resize,
                     reply: model.reply)
    }
}

struct PanelDragHandle: NSViewRepresentable {
    func makeNSView(context: Context) -> DragBar {
        let bar = DragBar()
        bar.toolTip = "Drag to move"
        return bar
    }
    func updateNSView(_ view: DragBar, context: Context) {}
}

struct CaptionStrip: View {
    let words: String
    let listening: Bool
    let waiting: Bool
    let level: Float
    let stopLabel: String
    let stop: () -> Void
    let resize: (CGFloat) -> Void
    var reply = CaptionTranscript()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast
    @ScaledMetric(relativeTo: .body) private var typeSize: CGFloat = 17
    @State private var reading = false
    @State private var copied = false
    @State private var contentHeight: CGFloat = 40

    private var answering: Bool { !listening && !waiting }
    private var expanded: Bool { answering && reading }
    private var visibleText: String { expanded ? reply.transcript : words }
    private var copyLabel: String { expanded ? "Copy transcript so far" : "Copy this sentence" }

    var body: some View {
        // Keep the controls on the same baseline as text wraps upward. In reading
        // mode the speaker doubles as the drag handle so the text can scroll.
        HStack(alignment: .bottom, spacing: 8) {
            status
                .frame(width: 30, height: 36)
                .overlay(PanelDragHandle().accessibilityHidden(true))
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(listening ? "Listening" : waiting ? "Thinking" : "Speaking")
            caption
                .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                .layoutPriority(1)
            HStack(spacing: 2) {
                if answering {
                    control(expanded ? "chevron.down" : "chevron.up",
                            expanded ? "Return to live captions" : "Read transcript so far") {
                        reading.toggle()
                        copied = false
                    }
                    control(copied ? "checkmark" : "doc.on.doc", copied ? "Copied" : copyLabel,
                            tint: copied ? MitraMark.teal : .white) {
                        NSPasteboard.general.clearContents()
                        copied = NSPasteboard.general.setString(visibleText, forType: .string)
                    }
                }
                control("stop.fill", stopLabel, tint: MitraMark.accent, emphasized: true, action: stop)
            }.fixedSize()
        }
        .onChange(of: visibleText) { copied = false }
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(1.5))
            if !Task.isCancelled { copied = false }
        }
        .foregroundStyle(.white)
        .padding(.leading, 12).padding(.trailing, 9).padding(.vertical, 9)
        .background {
            let shape = RoundedRectangle(cornerRadius: 21, style: .continuous)
            shape.fill(MitraMark.surface)
            shape.strokeBorder(.white.opacity(contrast == .increased ? 0.65 : 0.2))
        }
        .colorScheme(.dark)
        .shadow(color: .black.opacity(0.23), radius: 6, y: 2)
        .padding(9)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { resize($0) }
        .frame(maxHeight: .infinity, alignment: .bottom)
    }

    @ViewBuilder private var caption: some View {
        if expanded {
            ScrollView {
                Text(verbatim: visibleText)
                    .font(.system(size: typeSize + 2)).lineSpacing(6)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            }
            .frame(height: min(220, max(36, contentHeight + 2)))
            .scrollBounceBehavior(.basedOnSize)
        } else {
            Text(verbatim: words)
                .font(.system(size: typeSize, weight: .medium)).lineSpacing(4)
                .lineLimit(5).truncationMode(answering ? .tail : .head)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                .overlay(PanelDragHandle().accessibilityHidden(true))
        }
    }

    @ViewBuilder private var status: some View {
        if listening && !reduceMotion {
            HStack(spacing: 2) {
                ForEach(0..<5, id: \.self) { i in
                    Capsule().fill(MitraMark.teal).frame(width: 2.5,
                        height: 4 + CGFloat(3 - abs(2 - i)) * min(1, max(0, CGFloat(level) * 2)) * 5)
                }
            }.animation(.linear(duration: 0.08), value: level)
        } else {
            Image(systemName: listening ? "mic.fill" : waiting ? "hourglass" : "speaker.wave.2.fill")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(listening ? MitraMark.teal : MitraMark.accent)
        }
    }

    private func control(_ symbol: String, _ label: String, tint: Color = .white,
                         emphasized: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: emphasized ? 12 : 14, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 36, height: 36)
                .background(emphasized ? tint.opacity(0.16) : .clear, in: Circle())
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(label).accessibilityLabel(label)
    }
}
