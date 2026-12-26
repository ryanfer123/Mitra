import CoreGraphics
import Darwin
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// One explicit file selection per request. The transport adds authorization and caps
/// the decoded response size. No uploaded filename, URL or archive is ever opened.
public enum DocumentParse {
  public static let fileLimit = 10 * 1024 * 1024
  public static let resultLimit = 4 * 1024 * 1024
  private static let endpoint = URL(string: "https://api.sarvam.ai/doc-ai/v1/job")!
  public static let languages = [
    ("English", "en-IN"), ("Assamese", "as-IN"), ("Bengali", "bn-IN"), ("Bodo", "brx-IN"),
    ("Dogri", "doi-IN"), ("Gujarati", "gu-IN"), ("Hindi", "hi-IN"), ("Kannada", "kn-IN"),
    ("Kashmiri", "ks-IN"), ("Konkani", "kok-IN"), ("Maithili", "mai-IN"), ("Malayalam", "ml-IN"),
    ("Manipuri", "mni-IN"), ("Marathi", "mr-IN"), ("Nepali", "ne-IN"), ("Odia", "od-IN"),
    ("Punjabi", "pa-IN"), ("Sanskrit", "sa-IN"), ("Santali", "sat-IN"), ("Sindhi", "sd-IN"),
    ("Tamil", "ta-IN"), ("Telugu", "te-IN"), ("Urdu", "ur-IN"),
  ]

  public enum Failure: Error, Equatable {
    case unreadable, unsupported, tooLarge, tooManyPages, access, credits, busy
    case failed, invalidResponse, timedOut, noText, resultTooLarge
  }

  public struct Result: Sendable {
    public let text: String
    public let partial: Bool
  }

  private struct Job: Decodable {
    let job_id: String
    let status: String
    let usage: Usage?
    struct Usage: Decodable { let pages_failed: Int? }
  }

  private struct Output: Decodable {
    let job_id: String
    let type: String
    let status: String
    let documents: [Document]
    struct Document: Decodable {
      let partial: Bool?
      let page_count: Int?
      let pages: [Page]?
    }
    struct Page: Decodable {
      let page_num: Int?
      let blocks: [Block]?
      let status: String?
    }
    struct Block: Decodable {
      let reading_order: Int?
      let text: String?
      let layout_tag: String?
    }
  }

