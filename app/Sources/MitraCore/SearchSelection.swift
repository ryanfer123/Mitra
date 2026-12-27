import Foundation

/// Only relative geometry leaves the Mac. The caller owns the live controls
/// and must recheck the selected control before pressing it.
public struct SearchSelection {
  public struct Option: Equatable, Sendable, Encodable {
    public let sameParent: Bool
    public let sameRow: Bool
    public let distance: Int

    public init(sameParent: Bool, sameRow: Bool, distance: Int) {
      self.sameParent = sameParent
      self.sameRow = sameRow
      self.distance = distance
    }
  }

  public static func request(options: [Option], model: String) throws -> URLRequest {
    guard (1...32).contains(options.count), options.allSatisfy({ $0.distance >= 0 }) else {
      throw MacPlan.Issue.invalid
    }
    let instruction = """
      Choose the primary form's submit button among these localized Search buttons.
      Use the closest button in the same row with the same parent as the search field.
      Avoid suggestions. Return only JSON {"index":0} with the zero-based array index.
      Return {"index":-1} if no safe choice exists or equally good candidates are tied.
      """
    let input = try JSONEncoder().encode(options)
    let body: [String:Any] = [
      "model":model == "gemma4" ? model : "sarvam-105b-conversations",
      "messages":[["role":"system","content":instruction],["role":"user","content":String(decoding:input,as:UTF8.self)]],
      "response_format":["type":"json_object"],"max_tokens":64,"temperature":0,"stream":false
    ]
    var request = URLRequest(url:URL(string:"https://api.sarvam.ai/v2/chat/completions")!)
    request.httpMethod = "POST"
    request.setValue("application/json",forHTTPHeaderField:"Content-Type")
    request.timeoutInterval = 8
    request.httpBody = try JSONSerialization.data(withJSONObject:body)
    return request
  }

  public static func selected(_ data: Data, count: Int) -> Int? {
    guard (1...32).contains(count), data.count <= 65536,
          let root = try? JSONSerialization.jsonObject(with:data) as? [String:Any],
          let choices = root["choices"] as? [[String:Any]], choices.count == 1,
          let choice = choices.first, choice["finish_reason"] as? String == "stop",
          let message = choice["message"] as? [String:Any],
          message["tool_calls"] == nil || message["tool_calls"] is NSNull,
          let content = message["content"] as? String, content.utf8.count <= 128,
          let match = content.wholeMatch(of: /[ \r\n\t]*\{[ \r\n\t]*"index"[ \r\n\t]*:[ \r\n\t]*(0|[1-9][0-9]?)[ \r\n\t]*\}[ \r\n\t]*/),
          let index = Int(match.1), index < count else { return nil }
    return index
  }
}
