import Foundation
import Testing
@testable import MitraCore

@Suite struct StudioTests {
  @Test func voiceoverAndExport() throws {
    let request = try Studio.voiceover("नमस्ते",speaker:"narration",language:"hi-IN")
    #expect(request.url?.absoluteString == "https://api.sarvam.ai/text-to-speech")
    let payload = try JSONDecoder().decode([String:String].self,from:#require(request.httpBody))
    #expect(payload["speaker"] == "ishita")
    #expect(payload["output_audio_codec"] == "wav")
    #expect(payload["language_code"] == "hi-IN")
    for invalid in ["  ",String(repeating:"a",count:2501)] {
      #expect(throws:MacPlan.Issue.self) { try Studio.voiceover(invalid,speaker:"ishita",language:"hi-IN") }
    }
    let wav = Data("RIFF1234WAVE".utf8) + Data(repeating:0,count:40)
    let response = try JSONEncoder().encode(["audios":[wav]])
    #expect(try Studio.audio(response) == wav)
    for parts in [[],[wav,wav],[Data("incorrect".utf8)]] {
      let bad = try JSONEncoder().encode(["audios":parts])
      #expect(throws:MacPlan.Issue.self) { try Studio.audio(bad) }
    }
  }

  @Test func shortClip() throws {
    let bytes = Data([0,1,255,2,3,4])
    let request = try Studio.transcription(bytes,format:"wav",duration:30)
    #expect(request.url?.absoluteString == "https://api.sarvam.ai/speech-to-text")
    let body = try #require(request.httpBody)
    #expect(body.range(of:bytes) != nil)
    let form = String(decoding:body,as:UTF8.self)
    #expect(form.contains("saaras:v4") && form.contains("filename=\"clip.wav\""))
    #expect(form.contains("Content-Type: audio/wav"))
    for time in [-1,0,30.1,.infinity,.nan] {
      #expect(throws:MacPlan.Issue.self) { try Studio.transcription(bytes,format:"wav",duration:time) }
    }
    #expect(throws:MacPlan.Issue.self) { try Studio.transcription(bytes,format:"wav\r\n",duration:2) }
    #expect(throws:MacPlan.Issue.self) { try Studio.transcription(Data(),format:"wav",duration:1) }
    #expect(try Studio.transcript(Data(#"{"transcript":" नमस्ते "}"#.utf8)) == "नमस्ते")
  }

  @Test func draftOnly() throws {
    let request = try SarvamWorkspace.draftBrief("Plan a workshop")
    #expect(request.url?.absoluteString == "https://api.sarvam.ai/v2/chat/completions")
    #expect(request.httpMethod == "POST")
    #expect(throws:MacPlan.Issue.self) { try SarvamWorkspace.draftBrief(" ") }
    let response = #"{"choices":[{"finish_reason":"stop","message":{"content":"A draft"}}]}"#
    #expect(try SarvamWorkspace.brief(Data(response.utf8)) == "A draft")
    let truncated = response.replacingOccurrences(of:"stop",with:"length")
    #expect(throws:MacPlan.Issue.self) { try SarvamWorkspace.brief(Data(truncated.utf8)) }
  }
}
