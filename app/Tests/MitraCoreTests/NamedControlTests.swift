import Testing
@testable import MitraCore

@Suite struct NamedControlTests {
  @Test(arguments:[
    "Open Activity Monitor and select Memory",
    "Cowork, open Activity Monitor and click the Memory tab.",
    "Can you launch Activity Monitor, then select memory?",
    "Show me the Memory tab in Activity Monitor",
    "Please show the Memory tab in Activity Monitor.",
    "Switch to Activity Monitor and then click on its Memory tab"
  ]) func routes(_ text:String) {
    let request = NamedControl(text)
    #expect(request?.app == "Activity Monitor")
    #expect(request?.label == "Memory")
  }

  @Test(arguments:["Clock","Calculator","Calendar","Maps","Notes","Reminders","TextEdit","my calender app",
                   "Apple Clock","the Apple Calculator","Text Edit","iCal","Apple Maps","Terminal","iTerm2",
                   "Ghostty","Mitra","Keychain Access","System Settings"])
  func reserved(_ name:String) {
    #expect(NamedControl("Open \(name) and click Home") == nil)
    #expect(NamedControl("Show the Search tab in \(name)") == nil)
  }

  @Test(arguments:[
    "Don't open Music and click Library", "Open Music and click Cancel", "Open Music and click Buy",
    "Open Music and click Delete", "Open Music and click Share", "Open Music and click Send",
    "Open Music and click Library then Play", "Open Music and Photos and select Home",
    "Open Music and click Search for Mumbai", "Open Music and select Settings",
    "Show the Home tab in Photos or Music", "Open ../Music and click Library",
    "Open Music and click on the first button", "Open Music and click Accept",
    "Open Music and click Library\nthen click Home", "Open Music and click Home\u{202e}",
    "Open Music and click Library and then delete all", "Open Music and click Home page"
  ]) func noAmbiguousOrDangerousActions(_ text:String) {
    #expect(NamedControl(text) == nil)
  }

  @Test(arguments:["Open Activity Monitor and click Search", "Open Music and click Library",
                   "Show me the Network tab in Activity Monitor", "Open Activity Monitor and select Memory"])
  func routesBeforeCompoundSearch(_ text:String) throws {
    let request = try #require(NamedControl(text))
    #expect(DesktopRequest(text) == .selectControl(request))
  }

  @Test func toolbarSearchOnly() throws {
    let request = try #require(NamedControl("Open Music and click Search"))
    #expect(request.permits(role:"AXButton",subrole:"AXSearchButton",inToolbar:true,inTabs:false))
    #expect(request.permits(role:"AXButton",subrole:"AXToolbarButton",inToolbar:true,inTabs:false))
    #expect(!request.permits(role:"AXButton",subrole:"AXToolbarButton",inToolbar:false,inTabs:true))
    #expect(!request.permits(role:"AXButton",subrole:"AXSearchButton",inToolbar:false,inTabs:true))
    #expect(!request.permits(role:"AXButton",subrole:"AXCloseButton",inToolbar:true,inTabs:false))
  }

  @Test func exactNavigationLabels() throws {
    let request = try #require(NamedControl("Open Photos and click Library"))
    #expect(request.matches(title:" Library ",description:nil))
    #expect(request.matches(title:nil,description:"LIBRARY"))
    #expect(!request.matches(title:"Library",description:"Delete Library"))
    #expect(!request.matches(title:nil,description:nil))
    #expect(!request.matches(title:"Library…",description:nil))
    #expect(!request.matches(title:"My Library",description:nil))
    #expect(request.permits(role:"AXButton",subrole:nil,inToolbar:true,inTabs:false))
    #expect(!request.permits(role:"AXButton",subrole:nil,inToolbar:false,inTabs:false))
    #expect(!request.permits(role:"AXButton",subrole:"AXCloseButton",inToolbar:true,inTabs:false))
    for role in ["AXWebArea","AXMenuItem","AXTextField","AXLink","AXSheet","AXCheckBox"] {
      #expect(!request.permits(role:role,subrole:nil,inToolbar:true,inTabs:true))
    }
  }

  @Test func onlyTabsForExplicitTabRequest() throws {
    let request = try #require(NamedControl("Show the Favorites tab in Example Viewer"))
    #expect(request.permits(role:"AXRadioButton",subrole:nil,inToolbar:false,inTabs:true))
    #expect(request.permits(role:"AXTab",subrole:"AXTabButton",inToolbar:true,inTabs:false))
    #expect(!request.permits(role:"AXButton",subrole:nil,inToolbar:true,inTabs:false))
    #expect(!request.permits(role:"AXRadioButton",subrole:nil,inToolbar:false,inTabs:false))
    let memory = try #require(NamedControl("Open Activity Monitor and select Memory"))
    #expect(!memory.permits(role:"AXButton",subrole:nil,inToolbar:true,inTabs:false))
  }

  @Test func validateActualBundle() {
    for id in MacPlan.apps.values { #expect(!NamedControl.permits(bundleID:id.uppercased())) }
    for id in ["com.apple.Terminal","com.googlecode.iterm2","app.mitra.mac","com.apple.systempreferences",""] {
      #expect(!NamedControl.permits(bundleID:id))
    }
    #expect(NamedControl.permits(bundleID:"com.apple.ActivityMonitor"))
    #expect(NamedControl.permits(bundleID:"org.example.player"))
  }

  @Test func nativeSegmentEvidence() throws {
    let tab = try #require(NamedControl("Open Activity Monitor and select Memory"))
    let search = try #require(NamedControl("Open Activity Monitor and click Search"))
    #expect(tab.permits(role:"AXRadioButton",subrole:"",inToolbar:true,inTabs:false))
    #expect(!tab.permits(role:"AXRadioButton",subrole:"AXCustomSegment",inToolbar:true,inTabs:false))
    #expect(tab.permits(role:"AXRadioButton",subrole:"AXCustomSegment",inToolbar:true,inTabs:false,pressableSegment:true))
    #expect(!tab.permits(role:"AXButton",subrole:"AXCustomSegment",inToolbar:true,inTabs:false,pressableSegment:true,directSearchButton:true))
    #expect(!search.permits(role:"AXButton",subrole:"AXCustomSearch",inToolbar:true,inTabs:false))
    #expect(search.permits(role:"AXButton",subrole:"AXCustomSearch",inToolbar:true,inTabs:false,directSearchButton:true))
    #expect(!search.permits(role:"AXButton",subrole:"AXCustomSearch",inToolbar:false,inTabs:true,directSearchButton:true))
    for subrole in ["AXCloseButton","AXZoomButton","AXDefaultButton","AXCancelButton","AXSecureTextField"] {
      #expect(!tab.permits(role:"AXRadioButton",subrole:subrole,inToolbar:true,inTabs:true,pressableSegment:true))
      #expect(!search.permits(role:"AXButton",subrole:subrole,inToolbar:true,inTabs:false,directSearchButton:true))
    }
  }
}
