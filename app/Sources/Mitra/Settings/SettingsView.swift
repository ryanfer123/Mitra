// The Settings window: a sidebar with five panes, and the open pane beside it.
//
//   ┌ ● ● ●     │ General                          ┐
//   │ General   │ ┌ (o o)  Mitra is ready ──────┐ │  StatusCard: the one thing to do next
//   │ Voice     │ └────────────────────────────── ┘ │
//   │ Screen    │   Model          GPT-6 Luna   ⌄  │  each pane has a file of its own
//   │ Memory    │   Speed         [Normal | Fast]  │
//   │ Accounts •│                                  │  • a needed key is missing
//   └───────────┴──────────────────────────────────┘
//
// Every change is saved at once (SettingsStore), so there is no Save button.

import AppKit
import MitraCore
import SwiftUI

struct SettingsView: View {
  let model: SettingsModel
  /// The window shows the open pane's name.
  let setTitle: (String) -> Void
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  static let size = CGSize(width: 700, height: 560)

  var body: some View {
    NavigationSplitView(columnVisibility: .constant(.all)) {
      List(SettingsPane.allCases, selection: selection) { pane in
        HStack {
          Label(pane.title, systemImage: pane.symbol)
          if pane == .accounts, model.pane != .accounts, model.accountsNeedAttention {
            Spacer()
            Circle().fill(.orange).frame(width: 7, height: 7).accessibilityLabel("Needs a key")
          }
        }
        .tag(pane)
      }
      // Five rows never scroll, and the edge macOS draws for scrolling would be a pale band at the top.
      .scrollDisabled(true)
      .scrollEdgeEffectHidden(true, for: .top)
      .navigationSplitViewColumnWidth(180)
      .toolbar(removing: .sidebarToggle)
    } detail: {
      pane
        .formStyle(.grouped)
        .scrollEdgeEffectHidden(true, for: .top)
        .clipped()  // a long pane scrolls under the title, never through it
        .id(model.pane)
        .transition(.opacity)
    }
    .animation(reduceMotion ? nil : .smooth(duration: 0.18), value: model.pane)
    .frame(minWidth: Self.size.width, maxWidth: Self.size.width, minHeight: 420, maxHeight: .infinity)
    .onChange(of: model.pane, initial: true) { setTitle(model.pane.title) }
    // Permissions are changed in System Settings and Gmail in the browser, so look again now and then.
    .task {
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(1.5))
        if NSApp.windows.contains(where: { $0.isVisible && $0.identifier == SettingsWindow.identifier }) { model.refresh() }
      }
    }
  }

  /// A click on the empty part of the sidebar would leave no pane at all, so that is ignored.
  private var selection: Binding<SettingsPane?> {
    Binding(
      get: { model.pane },
      set: { new in
        guard let new, new != model.pane else { return }
        model.left(model.pane)
        model.pane = new
      })
  }

  @ViewBuilder private var pane: some View {
    switch model.pane {
    case .general: GeneralPane(model: model)
    case .voice: VoicePane(model: model)
    case .screen: ScreenPane(model: model)
    case .memory: MemoryPane(model: model)
    case .accounts: AccountsPane(model: model)
    }
  }
}

/// The window around SettingsView. It is made once and kept, so it opens at once the next time.
@MainActor
final class SettingsWindow: NSObject, NSWindowDelegate {
  static let identifier = NSUserInterfaceItemIdentifier("settings")
  private let model: SettingsModel
  private lazy var window = Self.make(model)

  init(model: SettingsModel) {
    self.model = model
  }

  func show() {
    if !window.isVisible { model.opened() }
    window.delegate = self
    NSApp.activate()
    Self.bringUp(window, model)
  }

  /// macOS would put the cursor in the City box, as if Settings asked for it. Only a key's box, when
  /// one is open, should wait for typing.
  static func bringUp(_ window: NSWindow, _ model: SettingsModel) {
    window.makeKeyAndOrderFront(nil)
    if model.editing == nil { window.makeFirstResponder(nil) }
  }

  func windowWillClose(_ notification: Notification) { model.closed() }

  static func make(_ model: SettingsModel) -> NSWindow {
    let window = NSWindow()
    window.contentViewController = NSHostingController(
      rootView: SettingsView(model: model) { [weak window] in window?.title = $0 })
    window.title = model.pane.title
    window.identifier = identifier
    window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
    // An empty toolbar gives the window its tall top, so the sidebar runs up beside the title.
    window.toolbar = NSToolbar()
    window.toolbarStyle = .unified
    window.titlebarAppearsTransparent = true  // no line under the title
    window.isReleasedWhenClosed = false
    window.setContentSize(SettingsView.size)
    window.center()
    return window
  }
}
