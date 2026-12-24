// Tests for OpenWidget.swift: how Mitra's own windows are described to the AI.
import CoreGraphics
import Testing

@testable import MitraCore

@Test func aWidgetsBoxCountsFromTheTopLeftOfItsDisplay() {
  // A second display to the right of the main one. AppKit counts y from the bottom.
  let display = CGRect(x: 1000, y: 0, width: 2000, height: 1000)
  let box = boxOnDisplay(CGRect(x: 1200, y: 100, width: 400, height: 300), display)
  #expect(box == ScreenAnchor(x: 100, y: 600, width: 200, height: 300))
  #expect(boxOnDisplay(CGRect(x: 0, y: 0, width: 500, height: 500), display) == nil)  // on the main display
}

@Test func aLongTitleIsCutTheWayTheHelperCountsIt() {
  let title = String(repeating: "🎬", count: 100)  // 200 in JavaScript, 100 in Swift
  #expect(OpenWidget(id: "video", title: title, size: .medium).title?.utf16.count == 120)
  #expect(OpenWidget(id: "video", title: "", size: .medium).title == nil)
}
