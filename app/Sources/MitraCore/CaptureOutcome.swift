import Foundation

/// Separate status from content. A line beginning “No text found” can be a perfectly valid capture.
public enum CaptureOutcome: Equatable, Sendable {
    case text(String), cancelled, permissionRequired, empty, unavailable

    public static func clipboard(_ value: String?) -> Self {
        guard let value, value.contains(where: { !$0.isWhitespace }) else { return .empty }
        return .text(value)
    }

    public static func recognized(_ lines: [String]) -> Self {
        let content = lines.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return content.isEmpty ? .empty : .text(content.joined(separator: "\n"))
    }
}

/// Local, top-left display coordinates in points. ScreenCaptureKit applies the display scale.
/// Only the display where the drag began may contribute pixels.
public enum CaptureSelection {
    public static func rect(from start: CGPoint, to end: CGPoint, bounds: CGRect) -> CGRect? {
        guard bounds.contains(start), end.x.isFinite, end.y.isFinite else { return nil }
        let rect = CGRect(x: min(start.x, end.x), y: min(start.y, end.y),
                          width: abs(start.x - end.x), height: abs(start.y - end.y)).intersection(bounds)
        guard rect.width >= 4, rect.height >= 4 else { return nil }
        return rect.integral.intersection(bounds)
    }
}

/// Whole-command matching only. Questions about a sensitive tool must never trigger it.
public enum Command: Equatable, Sendable {
    case saturn(Bool), open(String), folder, downloads, capture, read, readImage, unknown

    public init(_ input: String) {
        let line = input.lowercased().trimmingCharacters(in: .whitespacesAndNewlines.union(.punctuationCharacters))
        var text = line.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        if text.hasPrefix("please ") { text.removeFirst(7) }
        if text.hasSuffix(" please") { text.removeLast(7) }
        switch text {
        case "saturn", "show saturn", "explain saturn": self = .saturn(false)
        case "शनि", "शनि दिखाओ", "saturn in hindi", "explain saturn in hindi", "show saturn in hindi", "saturn dikhao": self = .saturn(true)
        case "scan folder", "scan a folder", "scan my folder", "choose folder", "choose a folder",
             "analyze folder", "analyze a folder", "analyse folder", "analyse a folder", "folder scan": self = .folder
        case "scan downloads", "show downloads", "analyze downloads", "analyse downloads", "downloads dikhao",
             "scan my downloads", "scan downloads folder", "scan my downloads folder", "show my downloads",
             "analyze my downloads", "analyse my downloads": self = .downloads
        case "capture text", "read screen", "screen text", "capture screen text", "read my screen",
             "capture text from screen", "capture text from my screen", "extract text from screen",
             "extract text from my screen", "select screen text", "scan screen text": self = .capture
        case "read clipboard", "clipboard padho", "read my clipboard", "read the clipboard", "read clipboard aloud",
             "read my clipboard aloud", "read the clipboard aloud", "read copied text", "read my copied text",
             "read clipboard text", "read my clipboard text": self = .read
        case "read copied image", "read clipboard image", "read my copied image", "read my clipboard image",
             "read copied screenshot", "read text from copied image", "read text from clipboard image",
             "read text from my copied image", "read text from my clipboard image", "read text from copied screenshot":
            self = .readImage
        default:
            if let name = AppRequest.singleName(text) { self = .open(name.lowercased()) }
            else if text.hasSuffix(" kholo") { self = .open(String(text.dropLast(6))) }
            else { self = .unknown }
        }
    }
}
