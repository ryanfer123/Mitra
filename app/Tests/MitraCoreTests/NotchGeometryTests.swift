import CoreGraphics
import Testing

@testable import MitraCore

@Test func builtInDisplayUsesTheGapBetweenTheMenuBarAreas() {
  let place = notchPlace(
    frame: CGRect(x: -1470, y: 434, width: 1470, height: 956), safeTop: 32,
    left: CGRect(x: -1470, y: 1358, width: 646, height: 32),
    right: CGRect(x: -645, y: 1358, width: 645, height: 32))
  #expect(place == NotchPlace(rect: CGRect(x: -824, y: 1358, width: 179, height: 32), hasNotch: true))
}

@Test func externalDisplayGetsAPillAtTheTopCentre() {
  let pill = notchPlace(frame: CGRect(x: 0, y: 0, width: 2560, height: 1440), safeTop: 0, left: nil, right: nil)
  #expect(pill == NotchPlace(rect: CGRect(x: 1190, y: 1408, width: 180, height: 32), hasNotch: false))
}

@Test func aSafeAreaWithoutMenuBarAreasFallsBackToThePill() {
  let pill = notchPlace(frame: CGRect(x: 100, y: 50, width: 1000, height: 600), safeTop: 32, left: nil, right: nil)
  #expect(pill == NotchPlace(rect: CGRect(x: 510, y: 618, width: 180, height: 32), hasNotch: false))
}

@Test func areasThatLeaveNoGapFallBackToThePill() {
  // Left and right touch or overlap: there is no real notch to fill.
  let pill = notchPlace(
    frame: CGRect(x: 0, y: 0, width: 1000, height: 600), safeTop: 32,
    left: CGRect(x: 0, y: 568, width: 500, height: 32), right: CGRect(x: 500, y: 568, width: 500, height: 32))
  #expect(!pill.hasNotch)
}
