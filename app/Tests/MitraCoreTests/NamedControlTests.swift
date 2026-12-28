import Foundation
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

extension NamedControlTests {
  @Test(arguments:["Open Sample Reader and select the Reading Queue tab",
    "Show me the Reading Queue tab in Sample Reader",
    "In Sample Reader, switch to the Reading Queue tab",
    "Launch Sample Reader and go to Reading Queue tab"])
  func appSpecificTab(_ command:String) throws {
    let request = try #require(NamedControl(command))
    #expect(DesktopRequest(command) == .selectControl(request))
    #expect(request.app == "Sample Reader" && request.label == "Reading Queue")
    #expect(request.customTab)
    #expect(request.matches(title:"reading queue",description:nil))
    #expect(!request.matches(title:"Reading Queue",description:"Delete"))
    for role in ["AXRadioButton","AXTab","AXButton","AXMenuItem"] {
      for realGroup in [false,true] {
        for state in [false,true] {
          let canPress = request.permits(role:role,subrole:nil,inToolbar:false,inTabs:true,
                                       pressableSegment:state,inTabGroup:realGroup)
          #expect(canPress == (realGroup && state && ["AXRadioButton","AXTab"].contains(role)))
        }
      }
      #expect(!request.permits(role:role,subrole:nil,inToolbar:true,inTabs:false,pressableSegment:true))
    }
  }

  @Test(arguments:["Reading Queue","Reading Queue button","Send tab","Close tab","Delete Project tab",
    "Library then quit tab","Save tab","Next tab","Billing tab","Buy now tab","LogIn tab",
    "Permissions tab","My account tab","Library and select Home tab","Cancel tab","Open URL tab"])
  func noCommandExpansion(_ words:String) {
    #expect(NamedControl("Open Sample Reader and click " + words) == nil)
  }

  @Test func navigationContext() throws {
    let request = try #require(NamedControl("Open Music and click the magnifying glass icon"))
    #expect(request.label == "Search")
    #expect(request.evidence(title:"",description:"",linkedLabel:"Search",help:"") == .named)
    #expect(request.evidence(title:"",description:"",linkedLabel:"",help:"Show Search") == .named)
    #expect(request.evidence(title:"",description:"",linkedLabel:"",help:"") == .unnamed)
    #expect(request.evidence(title:"",description:"Delete",linkedLabel:"",help:"Search") == .conflict)
    #expect(request.evidence(title:"Search",description:"",linkedLabel:"Share",help:"") == .conflict)
    #expect(request.evidence(title:"",description:"",linkedLabel:"",help:"Clear Search") == .conflict)
    #expect(NamedControl("In Studio, select the Phase 2 tab")?.label == "Phase 2")
    #expect(NamedControl("Open Studio and select the संगीत tab")?.label == "संगीत")
  }

  @Test func reviewedPair() throws {
    let command = "Open Sample Reader and select the Reading Queue tab, then open Activity Monitor and select Memory, then tile both"
    let sequence = try #require(WorkspaceSequence(command))
    #expect(DesktopRequest(command) == .sequence(sequence))
    #expect(sequence.steps.map(\.app) == ["Sample Reader","Activity Monitor"])
    #expect(sequence.tile)
    guard case .select(let first) = sequence.steps[0].action else { Issue.record("Lost tab action"); return }
    #expect(first.customTab && first.label == "Reading Queue")
  }
}

extension NamedControlTests {
  @Test func preservesPositionAndTabAcrossApps() throws {
    let text = "Open Sample Reader and switch to the Reading Queue tab on the right, then open Music and go to Playlists, then tile both"
    let pair = try #require(WorkspaceSequence(text))
    #expect(DesktopRequest(text) == .sequence(pair))
    #expect(pair.tile)
    #expect(pair.steps.count == 2)
    guard case .select(let tab) = pair.steps.first?.action else { Issue.record("Missing tab"); return }
    #expect(tab.side == .right && tab.label == "Reading Queue")
    #expect(pair.completion(for:["Sample Reader","Music"]).contains("Reading Queue on the right"))
    let vertical = try #require(NamedControl("In Studio, go to the Timeline tab at the bottom"))
    let bounds = CGRect(x:-100,y:-600,width:650,height:560)
    #expect(vertical.includes(CGRect(x:0,y:-180,width:60,height:48),in:bounds))
    #expect(!vertical.includes(CGRect(x:0,y:-540,width:60,height:48),in:bounds))
  }
}

@Test func keepExplicitTabInSarvamReview() throws {
  let task = "Open Sample Reader and select the Reading Queue tab"
  #expect(DesktopRequest(task)?.reviewAction == "Select the Reading Queue tab in Sample Reader")
  #expect(DesktopRequest("Open Sample Reader and select Files")?.reviewAction == "Select Files in Sample Reader")
  let sequence = try #require(WorkspaceSequence(task + ", then open Maps"))
  let body = try #require(try sequence.request(model:"").httpBody)
  #expect(String(decoding:body,as:UTF8.self).contains("select tab"))
}

@Test func constrainAlternateSearchButtons() throws {
  let target = try #require(NamedControl("Open Field Lab and click Search"))
  for help in ["Show search field (⌘F)","Find…","Open search bar","Focus search field"] {
    #expect(target.evidence(title:"🔎",description:"",linkedLabel:"",help:help) == .named)
  }
  for help in ["Find and replace","Delete","Send","Clear search",""] {
    #expect(target.evidence(title:"🔎",description:"",linkedLabel:"",help:help) == .conflict)
  }
  func eligible(_ id:String, direct:Bool = true, tabs:Bool = false, subrole:String = "") -> Bool {
    target.visualSearchCandidate(role:"AXButton",subrole:subrole,identifier:id,direct:direct,inTabs:tabs)
  }
  #expect(eligible("Find"))
  #expect(!eligible("Delete"))
  #expect(!eligible("Find",direct:false))
  #expect(!eligible("",tabs:true))
  #expect(!eligible("Search",subrole:"AXCloseButton"))
}
