import Foundation
import Testing
@testable import MitraCore

@Suite struct WorkspaceSequenceTests {
  private let pair = "Open Brave and search for hotels in Mumbai, then open Dictionary and search for orbit"
  private let layout = ", then put them side by side"

  @Test(arguments:[
    "Open Brave and search for hotels in Mumbai, then open Dictionary and search for orbit, then put them side by side",
    "Cowork, search for hotels in Mumbai in Brave, then look up orbit in Dictionary and tile both.",
    "Please use Brave to find hotels in Mumbai then launch Dictionary and look up orbit and arrange them side-by-side",
    "Can you open Brave then search for hotels in Mumbai and open Dictionary then search for orbit then put both windows side by side?",
    "Open Brave and search for hotels in Mumbai. Then open Dictionary and search for orbit. Then tile them."
  ]) func parsesSearchPair(_ text:String) throws {
    let sequence = try #require(WorkspaceSequence(text))
    #expect(DesktopRequest(text) == .sequence(sequence))
    #expect(sequence.steps.map(\.app) == ["Brave","Dictionary"])
    #expect(sequence.steps.compactMap(\.query) == ["hotels in Mumbai","orbit"])
    #expect(sequence.tile)
  }

  @Test func preservesTerms() throws {
    let text = "Open Music and search for jazz and folk, then open Safari and search for Pune, India, then use Custom Studio to find C++, then open Dictionary and search for बारिश"
    let sequence = try #require(WorkspaceSequence(text))
    #expect(sequence.steps.map(\.app) == ["Music","Safari","Custom Studio","Dictionary"])
    #expect(sequence.steps.compactMap(\.query) == ["jazz and folk","Pune, India","C++","बारिश"])
    #expect(!sequence.tile)
  }

  @Test func unsupportedStepsNeverBecomeSearchText() {
    #expect(WorkspaceSequence(pair + ", then open Maps")?.steps.last?.action == .open)
    for suffix in [", then delete the first match", " and close Notes", " then send to Mail", ", then open Maps and book a ride", " then submit"] {
      #expect(WorkspaceSequence.isCompound(pair + suffix))
      #expect(WorkspaceSequence(pair + suffix) == nil)
      #expect(DesktopRequest(pair + suffix) == .invalidSequence)
    }
    #expect(WorkspaceSequence(pair + ", then open Safari and find travel" + layout) == nil)
    #expect(WorkspaceSequence(pair + ", then open Safari and find travel, then open Music and find jazz, then open Maps and search for Pune") == nil)
    #expect(WorkspaceSequence(pair + ", then open Brave Browser and find travel") == nil)
    #expect(WorkspaceSequence("Do not " + pair) == nil)
    #expect(WorkspaceSequence(pair + "\u{202E} hidden") == nil)
    #expect(WorkspaceSequence(pair + String(repeating:"a",count:500)) == nil)
    #expect(!WorkspaceSequence.isCompound("Open Dictionary and search for Mumbai, India"))
    #expect(!WorkspaceSequence.isCompound("Open Brave then search for trains and hotels"))
    #expect(!WorkspaceSequence.isCompound("Open Clock and Calculator side by side"))
  }

  @Test func boundedModelRequest() throws {
    let plan = try #require(WorkspaceSequence(pair + layout))
    let request = try plan.request(model:"invalid")
    #expect(request.url?.absoluteString == "https://api.sarvam.ai/v2/chat/completions")
    #expect(request.httpMethod == "POST")
    let data = try #require(request.httpBody)
    let root = try #require(JSONSerialization.jsonObject(with:data) as? [String:Any])
    #expect(root["model"] as? String == "sarvam-105b-conversations")
    let messages = try #require(root["messages"] as? [[String:String]])
    let input = try #require(messages.last?["content"])
    let user = try #require(JSONSerialization.jsonObject(with:Data(input.utf8)) as? [String:Any])
    #expect(Set(user.keys) == ["task","steps"])
    #expect(user["task"] as? String == pair + layout)
    #expect((user["steps"] as? [[String:Any]])?.count == 3)
  }

