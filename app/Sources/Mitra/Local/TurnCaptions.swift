import AppKit
import SwiftUI

/// Partial input stays display-only. Spoken lines appear when the player reaches them.
@MainActor final class TurnCaptions: ObservableObject {
    @Published var words = ""
    @Published var listening = false
    @Published var waiting = false
    @Published var level: Float = 0
    private var lastOrigin: CGPoint?
    private var lines: [Int: String] = [:]
    private var current: Int?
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
        lines.removeAll()
        current = nil
        if listening { waiting = true; listening = false }
        else { reset() }
    }

    func received(_ line: Int, _ text: String) {
        lines[line] = text
        if current == line { show(text, input: false) }
    }

    func playing(_ line: Int) {
        current = line
        if let text = lines[line] { show(text, input: false) }
    }

    func reset() {
        if let panel { lastOrigin = panel.frame.origin }
        listening = false
        waiting = false
        panel?.orderOut(nil)
        panel = nil
        words = ""
        current = nil
        lines.removeAll()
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
                     level: model.level, stopLabel: "Stop Mitra", stop: model.stop, resize: resize)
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var copied = false
    @Environment(\.colorSchemeContrast) private var contrast
    private let peach = Color(red: 1, green: 0.74, blue: 0.54)

    var body: some View {
        HStack(spacing: 10) {
            Group {
                if listening {
                    HStack(spacing: 2) {
                        ForEach(0..<5, id: \.self) { i in
                            Capsule().fill(peach).frame(width: 2.5,
                                height: 4 + CGFloat(3 - abs(2-i)) * min(1, CGFloat(level) * 2) * 5)
                        }
                    }.animation(reduceMotion ? nil : .linear(duration: 0.08), value: level)
                } else if waiting {
                    ProgressView().controlSize(.small)
                } else {
                    MitraMark(size: 17)
                }
            }
            .frame(width: 30, height: 32)
            .accessibilityLabel(listening ? "Listening" : waiting ? "Thinking" : "Mitra")
            Text(words).font(.system(size: 16, weight: .medium))
                .foregroundStyle(.white.opacity(waiting ? 0.78 : 1))
                .lineSpacing(3).lineLimit(5).truncationMode(listening || waiting ? .head : .tail)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 34, alignment: .leading)
                .overlay(PanelDragHandle().accessibilityHidden(true)).layoutPriority(1)
            if !listening && !waiting {
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(words, forType: .string)
                    copied = true
                } label: {
                    Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        .foregroundStyle(copied ? peach : .white.opacity(0.76)).frame(width: 32, height: 32).contentShape(Rectangle())
                }.buttonStyle(.plain).help("Copy this sentence").accessibilityLabel(copied ? "Copied" : "Copy this sentence")
            }
            Button(action: stop) {
                Image(systemName: "stop.fill").font(.system(size: 12, weight: .bold))
                    .foregroundStyle(peach).frame(width: 34, height: 34).background(peach.opacity(0.15), in: Circle())
            }.buttonStyle(.plain).accessibilityLabel(stopLabel).help(stopLabel)
        }
        .onChange(of: words) { copied = false }
        .foregroundStyle(.white)
        .padding(.leading, 11).padding(.trailing, 9).padding(.vertical, 8)
        .background {
            let shape = RoundedRectangle(cornerRadius: 25, style: .continuous)
            shape.fill(LinearGradient(colors: [Color(white: 0.13), Color(white: 0.045)],
                                      startPoint: .topLeading, endPoint: .bottomTrailing))
            shape.fill(RadialGradient(colors: [peach.opacity(listening ? 0.2 : 0.09), .clear],
                                      center: .leading, startRadius: 0, endRadius: 88))
            shape.strokeBorder(.white.opacity(contrast == .increased ? 0.58 : 0.2))
        }
        .colorScheme(.dark)
        .shadow(color: .black.opacity(0.3), radius: 7, y: 3)
        .padding(9)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { resize($0) }
        .frame(maxHeight: .infinity, alignment: .bottom)
    }
}
