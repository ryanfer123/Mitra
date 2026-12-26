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

@Test(arguments: [CGFloat(140), 179, 220, 280, 360], [-96.0, -32, 0, 32, 96])
func dashboardKeepsControlsAwayFromCamera(width: CGFloat, x: Double) {
  let screen = CGRect(x: -1470, y: 434, width: 1470, height: 956)
  let camera = NotchPlace(rect: CGRect(x: screen.midX-width/2, y: screen.maxY-32, width: width, height: 32), hasNotch: true)
  for y in [0.0, 14, 32, 64] {
    let layout = DashboardPlacement(screen: screen, camera: camera, horizontal: x, vertical: y)
    #expect(layout.centerX == screen.midX + CGFloat(x))
    #expect(layout.drop == CGFloat(y))
    let below = layout.headerInset + layout.drop >= 32
    #expect(below || layout.centerX - 300 + 108 <= camera.rect.minX)
    #expect(below || layout.centerX + 300 - 192 >= camera.rect.maxX)
    if width == 179 && x == 0 { #expect(layout.headerInset == 0) }
  }
}

@Test func dashboardStaysOnNarrowExternalDisplays() {
  let screen = CGRect(x: 1500, y: -700, width: 640, height: 510)
  let camera = notchPlace(frame: screen, safeTop: 0, left: nil, right: nil)
  let layout = DashboardPlacement(screen: screen, camera: camera, horizontal: 200, vertical: 500)
  #expect(layout.centerX == screen.maxX - 300)
  #expect(layout.drop == 30)
  #expect(layout.headerInset == 0)
  let reset = DashboardPlacement(screen: screen, camera: camera, horizontal: .nan, vertical: -.infinity)
  #expect(reset.centerX == screen.midX)
  #expect(reset.drop == 0)
}
