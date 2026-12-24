// Where the app starts. It has no Dock icon: it lives in the menu bar and around the notch.

import AppKit

// If the helper stops while we are writing to it, macOS would end our app with the SIGPIPE signal.
// Ignoring the signal turns that into an ordinary error, and HelperProcess restarts the helper.
signal(SIGPIPE, SIG_IGN)

// MITRA_SNAPSHOTS=folder draws the notch, the dock and a build card into PNG files, then quits.
// The GitHub build uses it to show what these look like without anyone at the Mac.
if let folder = ProcessInfo.processInfo.environment["MITRA_SNAPSHOTS"] {
  Snapshots.render(to: URL(filePath: folder))
  exit(0)
}

// MITRA_CLIP=folder makes a real clip from a saved reply, then quits. Only for the GitHub build too.
if let folder = ProcessInfo.processInfo.environment["MITRA_CLIP"] {
  NSApplication.shared.setActivationPolicy(.accessory)
  Task { @MainActor in exit(await ClipSample.run(to: URL(filePath: folder)) ? 0 : 1) }
  NSApplication.shared.run()
}

let launchBegan = ContinuousClock.now
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
