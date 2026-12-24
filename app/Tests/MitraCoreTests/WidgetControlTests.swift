// Tests for WidgetControl.swift: which widgets a voice command means, how big they get, where they go.
import CoreGraphics
import Testing

@testable import MitraCore

private let screen = CGRect(x: 0, y: 0, width: 1440, height: 900)

@Test func aTargetMeansOneWidgetAKindOrAll() {
  #expect(widgetMatches("drawing:2", "drawing:2"))
  #expect(widgetMatches("drawing:2", "drawing"))
  #expect(widgetMatches("video", "all"))
  #expect(widgetMatches("build:Me/App", "build:me/app"))
  #expect(!widgetMatches("drawing:2", "drawing:1"))
  #expect(!widgetMatches("build:me/app2", "build:me/app"))
  #expect(!widgetMatches("video", ""))
}

@Test func biggerAndSmallerGoOneStepAndStopAtTheEnds() {
  #expect(SizeChange.bigger.applied(to: .small) == .medium)
  #expect(SizeChange.bigger.applied(to: .medium) == .large)
  #expect(SizeChange.bigger.applied(to: .large) == .large)
  #expect(SizeChange.smaller.applied(to: .large) == .medium)
  #expect(SizeChange.smaller.applied(to: .medium) == .small)
  #expect(SizeChange.smaller.applied(to: .small) == .small)
  for size in [WidgetSize.small, .medium, .large] {
    #expect(SizeChange.small.applied(to: size) == .small)
    #expect(SizeChange.medium.applied(to: size) == .medium)
    #expect(SizeChange.large.applied(to: size) == .large)
  }
}

@Test func aSpotKeepsTheWidgetsSize() {
  let size = CGSize(width: 400, height: 300)
  #expect(placedFrames([size], at: .spot(.topRight), in: screen) == [CGRect(x: 1020, y: 580, width: 400, height: 300)])
  #expect(placedFrames([size], at: .spot(.bottomLeft), in: screen) == [CGRect(x: 20, y: 20, width: 400, height: 300)])
  #expect(placedFrames([size], at: .spot(.center), in: screen) == [CGRect(x: 520, y: 300, width: 400, height: 300)])
  #expect(placedFrames([size], at: .spot(.left), in: screen) == [CGRect(x: 20, y: 300, width: 400, height: 300)])
}

@Test func aPointIsTheMiddleButTheWidgetStaysOnScreen() {
  let size = CGSize(width: 400, height: 300)
  let middle = placedFrames([size], at: .point(CGPoint(x: 700, y: 400)), in: screen)
  #expect(middle == [CGRect(x: 500, y: 250, width: 400, height: 300)])
  let corner = placedFrames([size], at: .point(CGPoint(x: 1440, y: 0)), in: screen)
  #expect(corner == [CGRect(x: 1020, y: 20, width: 400, height: 300)])
}

@Test func severalWidgetsMovedTogetherNeverOverlap() {
  let sizes = Array(repeating: CGSize(width: 300, height: 390), count: 4)
  for spot in WidgetSpot.allCases {
    let frames = placedFrames(sizes, at: .spot(spot), in: screen)
    for (i, a) in frames.enumerated() {
      #expect(screen.insetBy(dx: 20, dy: 20).contains(a), "\(spot)")
      for b in frames.dropFirst(i + 1) { #expect(!a.intersects(b), "\(spot)") }
    }
  }
}

@Test func growingKeepsTheEdgesNearestTheScreensEdge() {
  let big = CGSize(width: 800, height: 500)
  // Lower left: grows up and to the right. Upper right: grows down and to the left.
  #expect(resizedInPlace(CGRect(x: 24, y: 24, width: 560, height: 343), to: big, in: screen).origin == CGPoint(x: 24, y: 24))
  let upper = resizedInPlace(CGRect(x: 860, y: 537, width: 560, height: 343), to: big, in: screen)
  #expect(upper.maxX == 1420 && upper.maxY == 880)
}

@Test func aVideoResizedByHandStillHasASizeName() {
  let sizes = [WidgetSize.small, .medium, .large].map { videoSize($0, in: screen, bar: 28) }
  #expect(sizes[0].width < sizes[1].width && sizes[1].width < sizes[2].width)
  #expect(videoSizeName(width: sizes[1].width, in: screen, bar: 28) == .medium)
  #expect(videoSizeName(width: 1100, in: screen, bar: 28) == .large)
  #expect(videoSizeName(width: 330, in: screen, bar: 28) == .small)
}

@Test func liveCardsHaveThreeWidths() {
  #expect([WidgetSize.small, .medium, .large].map(liveCardWidth) == [290, 340, 420])
}
