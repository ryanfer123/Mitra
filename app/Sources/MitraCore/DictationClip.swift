import Foundation

/// Wire format only. The caller supplies authorization and handles HTTP status.
/// https://docs.sarvam.ai/api-reference/dictate/clip
public enum DictationClip {
  public enum Context: Sendable {
    case mail, chat, notes, plain

    // Never send the app name, destination, selected text or surrounding document.
    fileprivate var rules: String {
      switch self {
      case .mail: "Put a spoken greeting on its own line. Separate paragraphs with a blank line."
      case .chat: "Use one paragraph unless the speaker asks for a line break."
      case .notes: "Put explicitly enumerated items on separate lines. Keep ordinary sentences together."
      case .plain: "Keep the speaker's phrasing and requested line breaks."
      }
    }
  }

  public enum Failure: Error, Equatable {
    case invalidAudio, tooLong, invalidResponse, noSpeech
  }

  public struct Result: Sendable {
    public let text: String
    /// The provider returns the raw transcript in text if cleanup was unavailable.
    public let degraded: Bool
  }

  /// Signed 16-bit, little-endian, mono PCM at 16 kHz. Never truncate a sentence to fit.
  public static func request(pcm: Data, context: Context) throws -> URLRequest {
    let sampleRate: UInt32 = 16_000
    let byteRate = sampleRate * 2
    guard !pcm.isEmpty, pcm.count.isMultiple(of: 2) else { throw Failure.invalidAudio }
    guard pcm.count <= 30 * Int(byteRate) else { throw Failure.tooLong }

    let boundary = "Mitra-" + UUID().uuidString
    var body = Data(capacity: pcm.count + 1024)
    func field(_ name: String) {
      body.append(contentsOf: "--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"".utf8)
    }
    field("language_code")
    body.append(contentsOf: "\r\n\r\nauto\r\n".utf8)
    field("mode")
    body.append(contentsOf: "\r\n\r\ncodemix\r\n".utf8)
    field("style")
    body.append(contentsOf: "\r\n\r\n".utf8)
    body.append(try JSONEncoder().encode([
      "preset": "clean",
      "rules": context.rules + " Preserve the spoken languages. Do not add content.",
    ]))
    body.append(contentsOf: "\r\n".utf8)
    field("file")
    body.append(contentsOf: "; filename=\"clip.wav\"\r\nContent-Type: audio/wav\r\n\r\n".utf8)

    // Write the uncompressed RIFF header directly into the form to avoid a second audio buffer.
    func write<T: FixedWidthInteger>(_ value: T) {
      withUnsafeBytes(of: value.littleEndian) { body.append(contentsOf: $0) }
    }
    body.append(contentsOf: "RIFF".utf8)
    write(UInt32(pcm.count + 36))
    body.append(contentsOf: "WAVEfmt ".utf8)
    write(UInt32(16)) // format chunk length
    write(UInt16(1))  // PCM
    write(UInt16(1))  // channels
    write(sampleRate)
    write(byteRate)
    write(UInt16(2))  // bytes per frame
    write(UInt16(16)) // bits per sample
    body.append(contentsOf: "data".utf8)
    write(UInt32(pcm.count))
    body.append(pcm)
    body.append(contentsOf: "\r\n--\(boundary)--\r\n".utf8)

    var request = URLRequest(url: URL(string: "https://api.sarvam.ai/v2/dictate")!)
    request.httpMethod = "POST"
    request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
    request.httpBody = body
    return request
  }

  public static func parse(_ data: Data) throws -> Result {
    guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
          let raw = object["text"] as? String,
          let reason = object["degraded"], reason is NSNull || reason is String else {
      throw Failure.invalidResponse
    }
    let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !text.isEmpty else { throw Failure.noSpeech }
    guard !text.unicodeScalars.contains(where: {
      $0.properties.generalCategory == .control && ![9, 10, 13].contains($0.value)
    }) else { throw Failure.invalidResponse }
    return Result(text: text, degraded: reason is String)
  }
}
