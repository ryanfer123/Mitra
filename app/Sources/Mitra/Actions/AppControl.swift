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

  /// Resolve the whole request before launching any app. Scan away from the UI
  /// thread so a sleeping external disk cannot freeze the notch.
  static func installed() async -> [URL] {
    let running = NSWorkspace.shared.runningApplications.compactMap { $0.activationPolicy == .regular ? $0.bundleURL : nil }
    let found = await scan()
    return found + running.filter { !found.contains($0) && $0.pathExtension == "app" }
  }

  @concurrent private static func scan() async -> [URL] {
    let fm = FileManager.default
    var roots = ["/System/Applications","/Applications","/System/Library/CoreServices/Applications","/System/Cryptexes/App/System/Applications"].map { URL(filePath:$0) }
    roots.append(fm.homeDirectoryForCurrentUser.appending(path:"Applications"))
    let mounts = fm.mountedVolumeURLs(includingResourceValuesForKeys:[.volumeIsLocalKey,.volumeIsReadOnlyKey],options:.skipHiddenVolumes) ?? []
    for volume in mounts where volume.path.hasPrefix("/Volumes/") {
      guard let flags = try? volume.resourceValues(forKeys:[.volumeIsLocalKey,.volumeIsReadOnlyKey]),
            flags.volumeIsLocal == true, flags.volumeIsReadOnly == false else { continue }
      roots.append(volume.appending(path:"Applications"))
    }
    return AppCatalog.bundles(in:roots)
  }

  static func findInstalled(_ spoken: String, in urls:[URL]) -> Found<URL> {
    let wanted = AppCatalog.canonical(spoken)
    let known = MacPlan.apps.merging(["Mail":"com.apple.mail", "Finder":"com.apple.finder", "Safari":"com.apple.Safari"]) { a,_ in a }
    if let id = known.first(where:{ AppCatalog.key($0.key) == wanted })?.value,
       let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier:id),
       url.path.hasPrefix("/System/") || url.path.hasPrefix("/Applications/") { return .found(url) }
    let candidates = AppCatalog.candidates(spoken,among:urls)
    let matches = Set(candidates.map { $0.resolvingSymlinksInPath().path }).compactMap { path -> URL? in
      let url = URL(filePath:path)
      guard let bundle = Bundle(url:url), bundle.executableURL != nil, bundle.bundleIdentifier != nil else { return nil }
      return url
    }
    if matches.count == 1 { return .found(matches[0]) }
    if matches.count > 1 {
      let ids = Set(matches.compactMap { Bundle(url:$0)?.bundleIdentifier })
      if ids.count == 1, let id = ids.first,
         let preferred = NSWorkspace.shared.urlForApplication(withBundleIdentifier:id)?.resolvingSymlinksInPath(),
         matches.contains(where:{ $0.path == preferred.path }) { return .found(preferred) }
      return .missing(ActionResult(.notFound,"Multiple copies found. Open the one you want in Finder."))
    }
    return .missing(ActionResult(.notFound,"I couldn’t find that app. Try its name in Finder."))
  }

  /// A running app with a window in the Dock, by its spoken name.
  static func findRunning(_ spoken: String) -> Found<NSRunningApplication> {
    let wanted = AppCatalog.canonical(spoken)
    guard !wanted.isEmpty else { return .missing(ActionResult(.notFound)) }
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

  static func open(_ app: URL, hidden: ()->Set<String>) async -> ActionResult {
    guard !Task.isCancelled, AppCatalog.permits(Bundle(url:app)?.bundleIdentifier, excluding:hidden()) else {
      return ActionResult(.refused, "Check your hidden apps in Settings.")
    }
    let configuration = NSWorkspace.OpenConfiguration()
    configuration.activates = true
    do {
      let opened = try await NSWorkspace.shared.openApplication(at: app, configuration: configuration)
      await AppSurface.reveal(opened,hidden:hidden)
      return ActionResult(.done, "Opened \(opened.localizedName ?? app.deletingPathExtension().lastPathComponent).")
    } catch {
      return ActionResult(.failed, "macOS couldn't open it.")
    }
  }

  /// Never reuse a fuzzy window match for termination. A short display
  /// name (e.g. Code) and a full bundle filename are both valid.
  static func quitTarget(_ spoken:String) -> Found<NSRunningApplication> {
    let matches = NSWorkspace.shared.runningApplications.filter { app in
      guard canQuit(app) else { return false }
      return AppCatalog.matchesRunning(spoken, display:app.localizedName, url:app.bundleURL)
    }
    guard matches.count == 1 else {
      return .missing(ActionResult(.notFound,matches.isEmpty ? "No open app matches that name." : "Several open apps match that name."))
    }
    return .found(matches[0])
  }

  private static func canQuit(_ app:NSRunningApplication) -> Bool {
    guard let id = app.bundleIdentifier?.lowercased() else { return false }
    return !app.isTerminated && app.activationPolicy == .regular &&
      app.processIdentifier != ProcessInfo.processInfo.processIdentifier &&
      !["com.apple.finder","com.apple.dock","com.apple.systemuiserver","com.apple.loginwindow","app.mitra.mac"].contains(id)
  }

  static func quit(_ app:NSRunningApplication, hidden:()->Set<String>) async -> ActionResult {
    func allowed() -> Bool {
      !Task.isCancelled && canQuit(app) && AppCatalog.permits(app.bundleIdentifier,excluding:hidden())
    }
    guard allowed() else { return ActionResult(.refused) }
    if !app.isActive { _ = app.activate() }
    await AppSurface.reveal(app,hidden:hidden)
    guard allowed() else { return ActionResult(.refused) }
    guard app.terminate() else { return ActionResult(.failed,"The app declined the quit request.") }
    for _ in 0..<40 {
      if app.isTerminated { return ActionResult(.done) }
      guard !Task.isCancelled else { return ActionResult(.refused) }
      try? await Task.sleep(for:.milliseconds(100))
    }
    return ActionResult(.failed,"The app is still open. Check for a save prompt.")
  }

  static func openSite(_ url: URL, hidden:()->Set<String>) async -> ActionResult {
    guard !Task.isCancelled, let handler = NSWorkspace.shared.urlForApplication(toOpen:url),
          let id = Bundle(url:handler)?.bundleIdentifier, AppCatalog.permits(id,excluding:hidden()) else {
      return ActionResult(.refused,"Check your browser and hidden apps in Settings.")
    }
    guard let opened = try? await NSWorkspace.shared.open([url],withApplicationAt:handler,configuration:.init()),
          opened.bundleIdentifier == id else { return ActionResult(.failed) }
    await AppSurface.reveal(opened,hidden:hidden)
    return ActionResult(.done,"Opened \(url.host() ?? "it").")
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
