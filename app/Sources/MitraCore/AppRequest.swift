import Foundation

/// Keep the app name separate from the work requested inside it. Only
/// explicit requests at the start of the user's own words qualify.
public enum AppRequest {
  private static let apps = MacPlan.apps.keys.reduce(into: ["calender":"Calendar", "ical":"Calendar",
    "text edit":"TextEdit", "mail":"Mail", "apple mail":"Mail", "apple maps":"Maps",
    "apple calendar":"Calendar", "apple notes":"Notes", "apple reminders":"Reminders"]) {
      $0[$1.lowercased()] = $1
    }

  static func command(_ raw: String) -> String {
    raw.split(whereSeparator: \.isWhitespace).joined(separator:" ")
      .trimmingCharacters(in:CharacterSet(charactersIn:".!?"))
      .replacingOccurrences(of:#"(?i)^(?:(?:can|could|would|will) you |please |mitra,? |use (?:my|this) mac to |control my mac[,:.?!]? )+| please$"#,with:"",options:.regularExpression)
  }

  private static func name(_ words: String) -> String? {
    apps[words.lowercased().replacingOccurrences(of: #"^(?:my|the) | app$"#,with:"",options:.regularExpression)]
  }

  /// Only a list of complete, recognised app names is eligible for multiple launches.
  static func launches(_ raw: String) -> [String]? {
    let line = command(raw).lowercased()
    guard let prefix = line.prefixMatch(of: /(?:open|launch|bring up)\s/) else { return nil }
    let tail = String(line[prefix.range.upperBound...])
      .replacingOccurrences(of:#"(?:, ?| )(?:and then |then |and |& )(?:open |launch )?|, ?"#,with:"\n",options:.regularExpression)
    let parts = tail.components(separatedBy:"\n")
    guard (2...4).contains(parts.count), !line.contains(/\b(?:don’t|don't|do not|never|instead of|without)\b/) else { return nil }
    let found = parts.compactMap { part -> String? in
      if let known = name(part) { return known }
      guard part.count <= 52, part.wholeMatch(of:/[\p{L}\p{N}][\p{L}\p{N} .+’\-]*/) != nil,
            !part.contains(/\b(?:show|add|prepare|write|put|switch|start|read|save|new|set|go|do|use|select|find|search|click|press|remind|take|play|send|compose|create|draft|zoom|open|close|delete|schedule|type|make|move|place|on|to|in|please|never|without|calculate|change|enter|turn|check|book)\b/),
            !part.contains(/^(?:the |my )?(?:stopwatch|alarms|timers|settings|preferences|stop watch)$/) else { return nil }
      return part
    }
    return found.count == parts.count && Set(found).count == parts.count ? found : nil
  }

  static func destination(_ raw: String) -> (app:String, task:String)? {
    let line = command(raw)
    guard let match = line.wholeMatch(of: /(?i)(?:open|launch|bring up|go to|switch to) (.+?)(?:,? (?:and then|then|and|to) |, )(.+)/),
          let app = name(String(match.1)) else { return nil }
    return (app,String(match.2))
  }

  /// These are handled by the planner with an immutable review before any write.
  static func needsPlanner(_ raw: String) -> Bool {
    guard let (app,task) = destination(raw) else { return false }
    switch app {
    case "Calendar": return task.lowercased().contains(/^((?:please )?(?:add|create|schedule|book|set up|put|block|plan))\b/)
    case "Reminders": return task.lowercased().contains(/^(?:please )?(?:add|create|set|remind|make)\b/)
    case "Notes": return task.lowercased().contains(/^(?:please )?(?:add|create|save|write|make|take|note|jot)\b/)
    case "Mail": return task.lowercased().contains(/^(?:please )?(?:draft|compose|write|prepare|create)\b/)
    default: return false
    }
  }

  static func singleName(_ raw: String) -> String? {
    let line = command(raw).lowercased()
    guard let prefix = line.prefixMatch(of: /(?:open|launch|bring up)\s/) else { return nil }
    let label = String(line[prefix.range.upperBound...])
    if let exact = name(label) { return exact }
    guard label.count <= 70, !label.contains(/(?:,|\b(?:and|then|to|instead|without|do not|don’t|never|in|at|on)\b)/) else { return nil }
    return label
  }
}
