import Foundation

/// Only a direct request can reach Accessibility. Ordinary questions and tasks
/// continue through Mitra's regular tools, even when addressed to Cowork.
public enum Cowork {
  public static func task(_ raw: String) -> String {
    let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard text.count <= 500, let prefix = text.range(
      of: #"^(?:please\s+)?co[ -]?work(?:\s+mode)?[,:.?!]?\s+"#,
      options: [.regularExpression, .caseInsensitive]) else { return text }
    return String(text[prefix.upperBound...])
  }

  // Keep these direct voice intents aligned with isMacUtility in the helper.
  // Recheck on the Mac before granting access to any controls.
  static func macGoal(_ text: String, addressed: Bool) -> String? {
    let words = text.lowercased().split(whereSeparator: \.isWhitespace).joined(separator: " ")
      .trimmingCharacters(in: CharacterSet(charactersIn: ".!?"))
      .replacingOccurrences(of: #"^(?:(?:can|could|would) you (?:please )?|please )| please$"#, with: "", options: .regularExpression)
    if words.wholeMatch(of: /(?:open|show|bring up|switch to)(?: me)? (?:the )?stop ?watch(?: (?:in|on) (?:the )?clock(?: app)?)?/) != nil {
      return "Open Clock and show the stopwatch."
    }
    if let (app, task) = AppRequest.destination(text), MacPlan.apps[app] != nil,
       words.firstMatch(of: /\b(?:don't|don’t|do not|never|instead of|without)\b/) == nil,
       (words.contains(" my ") || !words.contains(" " + app.lowercased() + " ")) {
      return "Open " + app + " and " + task
    }
    // A plain app launch already has a fast path that needs no screen controls.
    if !addressed, words.wholeMatch(of: /open (?:calculator|clock|maps|notes|reminders|calendar|textedit|weather|stocks|freeform)/) != nil {
      return nil
    }
    guard words.firstMatch(of: /^(?:open|launch|switch to|go to|bring up) (?:the )?(?:calculator|clock|maps|notes|reminders|calendar|textedit|weather|stocks|freeform)(?: app)?(?:$|,? (?:and|then|to|in|on|at) .+)/) != nil,
          words.firstMatch(of: /\b(?:don't|don’t|do not|never|instead of|without)\b/) == nil else { return nil }
    return text
  }
}
