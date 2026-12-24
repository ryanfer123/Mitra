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
        window.contentView = FirstClickHostingView(rootView: CaptionView(model: self))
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

private struct CaptionView: View {
    @ObservedObject var model: TurnCaptions
    var body: some View {
        CaptionStrip(words: model.words, listening: model.listening, waiting: model.waiting,
                     level: model.level, stopLabel: "Stop Mitra", stop: model.stop)
    }
}

private struct CaptionDrag: NSViewRepresentable {
    func makeNSView(context: Context) -> DragBar {
        let bar = DragBar()
        bar.toolTip = "Drag to move captions"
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var copied = false
    private let peach = Color(red: 1, green: 0.74, blue: 0.54)

    var body: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 7) {
                    if listening {
                        HStack(spacing: 2) {
                            ForEach(0..<5, id: \.self) { i in
                                Capsule().fill(peach).frame(width: 2.5,
                                  height: 4 + CGFloat(3 - abs(2-i)) * min(1, CGFloat(level) * 2) * 4)
                            }
                        }.frame(height: 16).animation(reduceMotion ? nil : .linear(duration: 0.08), value: level)
                    } else { MitraMark(size: 11).frame(height: 16) }
                    Text(listening ? "Listening" : waiting ? "Thinking…" : "Mitra")
                        .font(.system(size: 12, weight: .semibold)).foregroundStyle(peach)
                    Spacer()
                }.overlay(Capsule().fill(.white.opacity(0.22)).frame(width: 32, height: 3))
                Text(words).font(.system(size: 16, weight: .medium))
                    .lineSpacing(2).lineLimit(4).truncationMode(listening || waiting ? .head : .tail)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }.overlay(CaptionDrag()).layoutPriority(1)
            if !listening && !waiting {
                Button {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(words, forType: .string)
                    copied = true
                } label: {
                    Image(systemName: copied ? "checkmark" : "doc.on.doc")
                        .foregroundStyle(copied ? peach : .white.opacity(0.76)).frame(width: 28, height: 32)
                }.buttonStyle(.plain).help("Copy this sentence").accessibilityLabel("Copy this sentence")
            }
            Button(action: stop) {
                Image(systemName: "stop.fill").font(.system(size: 12, weight: .bold))
                    .frame(width: 32, height: 32).background(.white.opacity(0.13), in: Circle())
            }.buttonStyle(.plain).accessibilityLabel(stopLabel).help(stopLabel)
        }
        .onChange(of: words) { copied = false }
        .foregroundStyle(.white)
        .padding(.leading, 18).padding(.trailing, 13).padding(.vertical, 12)
        .background(LinearGradient(colors: [Color(white: 0.14), Color(white: 0.065)],
                    startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 21))
        .overlay(RoundedRectangle(cornerRadius: 21).strokeBorder(.white.opacity(0.18)))
        .shadow(color: .black.opacity(0.3), radius: 7, y: 3)
        .padding(9).frame(maxHeight: .infinity, alignment: .bottom)
    }
}
