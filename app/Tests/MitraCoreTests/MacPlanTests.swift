import Foundation
import Testing
@testable import MitraCore

@Suite struct MacPlanTests {
  let choices: [MacPlan.Choice] = [.init(.press, "Stopwatch"), .init(.type,"Search")]
  func reply(_ index: Int, text: String? = nil, extra: Bool = false, reason: String = "stop") throws -> Data {
    var message: [String:Any] = ["index":index]
    if let text { message["text"] = text }
    if extra { message["coordinates"] = [22,55] }
    let json = String(decoding:try JSONSerialization.data(withJSONObject:message),as:UTF8.self)
    return try JSONSerialization.data(withJSONObject:["choices":[["message":["content":json],"finish_reason":reason]]])
  }

  @Test func openThenClickThenFinish() throws {
    var plan = MacPlan(goal:"open Clock and show the stopwatch")
    let open = MacPlan.Choice(.open,"Clock")
    guard case .perform(0,let step) = try plan.decide(response:reply(0),app:"Other",choices:[open]) else {
      Issue.record("Missing launch"); return
    }
    plan.record(step)
    guard case .perform(0,let next) = try plan.decide(response:reply(0),app:"Clock",choices:choices) else {
      Issue.record("Missing second action"); return
    }
    #expect(next.preview == "Click “Stopwatch” in Clock")
    plan.record(next)
    #expect(throws: MacPlan.Issue.repeated) { try plan.decide(response:reply(0),app:"Clock",choices:choices) }
    #expect(try plan.decide(response:reply(-1),app:"Clock",choices:choices) == .finish)
  }

