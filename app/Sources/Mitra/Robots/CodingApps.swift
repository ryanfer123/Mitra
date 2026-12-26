import AppKit
import Combine
import MitraCore
import SwiftUI

/// A retained application identifies the exact instance, even if its process ID is later reused.
struct CodingApp: Identifiable, Equatable {
  let id: String
  let name: String
  let application: NSRunningApplication

  @MainActor func activate() -> Bool {
    guard !application.isTerminated else { return false }
    return application.isActive || application.activate(options: [])
  }
}

/// No timer or process scans. The subscription exists only between opt-in and opt-out.
@MainActor
final class CodingApps {
  private var events: AnyCancellable?
  private var blocked = Set<String>()
  private var observing = false
  var changed: ([CodingApp]) -> Void = { _ in }

  func observe(_ settings: SettingsStore) {
    observing = true
    watch(settings)
  }

  private func watch(_ settings: SettingsStore) {
    guard observing else { return }
    let enabled = withObservationTracking {
      let enabled = settings.showCodingApps
      blocked = enabled ? settings.blockedIDs : []
      return enabled
    } onChange: { [weak self, weak settings] in
      Task { @MainActor in
        if let settings { self?.watch(settings) }
      }
    }
    guard enabled else {
      events = nil
      changed([])
      return
    }
    if events == nil {
      let center = NSWorkspace.shared.notificationCenter
      events = center.publisher(for: NSWorkspace.didLaunchApplicationNotification)
        .merge(with: center.publisher(for: NSWorkspace.didTerminateApplicationNotification))
        .sink { [weak self] _ in
          Task { @MainActor in self?.refresh() }
        }
    }
    refresh()
  }

  func refresh() {
    guard events != nil else { return }
    var apps: [String: CodingApp] = [:]
    for app in NSWorkspace.shared.runningApplications where app.activationPolicy == .regular && !app.isTerminated {
      guard let id = app.bundleIdentifier?.lowercased(),
        let name = CodingStatus.appName(bundleID: id, excluding: blocked) else { continue }
      if apps[id] == nil || app.isActive {
        apps[id] = CodingApp(id: id, name: name, application: app)
      }
    }
    changed(apps.values.sorted { $0.name < $1.name })
  }

  func stop() {
    observing = false
    events = nil
    blocked = []
    changed([])
  }
}

/// The icon belongs to the running app. If macOS has no artwork, use its short name instead.
struct CodingAppIcon: View {
  let app: CodingApp
  var body: some View {
    Group {
      if let image = app.application.icon {
        Image(nsImage: image).resizable().scaledToFit()
      } else {
        Text(app.name.prefix(1)).font(.body.weight(.semibold)).foregroundStyle(.white)
      }
    }
    .frame(width: 20, height: 20)
    .accessibilityHidden(true)
  }
}

struct CodingAppRow: View {
  let apps: [CodingApp]
  let switchTo: (CodingApp) -> Bool
  @State private var unavailable: String?

  var body: some View {
    HStack(spacing: 4) {
      Text("Running apps")
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(.white.opacity(0.74))
      Spacer(minLength: 10)
      ForEach(apps.prefix(3)) { app in
        Button { choose(app) } label: {
          HStack(spacing: 5) {
            CodingAppIcon(app: app)
            Text(app.name).lineLimit(1)
          }
          .padding(.horizontal, 6)
          .frame(height: 30)
          .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .help("Switch to " + app.name)
        .accessibilityLabel("Switch to " + app.name)
      }
      if apps.count > 3 {
        Menu {
          ForEach(apps.dropFirst(3)) { app in
            Button(app.name) { choose(app) }
          }
        } label: {
          Text("+\(apps.count - 3)")
        }
        .menuStyle(.borderlessButton)
        .fixedSize()
        .accessibilityLabel("More running coding apps")
      }
    }
    .font(.system(size: 13, weight: .medium))
    .foregroundStyle(.white)
    .onChange(of: apps) { unavailable = nil }
    if let unavailable {
      Text("Couldn’t switch to \(unavailable).").font(.callout).foregroundStyle(.white)
    }
  }

  private func choose(_ app: CodingApp) {
    unavailable = switchTo(app) ? nil : app.name
  }
}