  static func load(_ url: URL) throws -> Data {
    guard url.isFileURL, url.host == nil || url.host == "" || url.host == "localhost" else {
      throw Failure.unreadable
    }
    let fd = url.withUnsafeFileSystemRepresentation { path in
      path.map { Darwin.open($0, O_RDONLY | O_CLOEXEC | O_NONBLOCK | O_NOFOLLOW) } ?? -1
    }
    guard fd >= 0 else { throw Failure.unreadable }
    let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: true)
    defer { try? handle.close() }
    var info = stat()
    guard fstat(fd, &info) == 0, info.st_mode & S_IFMT == S_IFREG, info.st_size > 0 else {
      throw Failure.unreadable
    }
    guard info.st_size <= fileLimit else { throw Failure.tooLarge }
    guard let data = try? handle.read(upToCount: fileLimit + 1), data.count == info.st_size else {
      throw Failure.unreadable
    }
    return data
  }

  static func upload(_ data: Data, language: String) throws -> URLRequest {
    guard data.count <= fileLimit else { throw Failure.tooLarge }
    guard languages.contains(where: { $0.1 == language }) else { throw Failure.unsupported }
    let file: (name: String, mime: String)
    if data.starts(with: "%PDF-".utf8) {
      guard let provider = CGDataProvider(data: data as CFData),
            let pdf = CGPDFDocument(provider), !pdf.isEncrypted, pdf.numberOfPages > 0 else {
        throw Failure.unreadable
      }
      guard pdf.numberOfPages <= 20 else { throw Failure.tooManyPages }
      file = ("document.pdf", "application/pdf")
    } else {
      guard let image = CGImageSourceCreateWithData(data as CFData, nil),
            let type = CGImageSourceGetType(image) as String?,
            [UTType.png.identifier, UTType.jpeg.identifier].contains(type),
            CGImageSourceGetCount(image) == 1,
            let props = CGImageSourceCopyPropertiesAtIndex(image, 0, nil) as? [CFString: Any],
            let width = props[kCGImagePropertyPixelWidth] as? Int, width > 0,
            let height = props[kCGImagePropertyPixelHeight] as? Int, height > 0 else {
        throw Failure.unsupported
      }
      guard width <= 40_000_000 / height else { throw Failure.tooLarge }
      file = type == UTType.png.identifier ? ("document.png", "image/png") : ("document.jpg", "image/jpeg")
    }

    let boundary = "Mitra-" + UUID().uuidString
    var body = Data(capacity: data.count + 512)
    for (key, value) in [("language", language), ("output_format", "json")] {
      body.append(contentsOf: "--\(boundary)\r\nContent-Disposition: form-data; name=\"\(key)\"\r\n\r\n\(value)\r\n".utf8)
    }
    body.append(contentsOf: "--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"\(file.name)\"\r\nContent-Type: \(file.mime)\r\n\r\n".utf8)
    body.append(data)
    body.append(contentsOf: "\r\n--\(boundary)--\r\n".utf8)
    var request = URLRequest(url: endpoint.appendingPathComponent("parse"))
    request.httpMethod = "POST"
    request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
    request.httpBody = body
    return request
  }

  /// https://docs.sarvam.ai/doc-ai/parse/response-format
  /// Submit only once. Cancellation stops local work but cannot retract an upload.
  public static func read(
    _ file: URL, language: String,
    send: @Sendable (URLRequest) async throws -> Data,
    pause: @Sendable () async throws -> Void = { try await Task.sleep(for: .seconds(2)) }
  ) async throws -> Result {
    try Task.checkCancellation()
    let request = try upload(load(file), language: language)
    try Task.checkCancellation()
    let submission = try await send(request)
    guard let first = try? JSONDecoder().decode(Job.self, from: submission),
          first.job_id.wholeMatch(of: /[A-Za-z0-9_-]{1,160}/) != nil else { throw Failure.invalidResponse }
    let job = endpoint.appendingPathComponent(first.job_id)
    var state = first
    let deadline = ContinuousClock.now + .seconds(120)
    for attempt in 0...60 {
      try Task.checkCancellation()
      guard ContinuousClock.now < deadline else { throw Failure.timedOut }
      switch state.status {
      case "completed", "partially_completed":
        let data = try await send(URLRequest(url: job.appendingPathComponent("results")))
        try Task.checkCancellation()
        return try parse(data, id: first.job_id,
                         partial: state.status == "partially_completed" || (state.usage?.pages_failed ?? 0) > 0)
      case "failed", "rejected": throw Failure.failed
      case "pending", "running":
        guard attempt < 60 else { throw Failure.timedOut }
        try await pause()
        try Task.checkCancellation()
        guard ContinuousClock.now < deadline else { throw Failure.timedOut }
        let data = try await send(URLRequest(url: job.appendingPathComponent("status")))
        guard let next = try? JSONDecoder().decode(Job.self, from: data), next.job_id == first.job_id else {
          throw Failure.invalidResponse
        }
        state = next
      default: throw Failure.invalidResponse
      }
    }
    throw Failure.timedOut
  }

  static func parse(_ data: Data, id: String, partial: Bool = false) throws -> Result {
    guard data.count <= resultLimit else { throw Failure.resultTooLarge }
    guard let output = try? JSONDecoder().decode(Output.self, from: data),
          output.job_id == id, output.type == "digitise", output.documents.count == 1,
          let doc = output.documents.first else { throw Failure.invalidResponse }
    guard ["completed", "partially_completed"].contains(output.status) else { throw Failure.failed }
    let pages = doc.pages ?? []
    guard pages.count <= 20 else { throw Failure.invalidResponse }
    var incomplete = partial || output.status == "partially_completed" || doc.partial == true
      || (doc.page_count ?? 0) > pages.count
    var sections = [String]()
    for page in pages.sorted(by: { ($0.page_num ?? .max) < ($1.page_num ?? .max) }) {
      if page.status == "failed" || page.status == "rejected" { incomplete = true; continue }
      let blocks = (page.blocks ?? []).sorted { ($0.reading_order ?? .max) < ($1.reading_order ?? .max) }
      let lines = blocks.compactMap { block -> String? in
        guard var text = block.text else { return nil }
        if block.layout_tag == "table" || text.hasPrefix("<table") {
          // Extract cell text only. Never render HTML or resolve remote resources.
          text = text.replacing(/(?i)<\/tr\s*>/, with: "\n")
            .replacing(/(?i)<\/(?:td|th)\s*>/, with: "\t")
            .replacing(/<[^<>]*>/, with: "")
            .replacingOccurrences(of: "\t\n", with: "\n")
            .replacingOccurrences(of: "&lt;", with: "<").replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&amp;", with: "&")
        }
        text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
      }
      if !lines.isEmpty { sections.append(lines.joined(separator: "\n")) }
    }
    let text = sections.joined(separator: "\n\n")
    guard !text.isEmpty else { throw Failure.noText }
    guard text.utf8.count <= 512 * 1024 else { throw Failure.resultTooLarge }
    return Result(text: text, partial: incomplete)
  }
}
