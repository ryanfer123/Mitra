import Foundation

/// Names are only matched against installed bundles. Spoken text is never a path.
public enum AppCatalog {
  public static func permits(_ id: String?, excluding hidden: Set<String>) -> Bool {
    guard let id, !id.isEmpty else { return false }
    return !hidden.contains { $0.caseInsensitiveCompare(id) == .orderedSame }
  }

  public static func key(_ text: String) -> String {
    text.folding(options:[.caseInsensitive,.diacriticInsensitive],locale:Locale(identifier:"en_US_POSIX"))
      .filter { $0.isLetter || $0.isNumber }
  }

  public static func canonical(_ spoken: String) -> String {
    let short = spoken.lowercased().trimmingCharacters(in:.whitespacesAndNewlines)
      .replacingOccurrences(of:#"^(?:my |the )|(?: app|\.app)$"#,with:"",options:.regularExpression)
    let aliases = ["calender":"calendar","ical":"calendar","vscode":"visualstudiocode",
      "edge":"microsoftedge","chromebrowser":"googlechrome","firefoxbrowser":"firefox","brave":"bravebrowser","chrome":"googlechrome","word":"microsoftword","excel":"microsoftexcel",
      "powerpoint":"microsoftpowerpoint","applemail":"mail","safariapp":"safari",
      "applecalendar":"calendar","applenotes":"notes","applemaps":"maps","applereminders":"reminders"]
    let name = key(short)
    return aliases[name] ?? name
  }

  public static func matchesRunning(_ spoken:String, display:String?, url:URL?) -> Bool {
    let wanted = canonical(spoken)
    guard !wanted.isEmpty, spoken.count <= 96, !spoken.contains(where:{"/:\n".contains($0)}) else { return false }
    return [display,url?.deletingPathExtension().lastPathComponent].compactMap { $0 }.contains { key($0) == wanted }
  }

  public static func candidates(_ spoken:String, among urls:[URL]) -> [URL] {
    let wanted = canonical(spoken)
    guard !wanted.isEmpty, spoken.count <= 96, !spoken.contains(where:{"/:\n".contains($0)}) else { return [] }
    let names = urls.map { key($0.deletingPathExtension().lastPathComponent) }
    let exact = names.indices.filter { names[$0] == wanted }
    if !exact.isEmpty { return exact.map { urls[$0] } }
    let literal = key(spoken)
    let matching = names.indices.filter { names[$0] == literal }
    if !matching.isEmpty { return matching.map { urls[$0] } }
    guard wanted.count >= 4 else { return [] }
    // Allow version suffixes (e.g. CLion 2026.2) without accepting a partial app name.
    return names.indices.filter {
      let suffix = names[$0].dropFirst(wanted.count)
      return names[$0].hasPrefix(wanted) && !suffix.isEmpty && suffix.allSatisfy(\.isNumber)
    }.map { urls[$0] }
  }

  public static func bundles(in roots:[URL]) -> [URL] {
    let fm = FileManager.default
    var results = [URL]()
    var seen = Set<String>()
    for root in roots {
      guard let items = fm.enumerator(at:root,includingPropertiesForKeys:[.isDirectoryKey,.isPackageKey,.isSymbolicLinkKey],
                                     options:[.skipsHiddenFiles,.skipsPackageDescendants],
                                     errorHandler:{ _,_ in true }) else { continue }
      for case let url as URL in items {
        if Task.isCancelled { return [] }
        if items.level >= 4 { items.skipDescendants() }
        guard url.pathExtension.lowercased() == "app" else { continue }
        items.skipDescendants()
        let resolved = url.resolvingSymlinksInPath()
        if resolved.pathExtension.lowercased() == "app", seen.insert(resolved.path).inserted { results.append(resolved) }
      }
    }
    return results
  }
}
