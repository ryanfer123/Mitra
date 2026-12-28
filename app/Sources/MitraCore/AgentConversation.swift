import Foundation

/// Voice Agents runtime contract from @sarvam/voice-agents-sdk 0.0.42.
/// A short-lived WebSocket URL, never an API key, authenticates the audio stream.
public enum AgentConversation {
  public static func session(org:String, workspace:String, app:String, version:Int) throws -> URLRequest {
    guard [org,workspace,app].allSatisfy(SarvamWorkspace.valid), version > 0 else { throw MacPlan.Issue.invalid }
    return URLRequest(url:URL(string:"https://apps.sarvam.ai/api/app-runtime/orgs/\(org)/workspaces/\(workspace)/apps/\(app)/url?interaction_type=call&version=\(version)")!)
  }

  public static func socket(_ data:Data) throws -> URL {
    struct Session:Decodable { let url:URL; let reference_id:String }
    let session = try JSONDecoder().decode(Session.self,from:data)
    let url = session.url
    guard !session.reference_id.isEmpty, url.scheme == "wss", url.host()?.lowercased().hasSuffix(".sarvam.ai") == true,
          url.port == nil, url.user() == nil, url.password() == nil, url.fragment == nil else { throw MacPlan.Issue.invalid }
    let separator = url.query() == nil ? "?" : "&"
    let parameters = "user_identifier=\(UUID().uuidString)&user_identifier_type=custom&input_sample_rate=16000&output_sample_rate=16000&interaction_type=call"
    guard let signed = URL(string:url.absoluteString + separator + parameters) else { throw MacPlan.Issue.invalid }
    return signed
  }

  public enum Outbound:Sendable {
    case start, audio(Data), pong(String)
    public func json() throws -> String {
      var body:[String:Any] = ["timestamp":Date().timeIntervalSince1970,"origin":"client"]
      switch self {
      case .start: body["type"] = "client.action.interaction_start"
      case .pong(let id): body["type"] = "client.system.pong"; body["event_id"] = id
      case .audio(let pcm):
        body["type"] = "client.media.audio_chunk"
        body["format"] = "audio/wav"
        body["sample_rate"] = 16000
        body["audio_base64"] = pcm.base64EncodedString()
      }
      return String(decoding:try JSONSerialization.data(withJSONObject:body),as:UTF8.self)
    }
  }

  public struct Event:Decodable,Sendable {
    public let type:String
    public let status,event_id:String?
    public let audio_base64:Data?
  }
}
