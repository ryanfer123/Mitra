import MitraCore
import SwiftUI

enum MacTool {
    case folder(URL?), capture, clipboard, clipboardImage
    init?(command: Command) {
        switch command {
        case .folder: self = .folder(nil)
        case .downloads: self = .folder(FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads"))
        case .capture: self = .capture
        case .read: self = .clipboard
        case .readImage: self = .clipboardImage
        default: return nil
        }
    }

    var title: String {
        switch self {
        case .folder: "Scan folder"
        case .capture: "Capture text"
        case .clipboard: "Read clipboard"
        case .clipboardImage: "Read copied image"
        }
    }
    var symbol: String {
        switch self {
        case .folder: "folder.fill"
        case .capture: "text.viewfinder"
        case .clipboard: "doc.on.clipboard"
        case .clipboardImage: "photo"
        }
    }
}

/// Kept out of chat history. A result and its source are discarded together.
@MainActor @Observable
final class MacToolSession {
    enum Result {
        case working(String)
        case report(URL, [FileGroup])
        case text(String)
        case notice(String, String, permission: Bool = false)
    }
    var source: MacTool?
    var result: Result = .working("")
    var id = UUID()
    @ObservationIgnored var task: Task<Void, Never>?

    func clear() {
        task?.cancel()
        task = nil
        source = nil
        result = .working("")
        id = UUID()
    }
}

extension LocalCommands {
    func dismissTool() {
        stop()
        finish("")
    }

    func startTool(_ tool: MacTool) {
        guard !busy else { return }
        stop()
        answers.close()
        finish("")
        busy = true
        tools.source = tool
        tools.result = .working(tool.title)
        let session = tools.id
        tools.task = Task { [weak self] in
            guard let self, !Task.isCancelled else { return }
            let result: MacToolSession.Result?
            var read = false
            do {
                switch tool {
                case .folder(let location):
                    let url: URL
                    if let location { url = location }
                    else {
                        hideForSelection()
                        let picker = NSOpenPanel()
                        picker.canChooseDirectories = true
                        picker.canChooseFiles = false
                        picker.allowsMultipleSelection = false
                        picker.canCreateDirectories = false
                        picker.prompt = "Scan folder"
                        picker.message = "Choose a folder to compare file sizes. Mitra skips hidden files and subfolders."
                        NSApp.activate()
                        guard await picker.begin() == .OK, let folder = picker.url else {
                            if session == tools.id { dismissTool(); show() }
                            return
                        }
                        url = folder
                    }
                    guard !Task.isCancelled else { return }
                    tools.source = .folder(url)
                    tools.result = .working("Scanning " + url.lastPathComponent)
                    show()
                    result = .report(url, try await FolderScan.scan(url))
                case .capture:
                    hideForSelection()
                    try await Task.sleep(for: .milliseconds(300))
                    let blocked = screenExclusions()
                    let capture = try await Desktop.capture(excluding: blocked)
                    result = blocked == screenExclusions() ? review(capture, from: tool) : nil
                case .clipboard, .clipboardImage:
                    let board = NSPasteboard.general
                    let revision = board.changeCount
                    let types = board.types ?? []
                    let hidden = types.contains { $0.rawValue == "org.nspasteboard.ConcealedType" }
                    if hidden {
                        result = .notice("Protected clipboard", "Mitra skips text and images marked as private. Copy something else and try again.")
                    } else if case .clipboardImage = tool {
                        tools.result = .working("Reading text in the image")
                        if let data = board.data(forType: .png) ?? board.data(forType: .tiff),
                           board.changeCount == revision {
                            result = review(try await LocalOCR.readImage(data), from: tool)
                        } else {
                            result = .notice("Copy an image first", "Copy a screenshot or photo with clear lettering, then try again.")
                        }
                    } else {
                        let value = board.string(forType: .string)
                        guard revision == board.changeCount else { throw CancellationError() }
                        result = review(.clipboard(value), from: tool)
                        if case .text = result { read = true }
                    }
                }
            } catch {
                switch tool {
                case .folder:
                    result = .notice("Couldn’t scan this folder", "Check that the folder is still connected and you have permission to read its files.")
                case .capture:
                    result = review(.unavailable, from: tool)
                case .clipboard, .clipboardImage:
                    result = .notice("Couldn’t read the clipboard", "Copy the content again, then retry.")
                }
            }
            guard !Task.isCancelled, session == tools.id else { return }
            tools.task = nil
            busy = false
            if let result {
                tools.result = result
                show()
                if read { narrate() }
            } else {
                tools.clear()
                show()
            }
        }
    }

