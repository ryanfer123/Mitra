// Persistent sidebar with keyboard shortcuts. Changes are saved as they happen.
import AppKit
import MitraCore
import SwiftUI

struct SettingsView: View {
  let model: SettingsModel
  /// The window shows the open pane's name.
  let setTitle: (String) -> Void
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  static let size = CGSize(width: 770, height: 610)

  var body: some View {
    HStack(spacing: 0) {
      VStack(spacing: 0) {
        ScrollView {
          VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(SettingsPane.allCases.enumerated()), id: \.element) { index, item in
              let selected = model.pane == item
              Button {
                selection.wrappedValue = item
              } label: {
                HStack(spacing: 10) {
                  Image(systemName: item.symbol)
                    .font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
                    .frame(width: 25, height: 25)
                    .background(iconColor(item), in: RoundedRectangle(cornerRadius: 7))
                  Text(item.title).font(.body.weight(selected ? .semibold : .regular))
                  Spacer(minLength: 4)
                  if item == .accounts && model.accountsNeedAttention {
                    Image(systemName: "exclamationmark.circle.fill").foregroundStyle(.orange)
                      .accessibilityLabel("Needs attention")
                  }
                }
                .padding(.horizontal, 9).frame(height: 40)
                .background(.primary.opacity(selected ? 0.11 : 0), in: RoundedRectangle(cornerRadius: 11))
                .contentShape(Rectangle())
              }
              .buttonStyle(.plain)
              .keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
              .accessibilityAddTraits(selected ? .isSelected : [])
              .help("Open " + item.title + "  ⌘" + String(index + 1))
            }
          }.padding(10)
        }.scrollBounceBehavior(.basedOnSize)
        VStack(alignment: .leading, spacing: 10) {
          HStack(spacing: 7) {
            MitraMark(size: 12)
            Text("Mitra").font(.headline)
            Spacer()
            if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
              Text(version).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
          }
          Divider().overlay(.white.opacity(0.15))
          shortcut("Ask", "⌥ Space", "Press Option and Space to type a question")
          shortcut("Hold to talk", "⌃ ⌥", "Hold Control and Option to talk, then release")
        }
        .padding(12)
        .foregroundStyle(.white)
        .background(
          LinearGradient(colors: [Color(white: 0.19), Color(white: 0.10)],
                         startPoint: .topLeading, endPoint: .bottomTrailing),
          in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(10)
      }
      .frame(width: 184)
      .background(Color(nsColor: .controlBackgroundColor))
      Divider()
      VStack(alignment: .leading, spacing: 0) {
        Text(model.pane.title).font(.title2.weight(.semibold))
          .padding(.horizontal, 20).padding(.top, 12).accessibilityAddTraits(.isHeader)
        pane
          .formStyle(.grouped)
          .scrollEdgeEffectHidden(true, for: .top)
          .clipped()
          .id(model.pane)
          .transition(.opacity)
      }.frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
    .background(Color(nsColor: .windowBackgroundColor))
    .animation(reduceMotion ? nil : .smooth(duration: 0.18), value: model.pane)
    .frame(minWidth: 700, maxWidth: .infinity, minHeight: 440, maxHeight: .infinity)
    .onChange(of: model.pane, initial: true) { setTitle(model.pane.title) }
    // Permissions are changed in System Settings and Gmail in the browser, so look again now and then.
    .task {
      while !Task.isCancelled {
        try? await Task.sleep(for: .seconds(1.5))
        if NSApp.windows.contains(where: { $0.isVisible && $0.identifier == SettingsWindow.identifier }) { model.refresh() }
      }
    }
  }

  private func iconColor(_ pane: SettingsPane) -> Color {
    switch pane {
    case .general: .gray
    case .voice: .indigo
    case .screen: .blue
    case .memory: .teal
    case .accounts: Color(red: 0.79, green: 0.39, blue: 0.12)
    case .cloud: .cyan
    }
  }

  private func shortcut(_ title: String, _ keys: String, _ description: String) -> some View {
    HStack {
      Text(title).foregroundStyle(.white.opacity(0.88))
      Spacer(minLength: 4)
      Text(keys).fontWeight(.semibold).foregroundStyle(Color(red: 1, green: 0.76, blue: 0.57))
    }
    .font(.callout)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(description)
    .help(description)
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
    case .cloud: CloudPane(model: model, cloud: model.cloud)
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
