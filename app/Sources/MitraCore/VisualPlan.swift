import Foundation

/// One plan per reviewed step. Only these categories cross the network.
/// No coordinates, user text, Accessibility values or screen pixels.
public struct VisualPlan: Sendable {
  public enum Goal:String,Sendable { case selectControl, fillSearch }
  public enum Observation:String,Sendable {
    case unresolved, layoutChanged, uniqueIcon, uniqueLabel, emptySearch, populatedSearch
  }
  public enum Action:String,Sendable {
    case inspectCloser, wait, press, fill, replace, stop
  }
  public let goal:Goal
  public private(set) var history:[String] = []
  public private(set) var pressed = false
  private var ended = false
  public init(_ goal:Goal) { self.goal = goal }

  public func choices(_ state:Observation) -> [Action] {
    // The final search-field question is asked once, even after a long redraw.
    let final = state == .emptySearch || state == .populatedSearch
    guard !ended, history.count < 5 || final else { return [] }
    switch state {
    case .uniqueIcon, .uniqueLabel:
      return pressed ? [] : [.press,.stop]
    case .unresolved, .layoutChanged:
      guard !pressed, history.filter({ $0.hasSuffix(" wait") || $0.hasSuffix(" inspectCloser") }).count < 2 else { return [] }
      return history.contains(where:{ $0.hasSuffix(" inspectCloser") }) ? [.wait,.stop] : [.inspectCloser,.wait,.stop]
    case .emptySearch: return goal == .fillSearch ? [.fill,.stop] : []
    case .populatedSearch: return goal == .fillSearch ? [.replace,.stop] : []
    }
  }

  public func request(_ state:Observation) throws -> URLRequest {
    let options = choices(state)
    guard !options.isEmpty else { throw MacPlan.Issue.limit }
    let instruction = """
      You are replanning one approved Mac task from live local observations. Pick a permitted next action.
      uniqueIcon or uniqueLabel means exactly one verified matching control. Press to select it or reveal search.
      On unresolved prefer inspectCloser for a new detailed scan, then wait for redraw. On layoutChanged wait for a fresh scan.
      If a search field appears, skip revealing it. Fill an emptySearch or replace a populatedSearch.
      The original approved text is bound locally. Never press twice. Stop if unsafe. Reply only as {"action":"..."}.
      """
    let payload:[String:Any] = ["goal":goal.rawValue,"history":history,"observation":state.rawValue,
                               "allowed":options.map(\.rawValue)]
    let content = try JSONSerialization.data(withJSONObject:payload,options:.sortedKeys)
    let body:[String:Any] = ["model":"sarvam-105b-conversations","temperature":0,"max_tokens":96,
      "response_format":["type":"json_object"],"stream":false,
      "messages":[["role":"system","content":instruction],["role":"user","content":String(decoding:content,as:UTF8.self)]]]
    var request = URLRequest(url:URL(string:"https://api.sarvam.ai/v2/chat/completions")!)
    request.httpMethod = "POST"
    request.setValue("application/json",forHTTPHeaderField:"Content-Type")
    request.timeoutInterval = 8
    request.httpBody = try JSONSerialization.data(withJSONObject:body,options:.sortedKeys)
    return request
  }

  public mutating func decide(_ state:Observation, response:Data) throws -> Action {
    guard response.count <= 65536, let root = try JSONSerialization.jsonObject(with:response) as? [String:Any],
          let rows = root["choices"] as? [[String:Any]], rows.count == 1,
          rows[0]["finish_reason"] as? String == "stop", let msg = rows[0]["message"] as? [String:Any],
          msg["refusal"] == nil || msg["refusal"] is NSNull,
          msg["function_call"] == nil || msg["function_call"] is NSNull,
          msg["tool_calls"] == nil || msg["tool_calls"] is NSNull || (msg["tool_calls"] as? [Any])?.isEmpty == true,
          let raw = msg["content"] as? String,
          let item = try JSONSerialization.jsonObject(with:Data(raw.utf8)) as? [String:String],
          item.count == 1, let name = item["action"], let action = Action(rawValue:name),
          choices(state).contains(action) else { throw MacPlan.Issue.invalid }
    history.append(state.rawValue + " " + action.rawValue)
    ended = [.stop,.fill,.replace].contains(action)
    return action
  }

  /// For a search field this Mac has already verified. No answer means the
  /// service is unreachable or busy, so the approved search can continue locally.
  /// A stop, a refusal or an unreadable answer always ends it.
  public mutating func permits(_ state:Observation, response:Data?) -> Bool {
    guard goal == .fillSearch, state == .emptySearch || state == .populatedSearch, !ended else { return false }
    guard let response else { return true }
    guard let action = try? decide(state,response:response) else { ended = true; return false }
    return action != .stop
  }

  /// Record an actual dispatch, never a proposal invalidated by a redraw.
  public mutating func dispatched() { pressed = true }
}
