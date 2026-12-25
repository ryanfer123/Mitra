// Photographs the Settings window, every pane in light and dark, for Snapshots.swift. The window is a
// real one on a real screen, because its glass, switches and menus can't be drawn any other way.
// The keys in the pictures are made up. Nothing here runs in normal use.

import AppKit
import MitraCore
import SwiftUI

@MainActor
enum SettingsSnapshots {
  static func render(to folder: URL) {
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    app.finishLaunching()
    // `swift run` has no app bundle to find the icon in.
    if let icon = NSImage(contentsOfFile: "Resources/AppIcon.icns") { app.applicationIconImage = icon }
    for (look, name) in [("light", NSAppearance.Name.aqua), ("dark", .darkAqua)] {
      for (shot, model) in shots { photograph(model, "settings-\(shot)-\(look)", appearance: name, in: folder) }
    }
  }

  private static var shots: [(String, SettingsModel)] {
    let keys = ApiKeys(sarvam: "made-up-sarvam-key-3f9a", openai: "made-up-openai-key-k2Qd", brave: "made-up-brave-key-T81c")
    let fine: [KeyService: KeyResult] = [.sarvam: .works, .openai: .works, .brave: .works, .anthropic: .missing, .fish: .missing]

    func model(
      _ keys: ApiKeys, _ results: [KeyService: KeyResult], _ change: (SettingsModel) -> Void
    ) -> SettingsModel {
      // Preferences of its own, so a picture never reads or changes the real ones.
      let name = "app.mitra.snapshots"
      let defaults = UserDefaults(suiteName: name)!
      defaults.removePersistentDomain(forName: name)
      let model = SettingsModel(store: SettingsStore(defaults: defaults, sampleKeys: keys))
      model.keys.showForSnapshot(results)
      model.permissions.showForSnapshot()
      change(model)
      return model
    }
    let nothing = Dictionary(uniqueKeysWithValues: KeyService.allCases.map { ($0, KeyResult.missing) })
    var second = nothing
    second[.sarvam] = .works
    var refused = fine
    refused[.openai] = .refused
    refused[.brave] = .unsure
    return [
      ("general", model(keys, fine) { $0.showForSnapshot(pane: .general) }),
      ("voice", model(keys, fine) {
        $0.showForSnapshot(pane: .voice)
        $0.preview.showForSnapshot(playing: "ishita_en_social")
      }),
      ("voice-scrolled", model(keys, fine) { $0.showForSnapshot(pane: .voice) }),
      ("cloud", model(keys, fine) { $0.showForSnapshot(pane: .cloud) }),
      ("screen", model(keys, fine) { $0.showForSnapshot(pane: .screen) }),
      ("memory", model(keys, fine) { $0.showForSnapshot(pane: .memory) }),
      ("accounts", model(keys, fine) { $0.showForSnapshot(pane: .accounts) }),
      // The first run: nothing yet, then with the first key in.
      ("setup-1", model(ApiKeys(), nothing) { $0.showForSnapshot(pane: .accounts, gmail: false, settingUp: true, editing: .sarvam) }),
      ("setup-2", model(ApiKeys(sarvam: keys.sarvam), second) {
        $0.showForSnapshot(pane: .accounts, gmail: false, settingUp: true, editing: .openai)
      }),
      // Things in the way: a model without its key, a key that stopped working, a permission.
      ("general-claude", model(keys, fine) {
        $0.showForSnapshot(pane: .general)
        $0.store.model = "claude-sonnet-5-5"
      }),
      ("general-allow", model(keys, fine) {
        $0.showForSnapshot(pane: .general)
        $0.permissions.showForSnapshot(accessibility: false)
      }),
      ("accounts-refused", model(keys, refused) { $0.showForSnapshot(pane: .accounts) }),
      ("screen-blocked", model(keys, fine) {
        $0.showForSnapshot(pane: .screen)
        $0.permissions.showForSnapshot(screenRecording: false)
      }),
    ]
  }

  private static func photograph(_ model: SettingsModel, _ name: String, appearance: NSAppearance.Name, in folder: URL) {
    let window = SettingsWindow.make(model)
    window.appearance = NSAppearance(named: appearance)
    if let sharpest = NSScreen.screens.max(by: { $0.backingScaleFactor < $1.backingScaleFactor }) {
      window.setFrameOrigin(NSPoint(x: sharpest.frame.midX - window.frame.width / 2, y: sharpest.frame.midY - window.frame.height / 2))
    }
    NSApp.activate(ignoringOtherApps: true)
    SettingsWindow.bringUp(window, model)
    settle(0.34)
    if name.contains("scrolled"), let pane = window.contentView.flatMap(longestPane) {
      pane.contentView.scroll(to: NSPoint(x: 0, y: pane.contentView.bounds.minY + 90))
      pane.reflectScrolledClipView(pane.contentView)
      settle(0.5)
    }
    // Capture only our sample view. No desktop capture or Screen Recording permission.
    defer { window.orderOut(nil) }
    guard let view = window.contentView, let bitmap = view.bitmapImageRepForCachingDisplay(in: view.bounds)
    else { return print("SNAPSHOT-FAILED \(name)") }
    view.cacheDisplay(in: view.bounds, to: bitmap)
    guard let png = bitmap.representation(using: .png, properties: [:]) else { return print("SNAPSHOT-FAILED \(name)") }
    Snapshots.write(png, "\(name).png", in: folder)
  }

  private static func longestPane(in view: NSView) -> NSScrollView? {
    if let scroll = view as? NSScrollView { return scroll }
    return view.subviews.compactMap(longestPane).max { ($0.documentView?.frame.height ?? 0) < ($1.documentView?.frame.height ?? 0) }
  }

  /// Lets the window lay itself out. macOS's own events, such as "you are in front now", count too.
  static func settle(_ seconds: Double) {
    let end = Date().addingTimeInterval(seconds)
    while let event = NSApp.nextEvent(matching: .any, until: end, inMode: .default, dequeue: true) { NSApp.sendEvent(event) }
  }
}
