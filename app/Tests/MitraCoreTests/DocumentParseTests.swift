import CoreGraphics
import Foundation
import ImageIO
import Testing
import UniformTypeIdentifiers
@testable import MitraCore

struct DocumentParseTests {
  private typealias Failure = DocumentParse.Failure
  private let done = #"{"job_id":"abc-7","type":"digitise","status":"completed","documents":[{"pages":[{"page_num":1,"blocks":[{"text":"Morning"}]}]}]}"#

  private func pdf(_ count: Int = 1) throws -> Data {
    let bytes = NSMutableData()
    let consumer = try #require(CGDataConsumer(data: bytes))
    var box = CGRect(x: 0, y: 0, width: 64, height: 32)
    let context = try #require(CGContext(consumer: consumer, mediaBox: &box, nil))
    for _ in 0..<count {
      context.beginPDFPage(nil)
      context.fill(box)
      context.endPDFPage()
    }
    context.closePDF()
    return bytes as Data
  }

  private func file() throws -> URL {
    let path = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString + ".pdf")
    try pdf().write(to: path, options: .withoutOverwriting)
    return path
  }

  @Test func sendsAnAnonymousDocumentAndExplicitLanguage() throws {
    let path = try file()
    defer { try? FileManager.default.removeItem(at: path) }
    let request = try DocumentParse.upload(DocumentParse.load(path), language: "hi-IN")
    #expect(request.httpMethod == "POST")
    #expect(request.url?.absoluteString == "https://api.sarvam.ai/doc-ai/v1/job/parse")
    #expect(request.allHTTPHeaderFields?.count == 1)
    let body = String(decoding: try #require(request.httpBody), as: UTF8.self)
    #expect(body.contains("name=\"language\"\r\n\r\nhi-IN\r\n"))
    #expect(body.contains("name=\"output_format\"\r\n\r\njson\r\n"))
    #expect(body.contains("name=\"file\"; filename=\"document.pdf\"\r\nContent-Type: application/pdf\r\n\r\n%PDF-"))
    #expect(!body.contains(path.lastPathComponent))
  }

  @Test func handlesPNGAndJPEG() throws {
    let context = try #require(CGContext(data: nil, width: 18, height: 18, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue))
    let image = try #require(context.makeImage())
    for (format, mime) in [(UTType.png, "image/png"), (UTType.jpeg, "image/jpeg")] {
      let bytes = NSMutableData()
      let target = try #require(CGImageDestinationCreateWithData(bytes, format.identifier as CFString, 1, nil))
      CGImageDestinationAddImage(target, image, nil)
      try #require(CGImageDestinationFinalize(target))
      let request = try DocumentParse.upload(bytes as Data, language: "od-IN")
      #expect(String(decoding: try #require(request.httpBody), as: UTF8.self).contains("Content-Type: " + mime))
    }
  }

  @Test func enforcesPageLimit() throws {
    _ = try DocumentParse.upload(pdf(20), language: "en-IN")
    #expect(throws: Failure.tooManyPages) { try DocumentParse.upload(pdf(21), language: "en-IN") }
  }

  @Test func rejectsUnexpectedInputsBeforeUploading() throws {
    #expect(throws: Failure.unsupported) { try DocumentParse.upload(Data("text".utf8), language: "en-IN") }
    #expect(throws: Failure.unsupported) { try DocumentParse.upload(pdf(), language: "invalid") }
    #expect(throws: Failure.tooLarge) {
      try DocumentParse.upload(Data(count: DocumentParse.fileLimit + 1), language: "en-IN")
    }
    #expect(throws: Failure.unreadable) { try DocumentParse.load(URL(string: "https://example.org/sample.pdf")!) }
    #expect(throws: Failure.unreadable) { try DocumentParse.load(FileManager.default.temporaryDirectory) }
  }

  @Test func refusesSymlinks() throws {
    let path = try file()
    defer { try? FileManager.default.removeItem(at: path) }
    let link = path.appendingPathExtension("link")
    try FileManager.default.createSymbolicLink(at: link, withDestinationURL: path)
    defer { try? FileManager.default.removeItem(at: link) }
    #expect(throws: Failure.unreadable) { try DocumentParse.load(link) }
  }

  @Test func sortsPagesAndBlocksWithoutLosingIndianScripts() throws {
    let data = Data(#"""
    {"job_id":"abc-7","type":"digitise","status":"completed","documents":[{"pages":[
      {"page_num":2,"blocks":[{"text":"भारत"}]},
      {"page_num":1,"blocks":[{"reading_order":3,"text":"நன்றி"},{"reading_order":2,"text":"Hello"}]}
    ]}]}
    """#.utf8)
    let result = try DocumentParse.parse(data, id: "abc-7")
    #expect(result.text == "Hello\nநன்றி\n\nभारत")
    #expect(!result.partial)
  }

  @Test func tablesBecomePlainTextAndFailedPagesAreFlagged() throws {
    let data = Data(#"""
    {"job_id":"abc-7","type":"digitise","status":"completed","documents":[{"pages":[
      {"page_num":1,"blocks":[{"layout_tag":"table","text":"<table><tr><td>A &amp; B</td><td>२</td></tr><tr><td>Total</td><td>२</td></tr></table>"}]},
      {"page_num":2,"status":"failed","blocks":[{"text":"skip"}]}
    ]}]}
    """#.utf8)
    let result = try DocumentParse.parse(data, id: "abc-7")
    #expect(result.text == "A & B\t२\nTotal\t२")
    #expect(result.partial)
  }

  @Test func checksResultIdentityAndContent() {
    #expect(throws: Failure.invalidResponse) { try DocumentParse.parse(Data(done.utf8), id: "other") }
    #expect(throws: Failure.invalidResponse) { try DocumentParse.parse(Data("{}".utf8), id: "abc-7") }
    #expect(throws: Failure.noText) {
      try DocumentParse.parse(Data(done.replacing("Morning", with: " ").utf8), id: "abc-7")
    }
    #expect(throws: Failure.resultTooLarge) {
      try DocumentParse.parse(Data(count: DocumentParse.resultLimit + 1), id: "abc-7")
    }
  }

  private actor Fixture {
    var requests = [String]()
    var responses: [String]
    init(_ responses: [String]) { self.responses = responses }
    func send(_ request: URLRequest) throws -> Data {
      let url = try #require(request.url)
      requests.append((request.httpMethod ?? "") + " " + url.path)
      guard !responses.isEmpty else { throw Failure.invalidResponse }
      return Data(responses.removeFirst().utf8)
    }
  }

  @Test func submitsOncePollsThenReadsStructuredResults() async throws {
    let path = try file()
    defer { try? FileManager.default.removeItem(at: path) }
    let server = Fixture([
      #"{"job_id":"abc-7","status":"pending"}"#,
      #"{"job_id":"abc-7","status":"running"}"#,
      #"{"job_id":"abc-7","status":"partially_completed","usage":{"pages_failed":1}}"#, done,
    ])
    let result = try await DocumentParse.read(path, language: "ta-IN", send: { try await server.send($0) }, pause: {})
    #expect(result.partial && result.text == "Morning")
    #expect(await server.requests == [
      "POST /doc-ai/v1/job/parse", "GET /doc-ai/v1/job/abc-7/status",
      "GET /doc-ai/v1/job/abc-7/status", "GET /doc-ai/v1/job/abc-7/results",
    ])
  }

  @Test func cancellationDuringWaitPreventsPolling() async throws {
    let path = try file()
    defer { try? FileManager.default.removeItem(at: path) }
    let server = Fixture([#"{"job_id":"abc-7","status":"pending"}"#])
    await #expect(throws: CancellationError.self) {
      try await DocumentParse.read(path, language: "en-IN", send: { try await server.send($0) },
                                   pause: { throw CancellationError() })
    }
    #expect(await server.requests.count == 1)
  }

  @Test func rejectedJobsAndUnsafePathsNeverAdvance() async throws {
    let path = try file()
    defer { try? FileManager.default.removeItem(at: path) }
    for (response, expected) in [
      (#"{"job_id":"abc-7","status":"rejected"}"#, Failure.failed),
      (#"{"job_id":"abc-7","status":"failed"}"#, .failed),
      (#"{"job_id":"../other","status":"pending"}"#, .invalidResponse),
      (#"{"job_id":"abc-7","status":"unexpected"}"#, .invalidResponse),
    ] {
      let server = Fixture([response])
      await #expect(throws: expected) {
        try await DocumentParse.read(path, language: "en-IN", send: { try await server.send($0) }, pause: {})
      }
      #expect(await server.requests.count == 1)
    }
  }

  @Test func stopsCheckingAfterSixtyPolls() async throws {
    let path = try file()
    defer { try? FileManager.default.removeItem(at: path) }
    let server = Fixture(Array(repeating: #"{"job_id":"abc-7","status":"running"}"#, count: 61))
    await #expect(throws: Failure.timedOut) {
      try await DocumentParse.read(path, language: "en-IN", send: { try await server.send($0) }, pause: {})
    }
    #expect(await server.requests.count == 61)
  }
}
