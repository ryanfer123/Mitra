import Foundation
import Testing
@testable import MitraCore

@Suite struct CursorPlacementTests {
  @Test(arguments: [CGPoint(x: 1, y: 1), CGPoint(x: 1439, y: 899),
                    CGPoint(x: 1, y: 899), CGPoint(x: 1439, y: 1), CGPoint(x: 720,y:450)])
  func visibleAtEdges(_ point: CGPoint) throws {
    for origin in [CGPoint.zero, CGPoint(x:-1440, y:-250), CGPoint(x:200, y:900)] {
      let display = CGRect(origin:origin, size: CGSize(width:1440,height:900))
      let control = CGRect(x: origin.x+point.x-1, y:origin.y+point.y-1, width:2, height:2)
      let placement = try #require(CursorPlacement(control:control, display:display))
      #expect(display.contains(placement.frame))
      #expect(control.contains(placement.tip))
    }
  }
  @Test func followsTheEntireRoute() throws {
    let place = try #require(CursorPlacement(control: CGRect(x:220,y:80,width:40,height:40),
                                              display:CGRect(x:0,y:0,width:1440,height:900)))
    let from = CGPoint(x:720,y:860)
    #expect(place.origin(from:from,progress: -1) == from)
    #expect(place.origin(from:from,progress: 0.5) == CGPoint(x:480,y:458))
    #expect(place.origin(from:from,progress: 1.1) == place.frame.origin)
  }

  @Test func offscreenAndEmptyTargetsStayHidden() {
    let screen = CGRect(x:0, y:0, width:1440, height:900)
    #expect(CursorPlacement(control:.zero, display:screen) == nil)
    #expect(CursorPlacement(control:screen.offsetBy(dx:1440,dy:0), display:screen) == nil)
  }
}
