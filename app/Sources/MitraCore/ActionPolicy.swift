// The one place that decides whether an action runs at once, needs the user's click, or is refused.
//
// Where it fits: ActionRunner asks permission(for:) before doing anything. This is Swift code in the
// app, not words in the AI's instructions, so nothing the AI reads on a web page can talk its way past
// it. The words on a card come from the action's own values, never from anything the AI wrote about it.
//
//   type, open an app, music, widgets …      free
//   open a plain web address (github.com)   free
//   a link with ?, # or a name and password  a click: it could carry the user's information out
//   quit an app                              a click: work that isn't saved could be lost
//   file:, javascript: and other schemes     refused

import Foundation

public enum Permission: Equatable, Sendable {
  case free
  case click(Ask)
  case refused(String)
}

/// What the approval card says. Made by code from the action's values.
public struct Ask: Equatable, Sendable {
  public let title: String
  public let details: String?
  /// The button that does it, such as "Quit". Cancel is always beside it.
  public let button: String
  /// A script or command, shown exactly as it will run, in a code box.
  public let code: String?
  /// A red line, such as "This deletes something."
  public let warning: String?

  public init(title: String, details: String? = nil, button: String, code: String? = nil, warning: String? = nil) {
    self.title = title
    self.details = details
    self.button = button
    self.code = code
    self.warning = warning
  }
}

/// `switch` with no `default`, so a new kind of action doesn't compile until someone decides its rule.
public func permission(for action: AppAction) -> Permission {
  switch action {
  // Mitra's own widgets are only windows it opened itself, and any of them can be asked for again.
  case .type, .openApp, .playTrack, .music, .volume, .windows, .widgets:
    return .free
  case .reminder, .event, .note, .meeting, .mailDraft:
    switch PlannerReview.prepare(action) {
    case .success(let plan): return .click(plan.approval)
    case .failure(let issue): return .refused(issue.reason)
    }
  case .readCalendar, .readReminders, .tabs, .goToTab:
    return .free
  case .closeTab(let query):
    return .click(Ask(title: "Close this tab?", details: oneLine(query), button: "Close"))
  case .script(let about, let script):
    // The real card is made from the script as macOS reads it back (scriptCard), never from these words.
    return .click(Ask(title: "Run this script?", details: "Mitra's description: \(oneLine(about))", button: "Run", code: script))
  case .command(let program, let arguments, _):
    return commandRule(program, arguments)
  case .quitApp(let name):
    return .click(Ask(title: "Quit \(oneLine(name))?", details: "Work that isn't saved may be lost.", button: "Quit"))
  case .openSite(let raw, let named):
    guard let url = siteURL(raw) else { return .refused("Mitra only opens web addresses that start with http or https.") }
    if isPlainAddress(url) { return .free }
    // A site the user named out loud this turn, with any path: they asked for it. A user name or
    // password in the address still gets a card.
    if named, url.user() == nil, url.password() == nil { return .free }
    // The site on its own line, and the whole address in the code box: nothing cut off.
    return .click(Ask(title: "Open this link?", details: "On \(url.host() ?? "a website")", button: "Open", code: shown(url)))
  }
}

/// The web address to open: "github.com" becomes https://github.com. Anything that isn't http or https
/// gives nil, so file:, javascript: and app links never open.
public func siteURL(_ raw: String) -> URL? {
  let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
  guard !text.isEmpty, !text.contains(where: { $0.isWhitespace }) else { return nil }
  let lower = text.lowercased()
  let withScheme: String
  if lower.hasPrefix("https://") || lower.hasPrefix("http://") {
    withScheme = text
  } else if !text.contains(":") {
    withScheme = "https://" + text
  } else {
    return nil  // some other scheme, such as file: or javascript:
  }
  guard let url = URL(string: withScheme), let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
    let host = url.host(), host.contains(".") || host == "localhost"
  else { return nil }
  return url
}

