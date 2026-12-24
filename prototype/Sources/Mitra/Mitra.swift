import SwiftUI
import Carbon

@main
struct MitraApp: App {
    @NSApplicationDelegateAdaptor(Delegate.self) var delegate
    var body: some Scene {
        MenuBarExtra("Mitra", systemImage: "waveform.circle.fill") {
            Button("Show or hide Mitra    ⌥Space") { delegate.toggle() }
            Divider()
            Button("Quit Mitra") { NSApp.terminate(nil) }.keyboardShortcut("q")
        }
    }
}

final class Panel: NSPanel {
    override var canBecomeKey: Bool { true }
}

@MainActor
final class Delegate: NSObject, NSApplicationDelegate, ObservableObject {
    private var shortcut: EventHotKeyRef?
    private let panel = Panel(contentRect: .zero, styleMask: [.borderless], backing: .buffered, defer: false)
    private let voice = Voice()
    @Published var query = ""
    @Published var message = ""
    @Published var groups: [FileGroup] = []
    @Published var listening = false
    @Published var activeLine: String?
    @Published var busy = false
    @Published var focus = UUID()
    @Published var hint = "⌥ Space"
    private var capturing = false

    func applicationDidFinishLaunching(_ notification: Notification) {
        voice.highlight = { [weak self] in self?.activeLine = $0 }
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.level = .floating
        panel.hidesOnDeactivate = false
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        let host = NSHostingView(rootView: AssistantView(model: self))
        host.sizingOptions = []
        panel.contentView = host
        panel.setAccessibilityTitle("Mitra")
        var event = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(GetApplicationEventTarget(), { _, _, context in
            guard let context else { return noErr }
            let owner = Unmanaged<Delegate>.fromOpaque(context).takeUnretainedValue()
            Task { @MainActor in owner.toggle() }
            return noErr
        }, 1, &event, Unmanaged.passUnretained(self).toOpaque(), nil)
        let id = EventHotKeyID(signature: 0x4d495452, id: 1)
        if RegisterEventHotKey(UInt32(kVK_Space), UInt32(optionKey), id,
                               GetApplicationEventTarget(), 0, &shortcut) != noErr {
            hint = "Menu bar"
        }
        show()
    }

    func show() {
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        guard let frame = screen?.visibleFrame else { return }
        let height: CGFloat = message.isEmpty && groups.isEmpty ? 168 : 386
        panel.setFrame(NSRect(x: frame.midX - 262, y: frame.maxY - height - 5,
                              width: 524, height: height), display: true)
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        focus = UUID()
    }

    func toggle() {
        guard !capturing else { return }
        if panel.isVisible {
            stop()
            panel.orderOut(nil)
        } else { show() }
    }

    func stop() {
        listening = false
        voice.stop()
    }

    func narrate() {
        stop()
        if groups.isEmpty {
            voice.speak([("text", message)])
        } else {
            voice.speak(groups.map { group in
                let size = ByteCountFormatter.string(fromByteCount: group.bytes, countStyle: .file)
                return (group.id, "\(group.id). \(group.files.count) files, using \(size).")
            })
        }
    }

    func dictate() {
        if listening { stop(); return }
        stop()
        listening = true
        query = ""
        Task {
            await voice.listen { text, done, error in
                if let text { self.query = text }
                if done { self.stop() }
                if let error, self.query.isEmpty { self.finish(error) }
            }
        }
    }

    func finish(_ text: String, files: [FileGroup] = []) {
        groups = files
        message = text
        busy = false
        if panel.isVisible || capturing { show() }
        capturing = false
    }

    func run(_ input: String) {
        guard !busy else { return }
        stop()
        busy = true
        query = ""
        Task {
            do {
                switch Command(input) {
                case .open(let name):
                    guard let url = Desktop.app(named: name) else {
                        finish("Couldn’t find “\(name)”. Use the app’s full name, like Open Safari.")
                        return
                    }
                    let app = try await NSWorkspace.shared.openApplication(at: url, configuration: .init())
                    panel.orderOut(nil)
                    finish("")
                    app.activate()
                case .folder, .downloads:
                    var url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
                    if case .folder = Command(input) {
                        let picker = NSOpenPanel()
                        picker.canChooseDirectories = true
                        picker.canChooseFiles = false
                        picker.prompt = "Scan folder"
                        guard picker.runModal() == .OK, let selection = picker.url else { finish(""); return }
                        url = selection
                    }
                    let files = try await Desktop.scan(url)
                    let count = files.reduce(0) { $0 + $1.files.count }
                    finish("\(url.lastPathComponent) · \(count) files at top level", files: files)
                case .capture:
                    capturing = true
                    panel.orderOut(nil)
                    try await Task.sleep(for: .milliseconds(250))
                    finish(try await Desktop.capture())
                case .read:
                    guard let text = NSPasteboard.general.string(forType: .string), !text.isEmpty else {
                        finish("Copy some text first.")
                        return
                    }
                    finish(text)
                    narrate()
                case .unknown:
                    finish("Try “Open Safari”, “Scan Downloads”, “Scan folder”, “Capture text” or “Read clipboard”.")
                }
            } catch { finish(error.localizedDescription) }
        }
    }
}
