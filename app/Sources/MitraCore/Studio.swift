import Foundation

/// Small, user-initiated Content Studio operations. Requests never carry
/// the source file name, local path or account key in their body.
public enum Studio {
  public static let voiceLanguages = ["en-IN","hi-IN","bn-IN","gu-IN","kn-IN","ml-IN","mr-IN","od-IN","pa-IN","ta-IN","te-IN"]
  public static let maxClipBytes = 12 * 1024 * 1024

  public static func voiceover(_ script:String,speaker:String,language:String) throws -> URLRequest {
    guard voiceLanguages.contains(language), SarvamWorkspace.valid(speaker),
          (1...2500).contains(script.unicodeScalars.count),
          !script.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else { throw MacPlan.Issue.invalid }
    return try SarvamService.speech(script,speaker:speaker == "narration" ? "ishita" : speaker,language:language)
  }

  public static func audio(_ data:Data) throws -> Data {
    struct Response:Decodable { let audios:[Data] }
    guard data.count <= 64 * 1024 * 1024 else { throw MacPlan.Issue.invalid }
    let response = try JSONDecoder().decode(Response.self,from:data)
    guard response.audios.count == 1, let wav = response.audios.first, wav.count > 44,
          wav.prefix(4) == Data("RIFF".utf8), wav[8..<12] == Data("WAVE".utf8) else {
      throw MacPlan.Issue.invalid
    }
    return wav
  }

  public static func transcription(_ clip:Data, format:String, duration:Double) throws -> URLRequest {
    guard duration.isFinite, duration > 0, duration <= 30, (1...maxClipBytes).contains(clip.count),
          let mime = ["mp3":"audio/mpeg","wav":"audio/wav"][format] else { throw MacPlan.Issue.invalid }
    let boundary = "Mitra-" + UUID().uuidString
    var request = URLRequest(url:URL(string:"https://api.sarvam.ai/speech-to-text")!)
    request.httpMethod = "POST"
    request.setValue("multipart/form-data; boundary=" + boundary,forHTTPHeaderField:"Content-Type")
    var body = Data()
    for (name,value) in [("model","saaras:v4"),("mode","transcribe")] {
      body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"\(name)\"\r\n\r\n\(value)\r\n".utf8))
    }
    body.append(Data("--\(boundary)\r\nContent-Disposition: form-data; name=\"file\"; filename=\"clip.\(format)\"\r\nContent-Type: \(mime)\r\n\r\n".utf8))
    body.append(clip)
    body.append(Data("\r\n--\(boundary)--\r\n".utf8))
    request.httpBody = body
    return request
  }

  public static func transcript(_ data:Data) throws -> String {
    struct Response:Decodable { let transcript:String }
    guard data.count <= 512_000 else { throw MacPlan.Issue.invalid }
    return try JSONDecoder().decode(Response.self,from:data).transcript.trimmingCharacters(in:.whitespacesAndNewlines)
  }
}
