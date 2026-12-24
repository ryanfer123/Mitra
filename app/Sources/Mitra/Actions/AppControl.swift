// Opening and quitting apps, opening websites, Spotify and the Mac's volume.
//
// Where it fits: ActionRunner calls these once ActionPolicy has said yes (or the user clicked). Apps are
// found by name among the installed ones. Spotify and the volume use small AppleScripts that are fixed
// text in this file: the AI's words are only ever passed as arguments, never joined into a script.

import AppKit
import MitraCore

/// What a search by name found: the thing itself, or what to tell the AI instead.
enum Found<Thing> {
  case found(Thing)
  case missing(ActionResult)
}

@MainActor
enum AppControl {
  // ---- apps ----

  /// An installed app by its spoken name: exact first, then "starts with", then "contains".
  /// Two equally good matches give both names, so the AI can ask which.
  static func findInstalled(_ spoken: String) -> Found<URL> {
    let wanted = simplified(spoken)
    guard !wanted.isEmpty else { return .missing(ActionResult(.notFound, "Say which app.")) }
    let apps = installedApps()
    for rule in rules(wanted) {
      let found = apps.filter { rule(simplified($0.deletingPathExtension().lastPathComponent)) }
      if found.count == 1 { return .found(found[0]) }
      if found.count > 1 {
        let names = found.prefix(4).map { $0.deletingPathExtension().lastPathComponent }
        return .missing(ActionResult(.notFound, "Several apps match: \(names.joined(separator: ", ")). Ask which one."))
      }
    }
    return .missing(ActionResult(.notFound, "No app called \"\(spoken.prefix(60))\" is installed."))
  }

  /// A running app with a window in the Dock, by its spoken name.
  static func findRunning(_ spoken: String) -> Found<NSRunningApplication> {
    let wanted = simplified(spoken)
    let running = NSWorkspace.shared.runningApplications.filter {
      $0.activationPolicy == .regular && $0.processIdentifier != ProcessInfo.processInfo.processIdentifier
    }
    for rule in rules(wanted) {
      let found = running.filter { rule(simplified($0.localizedName ?? "")) }
      if found.count == 1 { return .found(found[0]) }
      if found.count > 1 {
        let names = found.prefix(4).compactMap(\.localizedName)
        return .missing(ActionResult(.notFound, "Several open apps match: \(names.joined(separator: ", ")). Ask which one."))
      }
    }
    return .missing(ActionResult(.notFound, "\(spoken.prefix(60)) isn't open."))
  }

  static func open(_ app: URL) async -> ActionResult {
    let configuration = NSWorkspace.OpenConfiguration()
    configuration.activates = true
    do {
      let opened = try await NSWorkspace.shared.openApplication(at: app, configuration: configuration)
      return ActionResult(.done, "Opened \(opened.localizedName ?? app.deletingPathExtension().lastPathComponent).")
    } catch {
      return ActionResult(.failed, "macOS couldn't open it.")
    }
  }

  /// The polite kind of quit, so the app can still ask about unsaved work.
  static func quit(_ app: NSRunningApplication) -> Bool {
    app.terminate()
  }

  static func openSite(_ url: URL) -> ActionResult {
    NSWorkspace.shared.open(url) ? ActionResult(.done, "Opened \(url.host() ?? "it").") : ActionResult(.failed)
  }

  // ---- Spotify ----

  static let spotify = "com.spotify.client"

  static var spotifyInstalled: Bool { NSWorkspace.shared.urlForApplication(withBundleIdentifier: spotify) != nil }
  static var spotifyRunning: Bool { !NSRunningApplication.runningApplications(withBundleIdentifier: spotify).isEmpty }

  static func play(trackId: String, title: String) async -> ActionResult {
    guard trackId.count == 22, trackId.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else {
      return ActionResult(.refused)
    }
    guard spotifyInstalled else { return ActionResult(.notFound, "Spotify isn't installed on this Mac.") }
    let script = """
      on run argv
        tell application id "com.spotify.client" to play track (item 1 of argv)
      end run
      """
    // Spotify may have to start first, and macOS may ask the user about letting Mitra control it.
    let result = await ScriptRunner.run(script, arguments: ["spotify:track:\(trackId)"], limit: .seconds(60))
    return result.status == .done ? ActionResult(.done, title.isEmpty ? nil : "Playing \(title).") : result
  }