  @Test func requireCompleteVerifiedPlan() throws {
    func response(_ content:String, finish:String = "stop") throws -> Data {
      try JSONSerialization.data(withJSONObject:["choices":[["finish_reason":finish,"message":["content":content]]]])
    }
    let plan = try #require(WorkspaceSequence(pair + layout))
    #expect(try plan.validated(response(#"{"ids": [1, 2, 3]}"#)))
    #expect(try !plan.validated(response(#"{"ids":[1,2,3]}"#,finish:"length")))
    for invalid in [#"{"ids":[]}"#, #"{"ids":[1,2]}"#, #"{"ids":[1,2,2]}"#, #"{"ids":[2,1,3]}"#,
                    #"{"ids":[1,2,3,4]}"#, #"{"ids":[1,2,3],"app":"Terminal"}"#, #"{"ids":[],"ids":[1,2,3]}"#,
                    #"{"ids":[true,2,3]}"#, #"{"ids":["1",2,3]}"#, "ok"] {
      #expect(try !plan.validated(response(invalid)))
    }
    #expect(!plan.validated(Data(repeating:0,count:65537)))
    #expect(!plan.validated(Data()))
  }

  @Test(arguments:[
    "Search for rainfall in Pune in Brave, open Calculator, put them side by side, then focus for 20 minutes",
    "Open Brave and search for rainfall in Pune, then open Calculator, tile them and start a 20-minute focus timer",
    "Could you launch Brave to find rainfall in Pune then launch Calculator then arrange both windows side by side then start a focus timer for 20 minutes?"
  ]) func mixedWorkspace(_ text:String) throws {
    let plan = try #require(WorkspaceSequence(text))
    #expect(DesktopRequest(text) == .sequence(plan))
    #expect(plan.steps.map(\.action) == [.search("rainfall in Pune"), .open])
    #expect(plan.tile && plan.focusMinutes == 20)
    #expect(plan.count == 4)
    let body = try #require(plan.request(model:"default").httpBody)
    let root = try #require(JSONSerialization.jsonObject(with:body) as? [String:Any])
    let messages = try #require(root["messages"] as? [[String:String]])
    let content = try #require(messages.last?["content"])
    let input = try #require(JSONSerialization.jsonObject(with:Data(content.utf8)) as? [String:Any])
    let actions = try #require(input["steps"] as? [[String:Any]])
    #expect(actions.map { $0["id"] as? Int } == [1,2,3,4])
    #expect(actions.last?["minutes"] as? Int == 20)
  }

  @Test func navigationAndQueryReuse() throws {
    let text = "Open Activity Monitor and select Memory, then open Brave and search for virtual memory, then look up the same term in Dictionary"
    let plan = try #require(WorkspaceSequence(text))
    let named = try #require(NamedControl("Open Activity Monitor and select Memory"))
    #expect(plan.steps.map(\.action) == [.select(named),.search("virtual memory"),.search("virtual memory")])
    #expect(plan.steps.map(\.app) == ["Activity Monitor","Brave","Dictionary"])
    #expect(DesktopRequest(text) == .sequence(plan))
  }

  @Test func launchesBeforeThirdPartySearch() throws {
    let text = "Open IINA, open PDFgear, then open Brave and search for hiking trails near Pune"
    let plan = try #require(WorkspaceSequence(text))
    #expect(plan.steps.map { $0.app.lowercased() } == ["iina","pdfgear","brave"])
    #expect(plan.steps.map(\.action) == [.open,.open,.search("hiking trails near Pune")])
    #expect(!plan.tile && plan.focusMinutes == nil)
    #expect(DesktopRequest(text) == .sequence(plan))
    #expect(DesktopRequest(text + ", then book the first hotel") == .invalidSequence)
  }

  @Test func designReviewDemo() throws {
    let prompt = "Open Brave and search for accessible color palettes, then open Calculator, put both windows side by side and start a 20-minute focus timer"
    let voice = "Open Brave and search for accessible color palettes. Then open Calculator. Put both windows side by side and start a 20 minute focus timer."
    for line in [prompt, voice] {
      let plan = try #require(WorkspaceSequence(line))
      #expect(DesktopRequest(line) == .sequence(plan))
      #expect(plan.steps.map { $0.app.lowercased() } == ["brave","calculator"])
      #expect(plan.steps.map(\.action) == [.search("accessible color palettes"),.open])
      #expect(plan.count == 4 && plan.tile && plan.focusMinutes == 20)
      let body = try #require(plan.request(model:"default").httpBody)
      for _ in 0..<4 {
        #expect(try plan.request(model:"default").httpBody == body)
      }
    }
  }

