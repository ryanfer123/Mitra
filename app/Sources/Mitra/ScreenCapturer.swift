// Takes a snapshot of one display, with some apps left out.
// Fits in the screen feature: the controller calls this when the user holds the keys, then sends the
// image to the model. Apps in the "never show" list (and Mitra itself) are cut out by macOS before
// the image exists, so their windows are never in the picture. Mitra's own widgets (drawings, the video,
// build cards) are the one exception, so the user can circle one and ask about it.
// Nothing here logs or saves names, titles or images.

import CoreGraphics
import Foundation
import MitraCore
import ScreenCaptureKit
import Synchronization

struct ScreenCapturer {
  enum Failure: Error {
    /// The system declined this operation, or passive capture isn't authorized.
    case notAllowed
    /// Anything else: display gone, macOS error, cancelled.
    case failed
  }

  /// The longer side of a snapshot, in pixels. Matches the plan's limit for the model's image input.
  static let maxSide: CGFloat = 2048

  /// Passive hint only. Keep background capture conservative even if an explicit check succeeds.
  static var isAllowed: Bool { CGPreflightScreenCaptureAccess() }

  enum Access: Sendable, Equatable { case allowed, denied, unavailable }

  /// Explicit user requests only. ScreenCaptureKit may prompt. Discard the list immediately
  /// and never start a stream, request an image, or change automatic sharing preferences.
  @concurrent
  static func checkAccess() async -> Access {
    guard !Task.isCancelled else { return .unavailable }
    let check = Task<Access, Never> {
      do {
        try Task.checkCancellation()
        let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: true)
        return content.displays.isEmpty ? .unavailable : .allowed
      } catch let error as SCStreamError where error.code == .userDeclined {
        return .denied
      } catch {
        return .unavailable
      }
    }
    defer { check.cancel() }
    let result = await results(of: [check], within: .seconds(30))
    return result[0] ?? .unavailable
  }

  /// A flag that can be safely read and changed from any thread.
  private static let hasAsked = Mutex(false)

  /// Shows the macOS Screen Recording prompt, but only the first time in each launch.
  static func askOnce() {
    let isFirst = hasAsked.withLock { asked in
      defer { asked = true }
      return !asked
    }
    if isFirst { _ = CGRequestScreenCaptureAccess() }
  }

  /// One snapshot of `display`, without the windows of apps whose bundle IDs are in `blocked`.
  /// `widgets` is the widget windows on screen: the only windows of ours that may be in the picture.
  /// `menuBar`: keep the menu bar, for a walkthrough whose next step may be in an app's menus.
  func capture(
    display: CGDirectDisplayID, hiding blocked: Set<String>, showing widgets: Set<CGWindowID>, menuBar: Bool = false,
    sourceRect: CGRect? = nil, explicitLocal: Bool = false
  ) async throws(Failure) -> CGImage {
    // An explicit on-device read goes through Apple's permission check in grab() itself.
    // A negative preflight can be stale after a rebuild or permission change.
    guard explicitLocal || Self.isAllowed else { throw .notAllowed }
    do {
      try Task.checkCancellation()
      return try await grab(display: display, hiding: blocked, showing: widgets, menuBar: menuBar, sourceRect: sourceRect)
    } catch let error as Failure {
      throw error
    } catch let error as SCStreamError where error.code == .userDeclined {
      throw .notAllowed
    } catch {
      throw .failed
    }
  }

  private func grab(
    display displayID: CGDirectDisplayID, hiding blocked: Set<String>, showing widgets: Set<CGWindowID>, menuBar: Bool,
    sourceRect: CGRect?
  ) async throws -> CGImage {
    // Ask macOS for the running apps every time, so an app opened a second ago is left out too.
    let content = try await SCShareableContent.excludingDesktopWindows(true, onScreenWindowsOnly: false)
    try Task.checkCancellation()
    guard let display = content.displays.first(where: { $0.displayID == displayID }) else { throw Failure.failed }

    // Bundle IDs are matched ignoring case. Mitra itself is always left out.
    var hidden = Set(blocked.map { $0.lowercased() })
    if let own = Bundle.main.bundleIdentifier { hidden.insert(own.lowercased()) }
    // Also leave out an app's small companions, which put a word after its ID. For example, hiding
    // "com.apple.passwords" hides "com.apple.passwords.menubar" too.
    func isHidden(_ app: SCRunningApplication) -> Bool {
      let id = app.bundleIdentifier.lowercased()
      return hidden.contains { id == $0 || id.hasPrefix($0 + ".") }
    }
    // macOS itself can also show a hidden app: the Dock holds its icon and minimised windows, and
    // Notification Center shows its messages. So while a hidden app is running, leave those out too.
    let showsOtherApps = ["com.apple.dock", "com.apple.notificationcenterui"]
    let ownID = Bundle.main.bundleIdentifier
    let hiddenAppIsRunning = content.applications.contains { isHidden($0) && $0.bundleIdentifier != ownID }
    let leftOut = content.applications.filter {
      isHidden($0) || (hiddenAppIsRunning && showsOtherApps.contains($0.bundleIdentifier.lowercased()))
    }

    // "Excepting" means: leave these apps out, except for these windows of theirs.
    let keep = content.windows.filter {
      widgets.contains($0.windowID) && $0.owningApplication?.processID == ProcessInfo.processInfo.processIdentifier
    }
    let filter = SCContentFilter(display: display, excludingApplications: leftOut, exceptingWindows: keep)
    // The menu bar shows the name of the app in front, and macOS draws it, not the app. Each display
    // has its own, which may name a different app, so it is left out, unless a walkthrough asks for
    // it while no hidden app is running (its next step may be in the menus).
    filter.includeMenuBar = menuBar && !hiddenAppIsRunning

    // Selection coordinates are local to this display, regardless of the other displays’ origins.
    // Never expand an invalid selection to the full screen.
    let bounds = CGRect(origin: .zero, size: filter.contentRect.size)
    let region = sourceRect ?? bounds
    guard !region.isEmpty, bounds.contains(region) else { throw Failure.failed }

    // contentRect is in points; multiplying by the scale gives the display's real pixel size
    // (a Retina screen has 2 pixels per point). Shrink if the longer side is over the limit, never enlarge.
    let pixelWidth = region.width * CGFloat(filter.pointPixelScale)
    let pixelHeight = region.height * CGFloat(filter.pointPixelScale)
    guard pixelWidth >= 1, pixelHeight >= 1 else { throw Failure.failed }
    let shrink = min(1, Self.maxSide / max(pixelWidth, pixelHeight))

    let config = SCStreamConfiguration()
    if let sourceRect { config.sourceRect = sourceRect }
    config.width = max(1, Int((pixelWidth * shrink).rounded()))
    config.height = max(1, Int((pixelHeight * shrink).rounded()))
    config.showsCursor = false
    config.captureDynamicRange = .SDR
    try Task.checkCancellation()
    let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
    try Task.checkCancellation()
    return image
  }
}
