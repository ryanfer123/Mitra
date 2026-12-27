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
    #expect(sequence.steps.map(\.query) == ["hotels in Mumbai","orbit"])
    #expect(sequence.tile)
  }

  @Test func preservesTerms() throws {
    let text = "Open Music and search for jazz and folk, then open Safari and search for Pune, India, then use Custom Studio to find C++, then open Dictionary and search for बारिश"
    let sequence = try #require(WorkspaceSequence(text))
    #expect(sequence.steps.map(\.app) == ["Music","Safari","Custom Studio","Dictionary"])
    #expect(sequence.steps.map(\.query) == ["jazz and folk","Pune, India","C++","बारिश"])
    #expect(!sequence.tile)
  }

  @Test func unsupportedStepsNeverBecomeSearchText() {
    for suffix in [", then delete the first match", " and close Notes", " then send to Mail", ", then open Maps", " then submit"] {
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
}
