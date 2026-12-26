import AppKit
import MitraCore

enum Desktop {
    static func app(named name: String) -> URL? {
        let folders = ["/Applications", "/System/Applications", "/System/Applications/Utilities",
                       NSHomeDirectory() + "/Applications"]
        for folder in folders {
            let base = URL(fileURLWithPath: folder)
            let apps = try? FileManager.default.contentsOfDirectory(at: base, includingPropertiesForKeys: nil)
            if let match = apps?.first(where: {
                $0.pathExtension == "app" && $0.deletingPathExtension().lastPathComponent
                    .localizedCaseInsensitiveCompare(name) == .orderedSame
            }) { return match }
        }
        return nil
    }

    /// Request only the selected area, in memory. No screenshot files, helper calls or pasteboard writes.
    @concurrent
    static func capture(excluding hidden: Set<String> = []) async throws -> CaptureOutcome {
        try Task.checkCancellation()
        let access = await ScreenCapturer.checkAccess()
        try Task.checkCancellation()
        switch access {
        case .denied: return .permissionRequired
        case .unavailable: return .unavailable
        case .allowed: break
        }
        guard let selection = await RegionPicker.choose() else { return .cancelled }
        try Task.checkCancellation()
        do {
            let image = try await ScreenCapturer().capture(display: selection.display, hiding: hidden,
                                                           showing: [], sourceRect: selection.rect, explicitLocal: true)
            return try LocalOCR.recognize(image)
        } catch ScreenCapturer.Failure.notAllowed {
            return .permissionRequired
        } catch is CancellationError {
            return .cancelled
        } catch {
            return Task.isCancelled ? .cancelled : .unavailable
        }
    }
}

private struct SelectedRegion: Sendable {
    let display: CGDirectDisplayID
    let rect: CGRect
}

/// A short-lived overlay per display. Closing every panel before capture restores normal input,
/// even if the user presses Escape, changes displays or cancels the calling task.
@MainActor
private final class RegionPicker {
    private var result: CheckedContinuation<SelectedRegion?, Never>?

    static func choose() async -> SelectedRegion? {
        let picker = RegionPicker()
        let screens = NSScreen.screens
        let panels = screens.compactMap { screen -> RegionPanel? in
            guard let display = screen.displayID else { return nil }
            return RegionPanel(frame: screen.frame) { [weak picker] rect in
                picker?.finish(rect.map { SelectedRegion(display: display, rect: $0) })
            }
        }
        guard !panels.isEmpty, !Task.isCancelled else { return nil }
        let timeout = Task {
            do { try await Task.sleep(for: .seconds(60)) } catch { return }
            picker.finish(nil)
        }
        let center = NotificationCenter.default
        let observers = [NSApplication.didChangeScreenParametersNotification, NSApplication.didResignActiveNotification].map {
            center.addObserver(forName: $0, object: nil, queue: .main) { _ in
                MainActor.assumeIsolated { picker.finish(nil) }
            }
        }
        defer {
            timeout.cancel()
            for observer in observers { center.removeObserver(observer) }
            for panel in panels { panel.orderOut(nil); panel.close() }
        }
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                picker.result = continuation
                NSApp.activate()
                panels.forEach { $0.orderFrontRegardless() }
                let target = panels.first { $0.frame.contains(NSEvent.mouseLocation) } ?? panels[0]
                target.makeKeyAndOrderFront(nil)
            }
        } onCancel: {
            Task { @MainActor in picker.finish(nil) }
        }
    }

    private func finish(_ selection: SelectedRegion?) {
        let pending = result
        result = nil
        pending?.resume(returning: selection)
    }
}

private final class RegionPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

    init(frame: CGRect, finish: @escaping (CGRect?) -> Void) {
        super.init(contentRect: frame, styleMask: [.borderless], backing: .buffered, defer: false)
        isReleasedWhenClosed = false
        level = .screenSaver
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        hasShadow = false
        animationBehavior = .none
        backgroundColor = .clear
        ignoresMouseEvents = false
        let canvas = SelectionCanvas(frame: CGRect(origin: .zero, size: frame.size))
        canvas.finish = finish
        canvas.setAccessibilityElement(true)
        canvas.setAccessibilityLabel(SelectionCanvas.instruction)
        contentView = canvas
        makeFirstResponder(canvas)
    }
}

private final class SelectionCanvas: NSView {
    static let instruction = "Drag over text to capture it. Press Esc to cancel."
    var finish: (CGRect?) -> Void = { _ in }
    private var start: CGPoint?
    private var rect: CGRect?
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
    override func resetCursorRects() { addCursorRect(bounds, cursor: .crosshair) }
    override func cancelOperation(_ sender: Any?) { finish(nil) }
    override func rightMouseDown(with event: NSEvent) { finish(nil) }
    override func keyDown(with event: NSEvent) {
        if event.keyCode == 53 { finish(nil) } else { super.keyDown(with: event) }
    }
    override func mouseDown(with event: NSEvent) {
        start = convert(event.locationInWindow, from: nil)
        needsDisplay = true
    }
    override func mouseDragged(with event: NSEvent) {
        guard let start else { return }
        rect = CaptureSelection.rect(from: start, to: convert(event.locationInWindow, from: nil), bounds: bounds)
        needsDisplay = true
    }
    override func mouseUp(with event: NSEvent) {
        mouseDragged(with: event)
        finish(rect)
    }
    override func draw(_ dirtyRect: NSRect) {
        NSColor.black.withAlphaComponent(0.22).setFill()
        bounds.fill(using: .copy)
        if let rect {
            NSColor.clear.setFill()
            rect.fill(using: .copy)
            let edge = NSBezierPath(rect: rect.insetBy(dx: -1, dy: -1))
            NSColor.black.withAlphaComponent(0.6).setStroke()
            edge.lineWidth = 4
            edge.stroke()
            NSColor(calibratedRed: 0.65, green: 0.74, blue: 1, alpha: 1).setStroke()
            edge.lineWidth = 2
            edge.stroke()
        } else if start == nil {
            let hint = NSAttributedString(string: Self.instruction, attributes: [
                .foregroundColor: NSColor.white, .font: NSFont.systemFont(ofSize: 14, weight: .medium)
            ])
            let label = CGRect(origin: CGPoint(x: bounds.midX - hint.size().width / 2, y: 64), size: hint.size())
            NSColor(calibratedRed: 0.083, green: 0.094, blue: 0.124, alpha: 0.97).setFill()
            NSBezierPath(roundedRect: label.insetBy(dx: -16, dy: -10), xRadius: 11, yRadius: 11).fill()
            hint.draw(in: label)
        }
    }
}