    func review(_ capture: CaptureOutcome, from source: MacTool) -> MacToolSession.Result? {
        switch capture {
        case .cancelled: return nil
        case .permissionRequired:
            return .notice("macOS declined screen access", "Check Mitra in Screen & System Audio Recording. If it’s already on, remove the old entry and add this copy of Mitra again. Or press ⇧⌃⌘4 to copy a selection.", permission: true)
        case .empty:
            switch source {
            case .clipboard: return .notice("No copied text", "Copy text with ⌘C, then retry. If you copied a screenshot, read the image instead.")
            case .clipboardImage: return .notice("No text in this image", "Copy a sharper image or zoom in before taking a screenshot.")
            default: return .notice("No text in this selection", "Zoom in or select a larger area. Apps excluded in Screen settings stay hidden.")
            }
        case .unavailable:
            if case .capture = source {
                return .notice("Couldn’t capture the display", "Try again, or press ⇧⌃⌘4 to copy a selection and read the image here.")
            }
            if case .clipboard = source {
                return .notice("Couldn’t read the clipboard", "Copy the text again, then retry.")
            }
            return .notice("Couldn’t read the image", "Try again with a smaller, sharper selection.")
        case .text(let content): return .text(content)
        }
    }
}

struct MacToolView: View {
    @ObservedObject var model: LocalCommands
    let tool: MacTool
    private var speaking: Bool { model.activeLine != nil }
    private func toggle() { if speaking { model.stop() } else { model.narrate() } }
    private func retry() { model.startTool(tool) }

    var body: some View {
        Group {
            switch model.tools.result {
            case .text(let text):
                TextReviewView(text: text, fromScreen: isScreen, image: isImage, speaking: speaking, toggleSpeech: toggle,
                               explain: { model.explainLocally($0, source: isScreen ? "selection" : "clipboard") },
                               retry: retry, dismiss: model.dismissTool)
            case .report(let url, let groups):
                FolderReportView(folder: url, groups: groups, rescan: retry,
                                 choose: { model.startTool(.folder(nil)) }, dismiss: model.dismissTool,
                                 readAloud: toggle, activeLine: model.activeLine)
            case .working(let title):
                HStack(spacing: 12) {
                    ProgressView().controlSize(.small)
                    Text(title).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Button("Cancel", action: model.dismissTool)
                }.frame(height: 64)
            case .notice(let title, let detail, let permission):
                HStack(alignment: .top, spacing: 16) {
                    Image(systemName: tool.symbol).font(.system(size: 25, weight: .medium))
                        .foregroundStyle(MitraMark.teal).frame(width: 32, height: 34).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 6) {
                        Text(title).font(.system(size: 17, weight: .semibold))
                        Text(detail).font(.system(size: 13)).lineSpacing(2)
                            .foregroundStyle(.white.opacity(0.8)).fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 18) {
                            if permission {
                                Button("System Settings…") { Permissions().openScreenRecording() }
                            }
                            if case .folder = tool {
                                Button("Choose folder…") { model.startTool(.folder(nil)) }
                            }
                            if isScreen {
                                Button("Read copied image") { model.startTool(.clipboardImage) }
                            }
                            if case .clipboard = tool {
                                Button("Read image") { model.startTool(.clipboardImage) }
                            }
                            Button("Try again", action: retry)
                            Spacer()
                            Button("Done", action: model.dismissTool)
                        }.padding(.top, 6).font(.system(size: 13, weight: .medium))
                            .foregroundStyle(MitraMark.accent).buttonStyle(.plain)
                    }
                }.padding(.vertical, 6)
            }
        }
        .id(model.tools.id)
        .buttonStyle(.borderless)
        .tint(MitraMark.accent)
        .foregroundStyle(.white)
        .colorScheme(.dark)
    }

    private var isImage: Bool { if case .clipboardImage = tool { return true }; return false }
    private var isScreen: Bool { if case .capture = tool { return true }; return false }
}
