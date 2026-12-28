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
    let basic = [
      ("integrations",model(keys,fine) { $0.showForSnapshot(pane:.integrations) }),
      ("permissions", model(keys, fine) { $0.showForSnapshot(pane: .permissions) }),
      ("cowork-auto", model(keys, fine) {
        $0.showForSnapshot(pane: .cowork)
        $0.store.macApproval = .assisted
        $0.store.coworkWindowRecognition = true
        $0.permissions.showForSnapshot(microphone:false,accessibility:false,screenRecording:false)
      }),
      ("cowork-full", model(keys, fine) {
        $0.showForSnapshot(pane: .cowork)
        $0.store.macApproval = .full
        $0.store.coworkWindowRecognition = true
      }),
      ("dashboard", model(keys, fine) { $0.showForSnapshot(pane: .dashboard) }),
      ("cowork", model(keys, fine) { $0.showForSnapshot(pane: .cowork) }),
      ("cards", model(keys, fine) { $0.showForSnapshot(pane: .cards) }),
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
    guard ProcessInfo.processInfo.environment["MITRA_SETTINGS_MATRIX"] == "1" else { return basic }

    // Ten fixtures per pane in each appearance. No real preferences or requests.
    var suite = basic
    func add(_ pane: SettingsPane, _ suffix: String, configure: (SettingsModel) -> Void = { _ in }) {
      suite.append((pane.rawValue + "-" + suffix, model(keys, fine) {
        $0.showForSnapshot(pane: pane)
        configure($0)
      }))
    }
    for pane in [SettingsPane.dashboard, .cowork] {
      for variant in ["compact", "wide", "tall", "short", "compact-scrolled", "short-scrolled",
                      "contrast", "wide-contrast", "compact-contrast"] {
        add(pane, variant)
      }
    }
    for layout in CardToolbarLayout.allCases {
      for size in ["compact", "wide-contrast", "short"] {
        add(.cards, layout.rawValue + "-" + size) {
          $0.store.cardToolbar = layout
          $0.store.autoHideToolbar = size != "short"
        }
      }
    }
    add(.general, "mic") { $0.permissions.showForSnapshot(microphone: false) }
    add(.general, "fast") { $0.store.model = "gpt-6-luna"; $0.store.fast = true }
    add(.general, "standard") { $0.store.model = "gpt-6-luna" }
    add(.general, "city") { $0.store.city = "मुंबई" }
    add(.general, "compact") { $0.store.city = "Thiruvananthapuram" }
    add(.general, "voice") { $0.store.voiceId = "ishita_enhi_customer_expressive" }
    add(.general, "missing") { $0.keys.showForSnapshot(nothing) }

    add(.voice, "playing") { $0.preview.showForSnapshot(playing: $0.voice.id) }
    add(.voice, "filtered") { $0.voiceSearch = "sOcial" }
    add(.voice, "no-results") { $0.voiceSearch = "qzx" }
    add(.voice, "style") { $0.voiceSearch = "customer" }
    add(.voice, "compact") { $0.store.voiceId = "ishita_enhi_customer_expressive" }
    add(.voice, "provider") { $0.store.voiceId = VoiceChoice.all.first { $0.service == .fish }!.id }
    add(.voice, "missing") { $0.keys.showForSnapshot(nothing) }
    add(.voice, "hindi") { $0.voiceSearch = "Hindi" }

    add(.screen, "empty") { $0.store.blockedApps = [] }
    add(.screen, "single") { $0.store.blockedApps = Array(BlockedApp.defaults.prefix(1)) }
    add(.screen, "scrolled") {
      $0.store.blockedApps += (1...7).map { BlockedApp(id: "example.app.\($0)", name: "Sample app \($0)") }
    }
    add(.screen, "compact") { $0.store.blockedApps = [BlockedApp(id: "example.design", name: "Design documents and long shared notes")] }
    add(.screen, "sharing") { $0.store.model = "gpt-6-luna" }
    add(.screen, "private") { $0.store.model = "gpt-6-luna"; $0.store.sharesScreen = false }
    add(.screen, "permission") { $0.store.model = "gpt-6-luna"; $0.permissions.showForSnapshot(screenRecording: false) }
    add(.screen, "private-blocked") {
      $0.store.model = "gpt-6-luna"; $0.store.sharesScreen = false
      $0.permissions.showForSnapshot(screenRecording: false)
    }

    for count in [0, 1, 1000] {
      for learns in [true, false] {
        add(.memory, "\(count)-\(learns ? "on" : "off")") {
          $0.showForSnapshot(pane: .memory, factCount: count)
          $0.store.learnsAboutMe = learns
        }
      }
    }
    add(.memory, "missing") { $0.keys.showForSnapshot(nothing) }
    add(.memory, "compact") { $0.store.learnsAboutMe = false }
    add(.memory, "alternate") {
      $0.showForSnapshot(pane: .memory, factCount: 0)
      $0.store.model = "gpt-6-luna"
      $0.keys.showForSnapshot(nothing)
    }

    add(.accounts, "provider") { $0.store.model = "gpt-6-luna" }
    add(.accounts, "missing") { $0.store.model = "claude-sonnet-5-5" }
    add(.accounts, "disconnected-scrolled") { $0.showForSnapshot(pane: .accounts, gmail: false) }
    add(.accounts, "compact") { $0.editing = .sarvam }
    add(.accounts, "scrolled") { $0.editing = .fish }
    add(.accounts, "mic") { $0.permissions.showForSnapshot(microphone: false) }
    add(.accounts, "empty") { $0.keys.showForSnapshot(nothing) }
    add(.accounts, "attention") { $0.keys.showForSnapshot(fine.merging([.sarvam: .refused]) { _, new in new }) }

    // Exercise signed-out Cloud with narrow and wide windows, registration,
    // high contrast and scrolling. No authentication or network calls.
    for layout in ["compact", "wide", "tall", "short", "compact-scrolled", "short-scrolled",
                   "register", "register-wide-contrast", "register-compact-contrast"] {
      add(.cloud, layout) { $0.snapshotRegistration = layout.contains("register") }
    }
    return suite
  }

  private static func photograph(_ model: SettingsModel, _ name: String, appearance: NSAppearance.Name, in folder: URL) {
    let window = SettingsWindow.make(model)
    let increased: NSAppearance.Name = appearance == .darkAqua ? .accessibilityHighContrastDarkAqua : .accessibilityHighContrastAqua
    window.appearance = NSAppearance(named: name.contains("contrast") ? increased : appearance)
    if name.contains("compact") { window.setContentSize(.init(width: 714, height: 470)) }
    if name.contains("wide") { window.setContentSize(.init(width: 1110, height: 635)) }
    if name.contains("tall") { window.setContentSize(.init(width: 780, height: 760)) }
    if name.contains("short") { window.setContentSize(.init(width: 864, height: 480)) }
    if let sharpest = NSScreen.screens.max(by: { $0.backingScaleFactor < $1.backingScaleFactor }) {
      window.setFrameOrigin(NSPoint(x: sharpest.frame.midX - window.frame.width / 2, y: sharpest.frame.midY - window.frame.height / 2))
    }
    NSApp.activate(ignoringOtherApps: true)
    SettingsWindow.bringUp(window, model)
    settle(0.34)
    if name.contains("scrolled"), let pane = window.contentView.flatMap(longestPane) {
      let clip = pane.contentView
      let desired = clip.bounds.offsetBy(dx: 0, dy: name.contains("voice") ? 90 : 400)
      clip.scroll(to: clip.constrainBoundsRect(desired).origin)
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
