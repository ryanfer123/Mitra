// Sets everything up at launch: the controller, the notch, the menu bar icon and the Settings window.

import AppKit
import MitraCore
import ApplicationServices
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
  private let local = LocalCommands()
  private let settings = SettingsStore()
  private let helper = HelperProcess()
  private lazy var controller = AppController(settings: settings, helper: helper)
  private var notch: NotchPanel?
  private var welcomeWindow: NSWindow?
  private var tour = WelcomePractice()
  private var statusItem: NSStatusItem?
  private lazy var settingsWindow = SettingsWindow(model: controller.settingsModel)

  func applicationDidFinishLaunching(_ notification: Notification) {
    // An app that hangs would otherwise hold each Accessibility question for 6 seconds, freezing the
    // notch just as the user starts to talk.
    AXUIElementSetMessagingTimeout(AXUIElementCreateSystemWide(), 0.5)
    // Spawn before the first WebKit or audio window. Callbacks are queued on
    // the main queue and the controller configures the pipe before we return.
    helper.start()
    notch = NotchPanel(controller: controller)
    makeMenu()
    controller.onSettings = { [weak self] in self?.openSettings() }
    let firstLaunch = !UserDefaults.standard.bool(forKey: "MitraWelcomeShown") && SettingsStore.envFile == nil
    controller.settingsModel.openTour = { [weak self] in self?.showWelcome() }
    controller.training = { [weak self] in
      guard let self, self.welcomeWindow?.isVisible == true else { return nil }
      return self.tour
    }
    local.practiceShortcut = { [weak self] in
      guard let self, self.welcomeWindow?.isVisible == true else { return false }
      if self.tour.step == .open {
        self.tour.next()
        self.welcomeWindow?.makeKeyAndOrderFront(nil)
      } else {
        self.welcomeWindow?.close()
        self.local.show()
      }
      return true
    }
    controller.start()
    controller.connect(local, openLauncher: !firstLaunch)
    controller.launcherReady(since: launchBegan)
    if firstLaunch { showWelcome() }
  }

  func applicationWillTerminate(_ notification: Notification) {
    controller.shutDown()
  }

  /// The logo's black shape, which macOS turns white on a dark menu bar. `swift run` has no app
  /// bundle to find it in, so that falls back to a system symbol.
  private var menuBarImage: NSImage? {
    guard let logo = Bundle.main.image(forResource: "MenuBarTemplate") else {
      return NSImage(systemSymbolName: "waveform", accessibilityDescription: "Mitra")
    }
    logo.isTemplate = true
    logo.accessibilityDescription = "Mitra"
    return logo
  }

  private func makeMenu() {
    let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
    item.button?.image = menuBarImage
    let menu = NSMenu()
    menu.addItem(withTitle: "Open Mitra    ⌥Space", action: #selector(toggleCommands), keyEquivalent: "").target = self
    let hint = NSMenuItem(title: "Hold ⌃⌥ to talk", action: nil, keyEquivalent: "")
    hint.isEnabled = false
    menu.addItem(hint)
    menu.addItem(withTitle: "Practice shortcuts…", action: #selector(showWelcome), keyEquivalent: "").target = self
    menu.addItem(withTitle: "Test microphone with spoken sample", action: #selector(testMic), keyEquivalent: "").target = self
    menu.addItem(.separator())
    menu.addItem(withTitle: "Settings…", action: #selector(openSettings), keyEquivalent: ",").target = self
    menu.addItem(withTitle: "Quit Mitra", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
    item.menu = menu
    statusItem = item

    // An app without a visible menu bar still needs an Edit menu, or Cmd+V won't paste API keys.
    let edit = NSMenu(title: "Edit")
    edit.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
    edit.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
    edit.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
    edit.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
    let editItem = NSMenuItem()
    editItem.submenu = edit
    // The same goes for Cmd+W and Cmd+M in the Settings window.
    let windows = NSMenu(title: "Window")
    windows.addItem(withTitle: "Close", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
    windows.addItem(withTitle: "Minimize", action: #selector(NSWindow.performMiniaturize(_:)), keyEquivalent: "m")
    let windowsItem = NSMenuItem()
    windowsItem.submenu = windows
    let main = NSMenu()
    main.addItem(NSMenuItem())
    main.addItem(editItem)
    main.addItem(windowsItem)
    NSApp.mainMenu = main
  }

  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
    if let welcomeWindow, welcomeWindow.isVisible { welcomeWindow.makeKeyAndOrderFront(nil) }
    else { local.show() }
    return true
  }

  @objc private func showWelcome() {
    if welcomeWindow?.isVisible != true {
      tour = WelcomePractice()
      local.closeLauncher()
      let view = WelcomeView(
        tour: tour, shortcutAvailable: local.hint != "Menu bar",
        start: { [weak self] in self?.welcomeWindow?.close(); self?.local.show() },
        accounts: { [weak self] in
          self?.welcomeWindow?.close()
          guard let model = self?.controller.settingsModel else { return }
          model.left(model.pane)
          model.pane = model.store.loadingAccounts || model.store.needsSetup ? .accounts : .voice
          self?.openSettings()
        },
        run: { [weak self] in
          guard let self else { return }
          welcomeWindow?.close()
          guard !local.busy else { local.show(); return }
          switch tour.activity {
          case .lesson: local.tryLesson(tour.topic, hindi: tour.hindi)
          case .type: local.show()
          case .folder: local.startTool(.folder(nil))
          case .capture: local.startTool(.capture)
          }
        })
      let window = NSWindow(contentViewController: NSHostingController(rootView: view))
      window.title = "Welcome to Mitra"
      window.titleVisibility = .hidden
      window.titlebarAppearsTransparent = true
      window.styleMask = [.titled, .closable, .fullSizeContentView]
      window.isMovableByWindowBackground = true
      window.delegate = self
      window.isReleasedWhenClosed = false
      window.center()
      welcomeWindow = window
    }
    NSApp.activate()
    welcomeWindow?.makeKeyAndOrderFront(nil)
    UserDefaults.standard.set(true, forKey: "MitraWelcomeShown")
  }

  func windowShouldClose(_ sender: NSWindow) -> Bool {
    if sender === welcomeWindow { local.show() }
    return true
  }

  @objc private func toggleCommands() {
    if welcomeWindow?.isVisible == true { welcomeWindow?.close(); local.show() }
    else { local.toggle() }
  }
  @objc private func testMic() { local.dictate(testing: true) }
  @objc private func openSettings() { settingsWindow.show() }
}
