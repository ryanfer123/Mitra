import AppKit
import Carbon.HIToolbox
import MitraCore
import ScreenCaptureKit

/// Only called by the executor of a reviewed, named Mac navigation step.
/// An explicit Settings check can verify access when the preflight is stale.

@MainActor enum CoworkWindowReader {
  // A cold Vision request can outlive the foreground task. Limit the
  // executor's wait and never queue another image behind a stuck request.
  private static var recognitionInFlight = false

  static func match(_ request:NamedControl, app:NSRunningApplication, window:AXUIElement, candidates:[CGRect],
                    settings:SettingsStore, detailed:Bool = false, onDenial:()->Void = {}, valid:()->Bool) async -> CGRect? {
    guard settings.coworkWindowRecognition, let bundle = app.bundleIdentifier,
          let frame = MacControls.frame(window), !frame.isEmpty else { return nil }
    let pid = app.processIdentifier
    let root = AXUIElementCreateApplication(pid)
    AXUIElementSetMessagingTimeout(root,0.15)
    func allowed() -> Bool {
      guard !Task.isCancelled, settings.coworkWindowRecognition, valid(), !app.isHidden, !app.isTerminated,
            NSWorkspace.shared.frontmostApplication?.processIdentifier == pid,
            let focused = LiveInput.element(root,"AXFocusedWindow"), CFEqual(focused,window),
            MacControls.frame(window) == frame, MacControls.attr(window,"AXProtectedContent") as? Bool != true,
            MacControls.attr(window,"AXSubrole") as? String == "AXStandardWindow",
            MacControls.attr(window,"AXModal") as? Bool != true,
            (MacControls.attr(window,"AXSheets") as? [AXUIElement] ?? []).isEmpty else { return false }
      if let field = LiveInput.element(root,"AXFocusedUIElement"),
         MacControls.attr(field,"AXSubrole") as? String == "AXSecureTextField" ||
         MacControls.attr(field,"AXProtectedContent") as? Bool == true { return false }
      return CoworkWindowText.eligible(enabled:settings.coworkWindowRecognition,accessibility:AXIsProcessTrusted(),
        secureInput:IsSecureEventInputEnabled(),
        bundle:bundle,excluded:settings.blockedIDs)
    }
    guard !recognitionInFlight, (1...20).contains(candidates.count), allowed() else { return nil }
    guard ScreenCapturer.access.local else { onDenial(); return nil }
    let started = ContinuousClock.now
    var event = "window_unavailable"
    defer { TurnTiming().cowork(0,action:event,since:started) }
    do {
      let shareable = try await SCShareableContent.excludingDesktopWindows(true,onScreenWindowsOnly:true)
      let matches = shareable.windows.filter {
        $0.owningApplication?.processID == pid && $0.owningApplication?.bundleIdentifier == bundle &&
          $0.windowLayer == 0 && $0.isOnScreen && $0.frame == frame
      }
      guard matches.count == 1, let target = matches.first, allowed() else { return nil }
      let filter = SCContentFilter(desktopIndependentWindow:target)
      let config = SCStreamConfiguration()
      let scale = min(CGFloat(filter.pointPixelScale),ScreenCapturer.maxSide / max(frame.width,frame.height))
      config.width = max(1,Int((frame.width * scale).rounded()))
      config.height = max(1,Int((frame.height * scale).rounded()))
      config.showsCursor = false
      config.ignoreShadowsSingleWindow = true
      config.includeChildWindows = false
      event = "window_capture_stopped"
      let image = try await SCScreenshotManager.captureImage(contentFilter:filter,configuration:config)
      guard allowed(), !recognitionInFlight else { return nil }
      recognitionInFlight = true
      let lookup = Task<CGRect?,Never> { @MainActor in
        defer { recognitionInFlight = false }
        return try? await CoworkWindowText.find(request,image:image,window:frame,
                                               candidates:candidates,icons:request.customTab ? nil : NavigationIcon.shared,detailed:detailed)
      }
      defer { lookup.cancel() }
      let pending = await results(of:[lookup],within:.seconds(3))
      guard let finished = pending[0] else { event = "window_timeout"; return nil }
      event = "window_no_match"
      guard let result = finished, allowed() else { return nil }
      event = candidates.contains(result) ? "window_icon" : "window_label"
      return result
    } catch let error as SCStreamError where error.code == .userDeclined {
      ScreenCapturer.record(.denied)
      onDenial()
      return nil
    } catch { return nil }
  }
}
