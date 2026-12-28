// Persistent sidebar with keyboard shortcuts. Changes are saved as they happen.
import AppKit
import MitraCore
import SwiftUI

struct SettingsView: View {
  let model: SettingsModel
  /// The window shows the open pane's name.
  let setTitle: (String) -> Void
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  @Environment(\.colorScheme) private var scheme
  @Environment(\.colorSchemeContrast) private var contrast
  static let size = CGSize(width: 832, height: 650)

  private var sidebar: Color {
    scheme == .dark ? Color(red: 0.092, green: 0.101, blue: 0.125) : Color(red: 0.941, green: 0.949, blue: 0.967)
  }

  private var page: Color {
    scheme == .dark ? Color(red: 0.123, green: 0.132, blue: 0.156) : Color(red: 0.983, green: 0.985, blue: 0.993)
  }

  var body: some View {
    HStack(spacing: 0) {
      navigation
      Divider()
      VStack(alignment: .leading, spacing: 0) {
        Text(model.pane.title)
            .font(.system(size: 24, weight: .semibold))
            .tracking(-0.5)
            .accessibilityAddTraits(.isHeader)
        .padding(.horizontal, 22)
        .padding(.top, 16)
        .padding(.bottom, 3)
        pane
          .formStyle(.grouped)
          .scrollContentBackground(.hidden)
          .scrollEdgeEffectHidden(true, for: .top)
          .clipped()
          .id(model.pane)
          .transition(.opacity)
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    .tint(Color.settingsAccent)
    .background(page)
    .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: model.pane)
    .frame(minWidth: 714, maxWidth: .infinity, minHeight: 462, maxHeight: .infinity)
    .onChange(of: model.pane, initial: true) { setTitle(model.pane.title) }
    // Permissions are changed in System Settings and Gmail in the browser.
    .task {
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(1.5))
        if NSApp.windows.contains(where: { $0.isVisible && $0.identifier == SettingsWindow.identifier }) { model.refresh() }
      }
    }
  }

  private var navigation: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 9) {
        MitraMark(size: 21)
        Text("Mitra").font(.system(size: 17, weight: .semibold))
        Spacer()
      }
      .padding(.horizontal, 20).padding(.top, 19).padding(.bottom, 24)
      ScrollView {
        VStack(alignment: .leading, spacing: 2) {
          ForEach(SettingsPane.allCases) { item in
            Button { selection.wrappedValue = item } label: {
              HStack(spacing: 10) {
                Image(systemName: item.symbol)
                  .font(.system(size: 15, weight: .medium)).symbolRenderingMode(.monochrome)
                  .frame(width: 19)
                Text(item.title).font(.system(size: 14))
                Spacer(minLength: 3)
                if item == .accounts && model.accountsNeedAttention {
                  Image(systemName: "exclamationmark.circle").accessibilityLabel("Needs attention")
                }
              }
              .frame(height: 36).padding(.horizontal, 10).contentShape(Rectangle())
            }
            .buttonStyle(SettingsSidebarStyle(selected: model.pane == item, highContrast: contrast == .increased))
            .padding(.top, item == .accounts ? 12 : 0)
            .keyboardShortcut(KeyEquivalent(item.shortcut), modifiers: .command)
            .accessibilityAddTraits(model.pane == item ? .isSelected : [])
            .help("Open " + item.title + "  ⌘" + String(item.shortcut))
          }
        }.padding(.horizontal, 11)
      }.scrollBounceBehavior(.basedOnSize)
      VStack(spacing: 10) {
        Button { model.openTour() } label: {
          HStack {
            Text("Practice shortcuts")
            Spacer()
            Image(systemName: "chevron.right").font(.callout)
          }.frame(height: 32).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.settingsAccent)
      }
      .padding(.horizontal, 18).padding(.bottom, 20).padding(.top, 8)
    }
    .frame(width: 204)
    .background(sidebar.ignoresSafeArea())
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
    case .permissions: PermissionsPane(model:model)
    case .dashboard: DashboardPane()
    case .cowork: CoworkPane(model: model)
    case .integrations: IntegrationsPane(model:model)
    case .cards: CardsPane(store: model.store)
    case .general: GeneralPane(model: model)
    case .voice: VoicePane(model: model)
    case .screen: ScreenPane(model: model)
    case .memory: MemoryPane(model: model)
    case .accounts where model.store.loadingAccounts:
      ProgressView("Waiting for Keychain…").frame(maxWidth: .infinity, maxHeight: .infinity)
    case .accounts: AccountsPane(model: model)
    case .cloud: CloudPane(model: model, cloud: model.cloud, register: model.snapshotRegistration)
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
    window.titleVisibility = .hidden
    window.titlebarAppearsTransparent = true  // no line under the title
    window.isReleasedWhenClosed = false
    window.setContentSize(SettingsView.size)
    window.center()
    return window
  }
}

private struct SettingsSidebarStyle: ButtonStyle {
  let selected: Bool
  let highContrast: Bool
  @State private var hover = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  func makeBody(configuration: Configuration) -> some View {
    let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
    configuration.label
      .foregroundStyle(selected && !highContrast ? Color.settingsAccent : Color.primary)
      .background(selected ? Color.settingsAccent.opacity(0.13) :
        Color.primary.opacity(configuration.isPressed ? 0.11 : (hover ? 0.06 : 0)), in: shape)
      .overlay { if selected && highContrast { shape.strokeBorder(Color.primary, lineWidth: 1.5) } }
      .onHover { hover = $0 }
      .animation(reduceMotion ? nil : .easeOut(duration: 0.1), value: hover)
  }
}
