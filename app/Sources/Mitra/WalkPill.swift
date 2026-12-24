// "Step 2 · Stop" under the notch while a walkthrough is on, so the user always knows Mitra is
// following them, and can end it with one click. Like the Clear pill, it takes a click without
// making Mitra the active app, so the app the user is working in stays in front.

import AppKit
import SwiftUI

@MainActor
final class WalkPill: NSPanel {
  static let size = CGSize(width: 132, height: 26)

  private let stop: @MainActor () -> Void
  private let hosting: WalkPillHostingView

  init(stop: @escaping @MainActor () -> Void) {
    self.stop = stop
    hosting = WalkPillHostingView(rootView: WalkPillView(step: 1, stop: stop))
    super.init(
      contentRect: CGRect(origin: .zero, size: Self.size), styleMask: [.borderless, .nonactivatingPanel],
      backing: .buffered, defer: false)
    level = NSWindow.Level(rawValue: NSWindow.Level.mainMenu.rawValue + 2)
    collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
    isOpaque = false
    backgroundColor = .clear
    hasShadow = false
    hidesOnDeactivate = false
    isReleasedWhenClosed = false
    animationBehavior = .none
    title = "Walkthrough"  // for VoiceOver; it isn't shown
    contentView = hosting
  }

  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }

  func show(step: Int, below notch: CGRect, gap: CGFloat) {
    guard notch.width > 0 else { return }
    hosting.rootView = WalkPillView(step: step, stop: stop)
    setFrame(
      CGRect(
        x: notch.midX - Self.size.width / 2, y: notch.minY - gap - Self.size.height,
        width: Self.size.width, height: Self.size.height),
      display: true)
    guard !isVisible else { return }
    alphaValue = 0
    orderFrontRegardless()
    NSAnimationContext.runAnimationGroup { context in
      context.duration = 0.22
      animator().alphaValue = 1
    }
  }

  func hide() {
    guard isVisible else { return }
    NSAnimationContext.runAnimationGroup { context in
      context.duration = 0.18
      animator().alphaValue = 0
    } completionHandler: { [weak self] in
      Task { @MainActor in
        guard let self, self.alphaValue == 0 else { return }
        self.orderOut(nil)
      }
    }
  }
}

private final class WalkPillHostingView: NSHostingView<WalkPillView> {
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// Internal, not private, only so Snapshots.swift can draw it.
struct WalkPillView: View {
  let step: Int
  let stop: @MainActor () -> Void
  @State private var hovering = false

  var body: some View {
    HStack(spacing: 0) {
      Text("Step \(step)")
        .font(.system(size: 12, weight: .semibold).monospacedDigit())
        .foregroundStyle(.white.opacity(0.82))
        .contentTransition(.numericText())
        .frame(maxWidth: .infinity)
      Rectangle().fill(.white.opacity(0.16)).frame(width: 1, height: 14)
      Button(action: stop) {
        Text("Stop")
          .font(.system(size: 12, weight: .semibold))
          .foregroundStyle(.white.opacity(hovering ? 1 : 0.82))
          .frame(maxWidth: .infinity, maxHeight: .infinity)
          .contentShape(Rectangle())
      }
      .buttonStyle(.plain)
      .onHover { hovering = $0 }
      .accessibilityLabel("Stop the walkthrough")
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity)
    .background(.black, in: Capsule())
    .overlay(Capsule().strokeBorder(.white.opacity(hovering ? 0.22 : 0.12), lineWidth: 1))
    .animation(.easeOut(duration: 0.15), value: hovering)
    .animation(.spring(response: 0.35, dampingFraction: 0.8), value: step)
  }
}