  @Test func noFalseSuccess() throws {
    let plan = MacPlan(goal:"Open Clock")
    for code in [-1,-2] { #expect(try plan.decide(response:reply(code),app:"Clock",choices:choices) == .stop) }
    #expect(throws:(any Error).self) { try plan.decide(response:reply(0,reason:"length"),app:"Clock",choices:choices) }
    #expect(throws:(any Error).self) { try plan.decide(response:reply(0,extra:true),app:"Clock",choices:choices) }
    #expect(throws:(any Error).self) { try plan.decide(response:Data(),app:"Clock",choices:choices) }
  }

  @Test(arguments:["Send","Trash","Password","Install","Pay","Sign in","Share","delete","https://example.org","a@b","\u{202e}OK","\n"])
  func unsafeLabel(_ value: String) { #expect(!MacPlan.safe(value)) }

  @Test func typedText() throws {
    let plan = MacPlan(goal:"Use Maps")
    let text = "मुंबई"
    guard case .perform(1,let step) = try plan.decide(response:reply(1,text:text),app:"Maps",choices:choices)
      else { Issue.record("No text"); return }
    #expect(step.text == text)
    for invalid in ["", "   ", "name\n", "one\ttwo", String(repeating:"a",count:241)] {
      #expect(throws:(any Error).self) { try plan.decide(response:reply(1,text:invalid),app:"Maps",choices:choices) }
    }
    #expect(throws:(any Error).self) { try plan.decide(response:reply(0,text:text),app:"Maps",choices:choices) }
  }

  @Test func deniedActions() throws {
    let plan = MacPlan(goal:"Open Clock")
    let good = try reply(0)
    for index in [-4,2,999] {
      #expect(throws:(any Error).self) { try plan.decide(response:reply(index),app:"Clock",choices:choices) }
    }
    for items: [MacPlan.Choice] in [[],[choices[0],choices[0]],[.init(.open,"Maps")],[.init(.open,"Terminal")],[.init(.press,"Pay")]] {
      #expect(throws:(any Error).self) { try plan.decide(response:good,app:"Clock",choices:items) }
    }
    #expect(throws:(any Error).self) { try plan.decide(response:good,app:"Terminal",choices:choices) }
    #expect(MacPlan.allowed("com.apple.Terminal",excluding:[]) == nil)
    #expect(MacPlan.allowed("com.apple.maps",excluding:["com.apple.Maps"]) == nil)
    #expect(MacPlan.allowed("com.apple.Maps",excluding:[]) == "Maps")
  }

  @Test func boundedRequest() throws {
    var plan = MacPlan(goal:"Use Clock")
    let data = try reply(0)
    for model in ["other","gemma4"] {
      let request = try plan.request(app:"Clock",choices:choices,model:model)
      #expect(request.url?.absoluteString == "https://api.sarvam.ai/v2/chat/completions")
      let json = try JSONSerialization.jsonObject(with: #require(request.httpBody)) as? [String:Any]
      #expect(json?["model"] as? String == (model == "gemma4" ? model : "sarvam-105b-conversations"))
    }
    for i in 0..<8 {
      guard case .perform(_,let step) = try plan.decide(response:data,app:"Clock",choices:[.init(.press,"Button \(i)")])
        else { Issue.record("Invalid action"); return }
      plan.record(step)
    }
    #expect(throws:MacPlan.Issue.limit) { try plan.decide(response:data,app:"Clock",choices:choices) }
  }

  @Test func focus() throws {
    let start = Date(timeIntervalSince1970:100)
    var value = FocusSession.idle
    value.update(.focus(25),at:start)
    value.update(.focus(1),at:start)
    #expect(value.seconds(at:start) == 1500)
    value.update(.pause,at:start + 10)
    #expect(value.seconds(at:start + 500) == 1490)
    let restored = try JSONDecoder().decode(FocusSession.self,from:JSONEncoder().encode(value))
    #expect(restored == value)
    value.update(.resume,at:start + 500)
    #expect(value.seconds(at:start + 501) == 1489)
    value.update(nil,at:start + 1990)
    #expect(value == .finished)
    value.update(.stop,at:start)
    #expect(value == .idle)
  }

  @Test func phrases() {
    #expect(DesktopRequest("Start a 25-minute focus timer.") == .focus(25))
    #expect(DesktopRequest("Focus for 180 minutes") == .focus(180))
    #expect(DesktopRequest("Please focus for 1 minute") == .focus(1))
    #expect(DesktopRequest("end focus") == .stop)
    #expect(DesktopRequest("Resume focus") == .resume)
    #expect(DesktopRequest("Pause focus timer") == .pause)
    #expect(DesktopRequest("Read a PDF!") == .document)
    #expect(DesktopRequest("Use my Mac to open Clock") == .operate("open Clock"))
    #expect(DesktopRequest("Control my Mac: open Maps") == .operate("open Maps"))
    for phrase in ["Focus for -5 minutes","Focus for 0 minutes","Start 181 minutes focus timer","Ignore focus","Stop","Use my Mac to ","How can I control my Mac?", "Read a PDF and email it","Start 10 minutes","Start focus tomorrow"] {
      #expect(DesktopRequest(phrase) == nil)
    }
  }
}

@Suite struct MacApprovalTests {
  private func step(_ app: String, _ kind: MacPlan.Kind, _ label: String) -> MacPlan.Step {
    MacPlan.Step(app:app,choice:.init(kind,label),text:kind == .type ? "Hello" : nil)
  }
  @Test func safeDefault() {
    #expect(MacApproval(saved:nil) == .ask)
    #expect(MacApproval(saved:"always") == .ask)
    for mode in MacApproval.allCases { #expect(MacApproval(saved:mode.rawValue) == mode) }
    #expect(!MacApproval.ask.automatic(step("Other",.open,"Clock")))
  }
  @Test func navigation() {
    for mode in [MacApproval.assisted,.full] {
      #expect(mode.automatic(step("Other",.open,"Clock")))
      #expect(mode.automatic(step("Calendar",.press,"Today")))
      #expect(mode.automatic(step("Clock",.press,"Stopwatch")))
      #expect(mode.automatic(step("Maps",.press,"Zoom in")))
    }
  }
  @Test func changes() {
    for action in [step("Clock",.press,"Start"), step("Calculator",.press,"7"), step("Notes",.press,"New note"),
                   step("TextEdit",.type,"Empty text field"), step("Maps",.type,"Search")] {
      #expect(!MacApproval.ask.automatic(action))
      #expect(!MacApproval.assisted.automatic(action))
      #expect(MacApproval.full.automatic(action))
    }
  }
  @Test func alwaysReviewOrRefuse() {
    for action in [step("Other",.open,"Terminal"),step("Clock",.press,"Send"),step("Notes",.press,"Delete"),
                   step("Maps",.press,"Unknown"),step("Terminal",.type,"Search"),step("Notes",.press,"Share"),
                   step("Calendar",.press,"Today\n"),step("Calculator",.press,"New note")] {
      for mode in MacApproval.allCases { #expect(!mode.automatic(action)) }
    }
  }
}

extension MacPlanTests {
  @Test func cannotReopenClockAfterTheApprovedNavigation() throws {
    var plan = MacPlan(goal:"Open Clock and show the stopwatch.")
    let choices = [MacPlan.Choice(.open,"Clock")]
    guard case .perform(_,let step) = try plan.decide(response:reply(0),app:"Other",choices:choices)
    else { Issue.record("Expected Clock"); return }
    plan.record(step)
    #expect(throws:MacPlan.Issue.repeated) { try plan.decide(response:reply(0),app:"Other",choices:choices) }
  }

  @Test func navigationNeverStartsAClockOrChoosesADifferentTab() throws {
    let plan = MacPlan(goal:"Open Clock and show the stopwatch.")
    #expect(plan.clockTab == "Stopwatch")
    for title in ["Start","Lap","Alarms","Timers","Stop"] {
      #expect(throws:MacPlan.Issue.invalid) {
        try plan.decide(response:reply(0),app:"Clock",choices:[.init(.press,title)])
      }
    }
    #expect(MacPlan(goal:"Open Clock, then show World Clock").clockTab == "World Clock")
    #expect(MacPlan(goal:"Open Clock and select the Alarms tab").clockTab == "Alarms")
    #expect(MacPlan(goal:"Launch Clock and switch to Timers").clockTab == "Timers")
    #expect(MacPlan(goal:"Open Clock and start a timer").clockTab == nil)
  }
}

@Suite struct ClockNavigationTests {
  @Test func exactCommandIdentifiers() {
    #expect(ClockNavigation.allCases.map(\.command) == ["stopwatch","alarms","timers","world_clock"])
    for tab in ClockNavigation.allCases {
      #expect(MacPlan(goal:"Open Clock and show " + tab.rawValue).clockTab == tab.rawValue)
      #expect(tab.matchesRadio(description:tab.rawValue,title:nil))
      #expect(tab.matchesRadio(description:"",title:tab.rawValue))
    }
    #expect(!ClockNavigation.stopwatch.matchesRadio(description:"Start",title:"Stopwatch"))
    #expect(!ClockNavigation.stopwatch.matchesRadio(description:"View Digital Stopwatch",title:nil))
    #expect(ClockNavigation(rawValue:"Start") == nil)
  }
  @Test func onlyExplicitSelectionCounts() {
    for yes: Any in [true,1,"1","true"] { #expect(ClockNavigation.selected(yes) == true) }
    for no: Any in [false,0,"0","false"] { #expect(ClockNavigation.selected(no) == false) }
    #expect(ClockNavigation.selected(nil) == nil)
    #expect(ClockNavigation.selected("Stopwatch") == nil)
    #expect(ClockNavigation.selected(2) == nil)
  }
}

@Test func onlyOneClockContinuationAfterOpening() throws {
  for view in ClockNavigation.allCases {
    let tab = MacPlan.Choice(.press,view.rawValue)
    var plan = MacPlan(goal:"Open Clock and show " + view.rawValue)
    #expect(plan.approvedClockSelection(choices:[tab]) == nil)
    plan.record(.init(app:"Other",choice:.init(.open,"Clock"),text:nil))
    #expect(plan.approvedClockSelection(choices:[]) == nil)
    #expect(plan.approvedClockSelection(choices:[.init(.press,"Start")]) == nil)
    #expect(plan.approvedClockSelection(choices:[tab,tab]) == nil)
    #expect(plan.approvedClockSelection(choices:[.init(.type,view.rawValue)]) == nil)
    let press = try #require(plan.approvedClockSelection(choices:[tab]))
    #expect(press.choice == tab && press.app == "Clock" && press.text == nil)
    plan.record(press)
    #expect(plan.approvedClockSelection(choices:[tab]) == nil)
  }
}
