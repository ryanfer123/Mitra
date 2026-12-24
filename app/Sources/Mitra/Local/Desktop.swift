import AppKit
import Vision
import UniformTypeIdentifiers

struct FileGroup: Identifiable {
    let id: String
    let files: [URL]
    let bytes: Int64
}

enum Desktop {
    static func category(_ type: UTType?) -> String {
        if type?.conforms(to: .image) == true { return "Images" }
        if type?.conforms(to: .movie) == true { return "Videos" }
        if type?.conforms(to: .audio) == true { return "Audio" }
        if type?.conforms(to: .archive) == true { return "Archives" }
        if type?.conforms(to: .pdf) == true { return "PDFs" }
        if type?.conforms(to: .text) == true { return "Text" }
        return "Other"
    }

    static func scan(_ folder: URL) async throws -> [FileGroup] {
        let keys: Set<URLResourceKey> = [.isRegularFileKey, .isSymbolicLinkKey, .fileSizeKey, .contentTypeKey]
        let urls = try FileManager.default.contentsOfDirectory(at: folder,
            includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles])
        var groups: [String: [(URL, Int64)]] = [:]
        for url in urls {
            let info = try url.resourceValues(forKeys: keys)
            guard info.isRegularFile == true, info.isSymbolicLink != true else { continue }
            groups[category(info.contentType), default: []].append((url, Int64(info.fileSize ?? 0)))
        }
        return groups.map { name, entries in
            FileGroup(id: name, files: entries.sorted { $0.1 > $1.1 }.map(\.0),
                      bytes: entries.reduce(0) { $0 + $1.1 })
        }.sorted { $0.bytes > $1.bytes }
    }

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

    static func capture() async throws -> String {
        let file = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".png")
        defer { try? FileManager.default.removeItem(at: file) }
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
        process.arguments = ["-ix", file.path]
        try process.run()
        process.waitUntilExit()
        guard FileManager.default.fileExists(atPath: file.path) else {
            return "Capture cancelled or unavailable. Check Screen Recording access in System Settings."
        }
        let request = VNRecognizeTextRequest()
        request.automaticallyDetectsLanguage = true
        try VNImageRequestHandler(url: file).perform([request])
        let lines = request.results?.compactMap { $0.topCandidates(1).first?.string } ?? []
        return lines.isEmpty ? "No text found. Try a larger selection." : lines.joined(separator: "\n")
    }
}

enum Command {
    case saturn(Bool), open(String), folder, downloads, capture, read, unknown

    init(_ input: String) {
        let text = input.lowercased().trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        switch text {
        case "saturn", "show saturn", "explain saturn": self = .saturn(false)
        case "शनि", "शनि दिखाओ", "saturn in hindi", "explain saturn in hindi", "show saturn in hindi", "saturn dikhao": self = .saturn(true)
        case "scan folder", "choose folder", "analyze folder": self = .folder
        case "scan downloads", "show downloads", "analyze downloads", "downloads dikhao": self = .downloads
        case "capture text", "read screen", "screen text": self = .capture
        case "read clipboard", "clipboard padho": self = .read
        default:
            if text.hasPrefix("open ") { self = .open(String(text.dropFirst(5))) }
            else if text.hasSuffix(" kholo") { self = .open(String(text.dropLast(6))) }
            else { self = .unknown }
        }
    }
}
