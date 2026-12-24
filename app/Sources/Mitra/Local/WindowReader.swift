import AppKit
import ScreenCaptureKit

/// One explicit selection for one local question. No persistent stream or saved image.
@MainActor
final class WindowReader: NSObject, SCContentSharingPickerObserver {
  private let picker = SCContentSharingPicker.shared
  // The framework callback can arrive off-main. The filter is handed off once,
  // never mutated, and the picker disallows updating the selection.
  private struct SelectedWindow: @unchecked Sendable { let filter: SCContentFilter }
  private var selection: CheckedContinuation<SelectedWindow, Error>?

  func read(excluding hidden: Set<String>) async throws -> (image: CGImage, frame: CGRect) {
    try Task.checkCancellation()
    var blocked = hidden.union(["com.apple.dock", "com.apple.notificationcenterui"])
    if let own = Bundle.main.bundleIdentifier { blocked.insert(own) }
    var options = SCContentSharingPickerConfiguration()
    options.allowedPickerModes = [.singleWindow]
    options.allowsChangingSelectedContent = false
    options.excludedBundleIDs = Array(blocked)
    picker.defaultConfiguration = options
    picker.add(self)
    picker.isActive = true
    // A borderless accessory can still be behind another app after the launcher closes.
    NSApp.activate()
    let timeout = Task { @MainActor [weak self] in
      try? await Task.sleep(for: .seconds(45))
      if !Task.isCancelled { self?.finish(.failure(ScreenCapturer.Failure.failed)) }
    }
    defer {
      timeout.cancel()
      picker.remove(self)
      picker.isActive = false
    }
    let selected = try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { continuation in
        selection = continuation
        // Let the system show its chooser instead of entering hover selection directly.
        picker.present()
      }
    } onCancel: {
      Task { @MainActor in self.finish(.failure(CancellationError())) }
    }
    try Task.checkCancellation()
    let filter = selected.filter
    guard filter.style == .window, filter.includedWindows.count == 1,
          let window = filter.includedWindows.first, let owner = window.owningApplication,
          owner.processID != ProcessInfo.processInfo.processIdentifier,
          !owner.bundleIdentifier.isEmpty, !blocked.contains(where: {
            let id = owner.bundleIdentifier.lowercased()
            return id == $0.lowercased() || id.hasPrefix($0.lowercased() + ".")
          }) else { throw ScreenCapturer.Failure.notAllowed }
    let frame = window.frame
    guard frame.width > 0, frame.height > 0 else { throw ScreenCapturer.Failure.failed }
    let scale = min(CGFloat(filter.pointPixelScale), ScreenCapturer.maxSide / max(frame.width, frame.height))
    let config = SCStreamConfiguration()
    config.width = max(1, Int((frame.width * scale).rounded()))
    config.height = max(1, Int((frame.height * scale).rounded()))
    config.showsCursor = false
    config.ignoreShadowsSingleWindow = true
    config.includeChildWindows = false
    let image = try await SCScreenshotManager.captureImage(contentFilter: filter, configuration: config)
    return (image, frame)
  }

  private func finish(_ result: Result<SelectedWindow, Error>) {
    let current = selection
    selection = nil
    current?.resume(with: result)
  }

  nonisolated func contentSharingPicker(_ picker: SCContentSharingPicker, didCancelFor stream: SCStream?) {
    Task { @MainActor in finish(.failure(CancellationError())) }
  }

  nonisolated func contentSharingPicker(_ picker: SCContentSharingPicker, didUpdateWith filter: SCContentFilter, for stream: SCStream?) {
    let selected = SelectedWindow(filter: filter)
    Task { @MainActor in finish(.success(selected)) }
  }

  nonisolated func contentSharingPickerStartDidFailWithError(_ error: Error) {
    Task { @MainActor in finish(.failure(ScreenCapturer.Failure.failed)) }
  }
}
