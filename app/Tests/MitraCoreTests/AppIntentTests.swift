import Foundation
import Testing
@testable import MitraCore

@Suite struct AppIntentTests {
  @Test(arguments:["Calculator","Clock","VS Code","Brave Browser","Microsoft Word","PDFgear","Photos","IINA","TextEdit","Other Vendor 2026"])
  func quit(_ app:String) {
    #expect(DesktopRequest("Please close \(app) for me.") == .quitApp(app))
    #expect(DesktopRequest("Cowork, quit \(app)") == .quitApp(app))
    #expect(DesktopRequest("Could you exit \(app)?") == .quitApp(app))
  }

  @Test(arguments:["Close the tab","close all apps","close my windows","quit Finder","force quit Calculator",
                   "close ../Calendar","do not quit Safari","close it","close this window","close Mail then send","quit Mitra"])
  func noImplicitQuit(_ input:String) {
    #expect(AppIntent.quitName(input) == nil)
  }

  @Test func matchOnlyCompleteNames() {
    let code = URL(filePath:"/Applications/Visual Studio Code.app")
    for name in ["Code","VS Code","my Visual Studio Code app"] {
      #expect(AppCatalog.matchesRunning(name,display:"Code",url:code))
    }
    for name in ["Studio","Visual","Co","/Code","VS Code and Safari"] {
      #expect(!AppCatalog.matchesRunning(name,display:"Code",url:code))
    }
  }

  @Test(arguments:["Brave","Brave Browser","Safari","Google Chrome","Firefox","Microsoft Edge","Vivaldi","Arc","Opera","Zen"])
  func web(_ browser:String) {
    #expect(DesktopRequest("Open hotels for me on \(browser)") == .searchApp(browser,"hotels"))
    #expect(DesktopRequest("Can you find hotels in Mumbai in \(browser)?") == .searchApp(browser,"hotels in Mumbai"))
    #expect(DesktopRequest("Open \(browser) and search for Mumbai hotels") == .searchApp(browser,"Mumbai hotels"))
  }

  @Test func nativeSearchAndSafety() throws {
    #expect(DesktopRequest("Open Example Studio and search for Kerala") == .searchApp("Example Studio","Kerala"))
    #expect(DesktopRequest("Find hotels in Mumbai") == nil)
    #expect(DesktopRequest("Do not search for hotels on Brave") == nil)
    #expect(DesktopRequest("Open the stopwatch in Clock") == .operate("Open Clock and show the stopwatch."))
    #expect(AppIntent.search("Search !g hotels in Brave") == nil)
    #expect(AppIntent.search("Open Brave and search for " + String(repeating:"x",count:321)) == nil)

  }

  @Test func movement() {
    #expect(CursorPlacement.travelTime(distance:0) == 0.19)
    #expect(CursorPlacement.travelTime(distance:500) == 0.315)
    #expect(CursorPlacement.travelTime(distance:5000) == 0.38)
  }
}
