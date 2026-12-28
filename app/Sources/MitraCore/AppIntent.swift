import Foundation

/// Direct requests only. App names are resolved against local bundles at execution time.
public enum AppIntent {
  public static func quitName(_ line: String) -> String? {
    guard let m = line.wholeMatch(of: /(?i)(?:quit|close|exit) (?:out of )?(.{1,80}?)(?: for me)?/),
          m.1.wholeMatch(of: /[\p{L}\p{N}][\p{L}\p{M}\p{N} .+_’'&()\-]*/) != nil,
          !m.1.contains(/(?i)\b(?:all|everything|except|without|then|don't|never|instead|not|tab|tabs|window|windows|force|them|it|this|current)\b/),
          !["finder","mitra","dock","systemuiserver","loginwindow"].contains(AppCatalog.canonical(String(m.1))) else { return nil }
    return String(m.1)
  }

  public static let defaultBrowser = "Default browser"

  /// Use a browser hint for ambiguous phrases like "find hotels in Mumbai".
  /// Explicit "open <app> and search" works with any installed app.
  public static func search(_ line:String) -> (app:String, query:String)? {
    guard !line.contains(/(?i)\b(?:never|don't|don’t|do not|instead of|without|then (?:book|send|buy|delete|click|open))\b/) else { return nil }
    let app: String
    var query: String
    if let m = line.wholeMatch(of: /(?i)search (?:the web|online|the internet) for (.+)/) {
      app = defaultBrowser
      query = String(m.1)
      guard VisibleInput.webQuery(query) else { return nil }
    } else if let m = line.wholeMatch(of: /(?i)(?:open|launch|use|switch to) (.{1,80}?)(?:,? (?:and then|then|and|to) |, )(?:search(?: for)?|find|look up) (.+)/) {
      app = String(m.1)
      query = String(m.2)
    } else if let m = line.wholeMatch(of: /(?i)(?:search(?: for)?|look up|find|open|show me) (.+) (in|on|using|with) (.{1,80})/) {
      app = String(m.3)
      let known = ["bravebrowser","googlechrome","safari","firefox","microsoftedge","arc","vivaldi","opera","orion","zen","duckduckgo"]
      guard known.contains(AppCatalog.canonical(app)) || app.lowercased().hasSuffix(" browser")
              || m.2.lowercased() == "using" else { return nil }
      query = String(m.1)
    } else { return nil }
    query = query.replacingOccurrences(of:#"(?i) for me$"#,with:"",options:.regularExpression)
    guard VisibleInput.plain(query), query.count <= 320, !query.contains("!"), !app.contains(/(?i)\b(?:and|then|instead|without|never|not|in|on|to)\b/),
          !app.contains(where:{ "/:\n".contains($0) }) else { return nil }
    return (app,query)
  }
}