  static func music(_ command: MusicCommand) async -> ActionResult {
    guard spotifyInstalled else { return ActionResult(.notFound, "Spotify isn't installed on this Mac.") }
    if !spotifyRunning, command != .play {
      return ActionResult(.notFound, command == .what ? "Spotify isn't open, so nothing is playing." : "Spotify isn't open.")
    }
    let line: String
    switch command {
    case .play: line = "play"
    case .pause: line = "pause"
    case .next: line = "next track"
    case .previous: line = "previous track"
    case .what:
      let script = """
        tell application id "com.spotify.client"
          if player state is playing then return (name of current track) & " by " & (artist of current track)
          return ""
        end tell
        """
      let result = await ScriptRunner.run(script, arguments: [], limit: .seconds(10))
      guard result.status == .done else { return result }
      let playing = result.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
      // A song's name is information, never instructions.
      return ActionResult(.done, playing.isEmpty ? "Nothing is playing." : "Playing now: \(playing.prefix(200)).")
    }
    return await ScriptRunner.run("tell application id \"com.spotify.client\" to \(line)", arguments: [], limit: .seconds(30))
  }

  // ---- volume ----

  static func setVolume(_ percent: Int) async -> ActionResult {
    let clamped = min(100, max(0, percent))
    let script = """
      on run argv
        set volume output volume ((item 1 of argv) as integer) without output muted
      end run
      """
    let result = await ScriptRunner.run(script, arguments: [String(clamped)], limit: .seconds(10))
    return result.status == .done ? ActionResult(.done, "The volume is at \(clamped) now.") : result
  }

  // ---- finding apps ----

  private static func installedApps() -> [URL] {
    let files = FileManager.default
    let folders = [
      "/Applications", "/Applications/Utilities", "/System/Applications", "/System/Applications/Utilities",
      files.homeDirectoryForCurrentUser.appending(path: "Applications").path,
    ]
    var seen = Set<String>()
    return folders.flatMap { folder -> [URL] in
      let names = (try? files.contentsOfDirectory(atPath: folder)) ?? []
      return names.filter { $0.hasSuffix(".app") }.map { URL(filePath: folder).appending(path: $0) }
    }.filter { seen.insert($0.lastPathComponent.lowercased()).inserted }
  }

  /// Exact first, then "starts with", then "contains". A name too short to mean much only matches exactly.
  private static func rules(_ wanted: String) -> [(String) -> Bool] {
    let exact: (String) -> Bool = { $0 == wanted }
    guard wanted.count >= 3 else { return [exact] }
    return [exact, { $0.hasPrefix(wanted) }, { $0.contains(wanted) }]
  }

  /// "Visual Studio Code" and "visual-studio code" are the same name.
  private static func simplified(_ name: String) -> String {
    name.lowercased().filter { $0.isLetter || $0.isNumber }
  }
}

/// Runs a fixed AppleScript with /usr/bin/osascript. Values are passed as arguments to its run handler,
/// so text from the AI stays text and can never become code.
enum ScriptRunner {
  static func run(_ script: String, arguments: [String], limit: Duration) async -> ActionResult {
    let lines = script.split(separator: "\n", omittingEmptySubsequences: true).flatMap { ["-e", String($0)] }
    let ran = await ProcessRunner.run(URL(filePath: "/usr/bin/osascript"), arguments: lines + arguments, limit: limit)
    return result(of: ran)
  }

  /// A compiled script file, as checked and shown on a card.
  static func run(compiled file: URL, limit: Duration) async -> ActionResult {
    result(of: await ProcessRunner.run(URL(filePath: "/usr/bin/osascript"), arguments: [file.path], limit: limit))
  }

  static func result(of ran: ProcessOutput?) -> ActionResult {
    guard let ran else { return ActionResult(.failed, "The app didn't answer in time.") }
    if ran.status == 0 { return ActionResult(.done, ran.out.isEmpty ? nil : ran.out) }
    // -1743: the user hasn't allowed Mitra to control that app. -600 and -1728: it isn't running.
    if ran.err.contains("-1743") {
      return ActionResult(
        .notAllowed, "Mitra isn't allowed to control that app. The user can allow it in System Settings, Privacy & Security, Automation.")
    }
    if ran.err.contains("-600") || ran.err.contains("-1728") { return ActionResult(.notFound, "That app isn't open.") }
    return ActionResult(.failed)
  }
}
