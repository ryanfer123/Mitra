import Foundation
import MitraCore
import Testing

struct DictationClipTests {
  private let samples = Data([0x34, 0x12, 0x00, 0x80, 0xff, 0x7f])

  @Test func usesExactClipEndpointWithoutUserInformation() throws {
    let request = try DictationClip.request(pcm: samples, context: .plain)
    #expect(request.httpMethod == "POST")
    #expect(request.url?.absoluteString == "https://api.sarvam.ai/v2/dictate")
    #expect(request.allHTTPHeaderFields?.count == 1)
    #expect(request.value(forHTTPHeaderField: "Content-Type")?.hasPrefix("multipart/form-data; boundary=") == true)
  }

  @Test func multipartUsesMatchingBoundariesAndUniqueFields() throws {
    let request = try DictationClip.request(pcm: samples, context: .plain)
    let header = try #require(request.value(forHTTPHeaderField: "Content-Type"))
    let boundary = try #require(header.components(separatedBy: "boundary=").last)
    let body = try #require(request.httpBody)
    let parts = String(decoding: body, as: UTF8.self).components(separatedBy: "--" + boundary)
    try #require(parts.count == 6)
    #expect(parts[0].isEmpty)
    #expect(parts[1] == "\r\nContent-Disposition: form-data; name=\"language_code\"\r\n\r\nauto\r\n")
    #expect(parts[2] == "\r\nContent-Disposition: form-data; name=\"mode\"\r\n\r\ncodemix\r\n")
    #expect(parts[3].hasPrefix("\r\nContent-Disposition: form-data; name=\"style\"\r\n\r\n{"))
    #expect(parts[4].hasPrefix("\r\nContent-Disposition: form-data; name=\"file\"; filename=\"clip.wav\"\r\nContent-Type: audio/wav\r\n\r\nRIFF"))
    #expect(parts[5] == "--\r\n")
  }

  @Test func encodesPCMWithLittleEndianWaveHeader() throws {
    let request = try DictationClip.request(pcm: samples, context: .notes)
    let body = try #require(request.httpBody)
    let start = try #require(body.range(of: Data("RIFF".utf8))).lowerBound
    let end = start + 44 + samples.count
    try #require(end <= body.count)
    var expected = Data("RIFF".utf8)
    expected.append(contentsOf: [42, 0, 0, 0])
    expected.append(contentsOf: "WAVEfmt ".utf8)
    expected.append(contentsOf: [
      16, 0, 0, 0, 1, 0, 1, 0, 0x80, 0x3e, 0, 0, 0x00, 0x7d, 0, 0, 2, 0, 16, 0,
    ])
    expected.append(contentsOf: "data".utf8)
    expected.append(contentsOf: [6, 0, 0, 0])
    expected.append(samples)
    #expect(body[start..<end] == expected)
    #expect(body[end...].starts(with: "\r\n--".utf8))
  }

  @Test func sendsOnlyFormattingRulesForEachDestination() throws {
    var rules = Set<String>()
    for context in [DictationClip.Context.mail, .chat, .notes, .plain] {
      let request = try DictationClip.request(pcm: samples, context: context)
      let body = try #require(request.httpBody)
      let start = try #require(body.range(of: Data("name=\"style\"\r\n\r\n".utf8))).upperBound
      let end = try #require(body[start...].range(of: Data("\r\n".utf8))).lowerBound
      let style = try JSONDecoder().decode([String: String].self, from: body[start..<end])
      #expect(style.count == 2)
      #expect(style["preset"] == "clean")
      let rule = try #require(style["rules"])
      #expect(rule.contains("Do not add content"))
      #expect(rule.count <= 2000)
      rules.insert(rule)
    }
    #expect(rules.count == 4)
  }

  @Test func requiresCompleteSamples() {
    for pcm in [Data(), Data([1]), Data([1, 0, 1])] {
      #expect(throws: DictationClip.Failure.invalidAudio) {
        try DictationClip.request(pcm: pcm, context: .plain)
      }
    }
  }

  @Test func acceptsExactlyThirtySeconds() throws {
    let pcm = Data(repeating: 1, count: 960_000)
    let request = try DictationClip.request(pcm: pcm, context: .chat)
    #expect(try #require(request.httpBody).count > pcm.count)
  }

  @Test func rejectsOneExtraSampleInsteadOfTruncating() {
    #expect(throws: DictationClip.Failure.tooLong) {
      try DictationClip.request(pcm: Data(count: 960_002), context: .plain)
    }
  }

  @Test func prefersFinishedTextOverTranscriptAndOtherOutput() throws {
    let body = #"{"text":" Wednesday. ","transcript":"um Tuesday, no Wednesday","degraded":null,"output":{"text":"Other."}}"#
    let result = try DictationClip.parse(Data(body.utf8))
    #expect(result.text == "Wednesday.")
    #expect(!result.degraded)
  }

  @Test func preservesHindiAndEnglishAcrossParagraphs() throws {
    let body = #"{"text":"नमस्ते Neha,\n\nकल 3 बजे meeting है।\n","degraded":null}"#
    let result = try DictationClip.parse(Data(body.utf8))
    #expect(result.text == "नमस्ते Neha,\n\nकल 3 बजे meeting है।")
  }

  @Test func degradedTextIsUsableAndFlagged() throws {
    let body = #"{"text":"Um, tomorrow","degraded":"timeout"}"#
    let result = try DictationClip.parse(Data(body.utf8))
    #expect(result.text == "Um, tomorrow")
    #expect(result.degraded)
  }

  @Test func silenceDoesNotFallBackToTranscript() {
    for body in [#"{"text":"","language_code":null,"degraded":null}"#,
                 #"{"text":" \n\t ","transcript":"um","degraded":"timeout"}"#] {
      #expect(throws: DictationClip.Failure.noSpeech) { try DictationClip.parse(Data(body.utf8)) }
    }
  }

  @Test func malformedResultsNeverBecomeDrafts() {
    for body in ["", "[]", "{}", #"{"text":4,"degraded":null}"#, #"{"text":"Hi","degraded":false}"#,
                 #"{"transcript":"Hello","degraded":null}"#, #"{"text":"Hi"}"#,
                 #"{"text":"A\u0000B","degraded":null}"#] {
      #expect(throws: DictationClip.Failure.invalidResponse) { try DictationClip.parse(Data(body.utf8)) }
    }
  }
}
