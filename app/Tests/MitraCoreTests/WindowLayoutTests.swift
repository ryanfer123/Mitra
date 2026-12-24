// Tests for WindowLayout.swift: where each spot puts a window, and the flip between AppKit and
// the Accessibility API.
import CoreGraphics
import Foundation
import Testing

@testable import MitraCore

private let visible = CGRect(x: 0, y: 70, width: 1440, height: 830)  // below the menu bar, above the Dock

@Test func halvesAndQuartersFillTheVisibleScreen() {
  #expect(frame(for: .left, in: visible) == CGRect(x: 0, y: 70, width: 720, height: 830))
  #expect(frame(for: .right, in: visible) == CGRect(x: 720, y: 70, width: 720, height: 830))
  #expect(frame(for: .top, in: visible) == CGRect(x: 0, y: 485, width: 1440, height: 415))
  #expect(frame(for: .bottomRight, in: visible) == CGRect(x: 720, y: 70, width: 720, height: 415))
  #expect(frame(for: .full, in: visible) == visible)
  #expect(frame(for: .minimize, in: visible) == nil)
  let middle = frame(for: .center, in: visible)!
  #expect(abs(middle.midX - visible.midX) <= 1 && abs(middle.midY - visible.midY) <= 1)
}

@Test func accessibilityMeasuresFromTheTopOfTheMainScreen() {
  // A window at the top left of a 900-point-high main screen, just under a 30-point menu bar.
  let appKit = CGRect(x: 0, y: 470, width: 720, height: 400)
  let ax = accessibilityRect(appKit, mainHeight: 900)
  #expect(ax == CGRect(x: 0, y: 30, width: 720, height: 400))
  #expect(appKitRect(ax, mainHeight: 900) == appKit)
}
