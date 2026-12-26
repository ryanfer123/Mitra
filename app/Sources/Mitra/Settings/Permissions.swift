// Refresh is always silent. Explicit access checks can trigger Apple's permission dialog.

import AVFoundation
import AppKit
import ApplicationServices
import Observation

@MainActor @Observable
final class Permissions {
  private(set) var microphone = true
  /// Needed to notice the talk keys while another app is in front.
  private(set) var accessibility = true
  private(set) var screenRecording = true
  private(set) var screenCheck: ScreenCapturer.Access?
  private(set) var checkingScreen = false
  @ObservationIgnored private var isSample = false

  init() { refresh() }

  /// The user changes these in System Settings, so the window looks again while it is open.
  func refresh() {
    guard !isSample else { return }
    let mic = AVCaptureDevice.authorizationStatus(for: .audio) == .authorized
    // Set only what changed, so the window isn't drawn again every second.
    if microphone != mic { microphone = mic }
    if accessibility != AXIsProcessTrusted() { accessibility.toggle() }
    let preflight = ScreenCapturer.isAllowed
    if screenRecording != preflight {
      screenRecording = preflight
      screenCheck = nil
    }
  }

  /// A successful manual check is not a grant for passive screen sharing.
  func checkScreenAccess() async {
    guard !isSample, !checkingScreen else { return }
    checkingScreen = true
    defer { checkingScreen = false }
    let access = await ScreenCapturer.checkAccess()
    guard !Task.isCancelled else { return }
    screenRecording = ScreenCapturer.isAllowed
    screenCheck = access
  }

  func clearScreenCheck() {
    screenCheck = nil
  }

  /// macOS asks about the microphone once. After a no, only System Settings can change it.
  func allowMicrophone() {
    guard AVCaptureDevice.authorizationStatus(for: .audio) == .notDetermined else { return open("Privacy_Microphone") }
    Task {
      _ = await AVCaptureDevice.requestAccess(for: .audio)
      refresh()
    }
  }

  func openAccessibility() { open("Privacy_Accessibility") }
  func openScreenRecording() { open("Privacy_ScreenCapture") }

  private func open(_ pane: String) {
    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)") {
      NSWorkspace.shared.open(url)
    }
  }

  /// Only for the snapshot pictures.
  func showForSnapshot(microphone: Bool = true, accessibility: Bool = true, screenRecording: Bool = true) {
    isSample = true
    (self.microphone, self.accessibility, self.screenRecording) = (microphone, accessibility, screenRecording)
  }
}
