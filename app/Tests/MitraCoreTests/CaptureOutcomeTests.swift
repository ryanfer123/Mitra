import Foundation
import Testing
@testable import MitraCore

@Suite("Local text tools")
struct CaptureOutcomeTests {
    @Test(arguments: [
        "capture text", "READ SCREEN!", "Screen text", "Capture screen text", "Read my screen",
        "Capture text from screen", "Please capture text from my screen.", "Extract text from screen",
        "extract text from my screen", "select screen text", "Scan   screen text, "
    ])
    func areaSelection(_ phrase: String) {
        #expect(Command(phrase) == .capture)
        #expect(LocalScreen(phrase) == nil)
    }

    @Test(arguments: [
        "Read clipboard", "clipboard padho", "read my clipboard", "Read the clipboard!", "Read clipboard aloud",
        "read my clipboard aloud", "Please read the clipboard aloud", "read copied text", "Read my copied text",
        "Read clipboard text", "Read my clipboard text please."
    ])
    func clipboardRequests(_ phrase: String) {
        #expect(Command(phrase) == .read)
        #expect(LocalScreen(phrase) == nil)
    }

    @Test(arguments: [
        "Read copied image", "read clipboard image", "read my copied image", "read my clipboard image",
        "read copied screenshot", "Read text from copied image", "read text from clipboard image",
        "Read text from my copied image!", "read text from my clipboard image", "read text from copied screenshot"
    ])
    func clipboardImageRequests(_ phrase: String) {
        #expect(Command(phrase) == .readImage)
        #expect(LocalScreen(phrase) == nil)
    }

    @Test(arguments: [
        "Please scan folder", "scan a folder", "scan my folder", "choose folder", "choose a folder",
        "analyze folder", "analyze a folder", "analyse folder", "Analyse a folder?", "Folder scan"
    ])
    func pickFolder(_ phrase: String) {
        #expect(Command(phrase) == .folder)
    }

    @Test(arguments: [
        "scan downloads", "show downloads", "analyze downloads", "analyse downloads", "downloads dikhao",
        "scan my downloads", "Scan downloads folder!", "scan my downloads folder", "show my downloads",
        "analyze my downloads", "analyse my downloads"
    ])
    func downloads(_ phrase: String) {
        #expect(Command(phrase) == .downloads)
    }

    @Test(arguments: [
        "How do you read clipboard?", "How can I capture text?", "Do not read my clipboard.",
        "Read my clipboard and send it", "Scan downloads for me and delete everything",
        "Capture text from an image file", "What does screen text mean?", "Explain this screen",
        "Summarize my screen", "Point to screen text", "Find on screen Downloads", "scan folder ~/work"
    ])
    func unrelatedRequestsNeverStartLocalTools(_ phrase: String) {
        #expect(Command(phrase) == .unknown)
    }

    @Test func appAndLessonCommandsStillRoute() {
        #expect(Command("Open Safari") == .open("safari"))
        #expect(Command("Calculator kholo") == .open("calculator"))
        #expect(Command("Saturn") == .saturn(false))
        #expect(Command("शनि दिखाओ") == .saturn(true))
    }

    @Test func missingOrBlankClipboard() {
        #expect(CaptureOutcome.clipboard(nil) == .empty)
        for blank in ["", " ", "\t", "\n", "\r\n", "\u{00a0}", "\n \n  ", "\u{3000}", "  \t ", "\u{2003}"] {
            #expect(CaptureOutcome.clipboard(blank) == .empty)
        }
    }

    @Test(arguments: [
        "  indentation", "a\n\nb", "line\r\nline", "No text found.", "Capture cancelled",
        "café", "नमस्ते", "தமிழ்", "left\tright", "⭐️", "x = 42;\n"
    ])
    func originalClipboardPreserved(_ value: String) {
        #expect(CaptureOutcome.clipboard(value) == .text(value))
    }

    @Test func emptyOCR() {
        #expect(CaptureOutcome.recognized([]) == .empty)
        #expect(CaptureOutcome.recognized(["\n", " \t", "", "\u{3000}"]) == .empty)
    }

    @Test(arguments: [
        "No text found.", "Capture cancelled", "name_001.png", "1 + 1 = 2", "Café", "हिन्दी",
        "A  B  C", "Tamil தமிழ்", "foo.bar", "3.1415", "Ready?"
    ])
    func OCRLinesPreserveOrderAndContent(_ value: String) {
        #expect(CaptureOutcome.recognized(["", " \(value)  ", " ", "second", ""]) == .text("\(value)\nsecond"))
    }

    private let bounds = CGRect(x: 0, y: 0, width: 1280, height: 800)

    @Test func topLeftCoordinatesInAllFourDirections() {
        for start in [CGPoint(x: 20, y: 30), CGPoint(x: 300, y: 30),
                      CGPoint(x: 20, y: 200), CGPoint(x: 300, y: 200)] {
            let end = CGPoint(x: 320 - start.x, y: 230 - start.y)
            #expect(CaptureSelection.rect(from: start, to: end, bounds: bounds) ==
                    CGRect(x: 20, y: 30, width: 280, height: 170))
        }
    }

    @Test func preserveRetinaEdgesAndLimitToStartingDisplay() {
        let start = CGPoint(x: 20.5, y: 33.5)
        #expect(CaptureSelection.rect(from: start, to: CGPoint(x: 39.5, y: 81.5), bounds: bounds) ==
                CGRect(x: 20, y: 33, width: 20, height: 49))
        #expect(CaptureSelection.rect(from: start, to: CGPoint(x: -100, y: -100), bounds: bounds) ==
                CGRect(x: 0, y: 0, width: 21, height: 34))
        #expect(CaptureSelection.rect(from: start, to: CGPoint(x: 1500, y: 1000), bounds: bounds) ==
                CGRect(x: 20, y: 33, width: 1260, height: 767))
    }

    @Test func noAreaNoCapture() {
        let start = CGPoint(x: 20, y: 30)
        for end in [start, CGPoint(x: 22, y: 250), CGPoint(x: 200, y: 30),
                    CGPoint(x: CGFloat.nan, y: 100), CGPoint(x: 0, y: CGFloat.infinity)] {
            #expect(CaptureSelection.rect(from: start, to: end, bounds: bounds) == nil)
        }
        #expect(CaptureSelection.rect(from: start, to: .zero, bounds: .zero) == nil)
        #expect(CaptureSelection.rect(from: CGPoint(x: -5, y: 60), to: start, bounds: bounds) == nil)
    }
}

@Test func roundTripLocalToolMessage() throws {
    let request = HelperMessage.turnLocalTool(turnId: "7", text: "Read copied image")
    let data = try JSONEncoder().encode(request)
    #expect(try JSONDecoder().decode(HelperMessage.self, from: data) == request)
}
