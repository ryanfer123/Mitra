import SwiftUI

/// Only the current local dictation appears here. Keep keyboard focus in the user's app.
@MainActor
final class DictationPanel: NSPanel {
    init(model: LocalCommands, screen: NSScreen) {
        let bounds = screen.visibleFrame
        let width = min(590, bounds.width - 24)
        super.init(contentRect: NSRect(x: bounds.midX - width / 2, y: bounds.minY + 20,
                                       width: width, height: 136),
                   styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        level = .floating
        hidesOnDeactivate = false
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        title = "Mitra dictation"
        hasShadow = false
        contentView = FirstClickHostingView(rootView: DictationStrip(model: model, resize: { [weak self] height in
            self?.fitCaption(height)
        }))
    }
}

struct DictationStrip: View {
    @ObservedObject var model: LocalCommands
    var resize: (CGFloat) -> Void = { _ in }
    var body: some View {
        CaptionStrip(words: model.query.isEmpty ? model.prompt : model.query,
                     listening: true, waiting: false, level: model.inputLevel,
                     stopLabel: model.recordingTask ? "Stop and run task" : "Stop and review command",
                     stop: model.stopFromCaption, resize: resize)
    }
}