  @Test(arguments:["it","that","the same","the same thing","the same term","the same query"])
  func repeatsOnlyThePreviousQuery(_ phrase:String) throws {
    let text = "Open Brave and search for बारिश, then look up \(phrase) in Dictionary"
    let plan = try #require(WorkspaceSequence(text))
    #expect(plan.steps.map(\.action) == [.search("बारिश"),.search("बारिश")])
    let interrupted = try #require(WorkspaceSequence("Open Brave and search for बारिश, open Maps, then look up \(phrase) in Dictionary"))
    #expect(interrupted.steps.map(\.action) == [.search("बारिश"),.open,.search("बारिश")])
    #expect(interrupted.steps.last?.app == "Dictionary")
    #expect(WorkspaceSequence("Open Maps, then look up \(phrase) in Dictionary") == nil)
  }

  @Test(arguments:[
    "Open Brave and search for it then open Notes",
    "Open Brave and search for Pune and email my results, then open Maps",
    "Open Activity Monitor and select Memory then open Brave and search for memory then upload the results",
    "Open Brave and search for Pune, then open Notes and write a report",
    "Open Brave and search for Pune, then open Calculator, then focus for 181 minutes",
    "Open Brave and search for Pune, then open Calculator, then focus for 0 minutes",
    "Open Brave and search for Pune, then open Calculator, then pay the bill",
    "Open Brave and search for Pune, then open Activity Monitor and select Quit",
    "Open Music and select Library, then open Music",
    "Open Calculator and then search for it using Brave",
    "Open Brave and search for Pune, then open Terminal",
    "Open Calculator, then open Brave and search for rates, then delete the first result"
  ]) func rejectPartialPlans(_ text:String) {
    #expect(WorkspaceSequence(text) == nil)
    #expect(DesktopRequest(text) == .invalidSequence)
  }
}

extension WorkspaceSequenceTests {
  @Test func verificationStates() throws {
    let plan = try #require(WorkspaceSequence(pair + layout))
    func verify(ids:String, extra:[String:Any] = [:], reason:String = "stop") throws -> WorkspaceSequence.Verification {
      var message = extra
      message["content"] = "{\"ids\":\(ids)}"
      let choice:[String:Any] = ["finish_reason":reason,"message":message]
      return try plan.verification(JSONSerialization.data(withJSONObject:["choices":[choice]]))
    }
    #expect(try verify(ids:"[1,2,3]",extra:["tool_calls":[]]) == .verified)
    #expect(try verify(ids:"[]") == .declined)
    #expect(try verify(ids:"[1,3,2]") == .mismatch)
    #expect(try verify(ids:"[1,2,3]",reason:"length") == .incomplete)
    #expect(try verify(ids:"[1,2,3]",extra:["tool_calls":[["name":"open"]]]) == .malformed)
    #expect(try verify(ids:"[1,2,3]",extra:["refusal":"declined"]) == .malformed)
    #expect(try verify(ids:"[1,2,3]",extra:["function_call":["name":"open"]]) == .malformed)
  }

  @Test func completionSummaryOmitsQueries() throws {
    let plan = try #require(WorkspaceSequence(pair + layout + " and start a 20-minute focus timer"))
    let history = plan.completion(for:["Brave Browser","Dictionary"])
    #expect(history == "Entered a search in Brave Browser. Entered a search in Dictionary. Arranged both windows. Started a focus timer for 20 minutes.")
    #expect(!history.contains("hotels") && !history.contains("orbit"))
  }
}

extension WorkspaceSequenceTests {
  @Test(arguments:["focus for 181 minutes","start a 0-minute focus timer","start a focus timer for 1200 minutes"])
  func correctsInvalidTimer(_ suffix:String) {
    let text = "Open IINA, open Brave and search for Pune, then " + suffix
    #expect(DesktopRequest(text) == .invalidSequence)
    #expect(WorkspaceSequence.correction(for:text) == "Choose a focus timer from 1 to 180 minutes.")
  }
}