/// Big sites whose pages open without a click whatever the path, because nobody but the site can see
/// what was asked for: "open my repo" goes straight to github.com/jaibhasin/mitra.
private let wellKnownSites: [String] = [
  "github.com", "gitlab.com", "youtube.com", "youtu.be", "google.com", "wikipedia.org", "x.com", "twitter.com",
  "linkedin.com", "reddit.com", "spotify.com", "apple.com", "stackoverflow.com", "npmjs.com", "openui.com",
  "openai.com", "anthropic.com", "claude.ai", "vercel.com", "notion.so", "figma.com", "amazon.in", "amazon.com",
]

/// Subdomains of the sites above that the site itself runs. Others, such as script.google.com or
/// sites.google.com, host pages anyone can make, which would see the path.
private let ownSubdomains: Set<String> = [
  "www.", "m.", "mobile.", "music.", "maps.", "open.", "gist.", "support.", "developer.", "platform.", "help.",
]

private func isWellKnown(_ host: String) -> Bool {
  let bare = host.hasSuffix(".") ? String(host.dropLast()) : host
  return wellKnownSites.contains { site in
    if bare == site { return true }
    guard bare.hasSuffix("." + site) else { return false }
    let front = String(bare.dropLast(site.count))  // such as "www." or "en."
    if site == "wikipedia.org" { return front.count <= 12 && front.dropLast().allSatisfy { $0.isLetter || $0 == "-" } }
    return ownSubdomains.contains(front)
  }
}

/// A path that sends the browser on to another site, such as google.com/amp/s/… or /url, /redirect.
private func leadsElsewhere(_ path: String) -> Bool {
  let first = path.split(separator: "/").first.map { $0.lowercased() } ?? ""
  return ["amp", "url", "redirect", "redir", "out", "away", "exit", "r", "l", "link", "aclk", "go"].contains(first)
}

/// Opens without a click: a well-known site with any path, or any other site's front page. A path on
/// a site nobody knows could carry information out (attacker.example/<your calendar>), and so could a
/// long made-up name in front of it, so those get a card. A ?, a #, a user name, a port, and a server
/// on this Mac or the home network (localhost, an IP address, a .local name) always get a card.
public func isPlainAddress(_ url: URL) -> Bool {
  guard url.query() == nil, url.fragment() == nil, url.user() == nil, url.password() == nil, url.port == nil,
    let host = url.host()?.lowercased()
  else { return false }
  let isNumbers = host.allSatisfy { $0.isNumber || $0 == "." } || host.contains(":")
  guard host != "localhost", !host.hasSuffix(".localhost"), !host.hasSuffix(".local"), !isNumbers else { return false }
  if isWellKnown(host), !leadsElsewhere(url.path()) { return true }
  let labels = host.split(separator: ".")
  let frontPage = url.path() == "" || url.path() == "/"
  return frontPage && labels.count <= 3 && labels.allSatisfy { $0.count <= 24 }
}

/// The address as the card shows it: whole, without "https://".
private func shown(_ url: URL) -> String {
  let full = url.absoluteString
  return full.range(of: "://").map { String(full[$0.upperBound...]) } ?? full
}

/// The card for a script, from its read-back form: what Mitra says it does, which apps it controls,
/// and a red line when it deletes something. Nil, with the reason, if it may not run at all.
public func scriptCard(about: String, readBack: String) -> Result<Ask, ScriptRefusal> {
  if let problem = scriptProblem(readBack) { return .failure(ScriptRefusal(reason: problem)) }
  let controls = scriptControls(readBack)
  var details = "Mitra's description: \(oneLine(about))"
  if !controls.isEmpty { details += "\nControls: \(controls.joined(separator: ", "))" }
  return .success(
    Ask(title: "Run this script?", details: details, button: "Run", code: readBack, warning: scriptDeletes(readBack) ? "This deletes something." : nil))
}

public struct ScriptRefusal: Error, Equatable, Sendable {
  public let reason: String
}

/// Names come from the AI, so a line break can't make the card's title look like two lines.
private func oneLine(_ text: String) -> String {
  String(text.split(whereSeparator: \.isNewline).joined(separator: " ").prefix(60))
}
