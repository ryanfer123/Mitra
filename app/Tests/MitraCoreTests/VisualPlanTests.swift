import Foundation
import Testing
@testable import MitraCore

struct VisualPlanTests {
  func envelope(_ action:String, extra:Bool = false) throws -> Data {
    var item = ["action":action]
    if extra { item["x"] = "200" }
    let content = String(decoding:try JSONSerialization.data(withJSONObject:item),as:UTF8.self)
    return try JSONSerialization.data(withJSONObject:["choices":[["finish_reason":"stop","message":["content":content]]]])
  }

  @Test func replanAfterRedraw() throws {
    var plan = VisualPlan(.fillSearch)
    #expect(try plan.decide(.uniqueLabel,response:envelope("press")) == .press)
    #expect(try plan.decide(.layoutChanged,response:envelope("wait")) == .wait)
    #expect(try plan.decide(.uniqueIcon,response:envelope("press")) == .press)
    plan.dispatched()
    #expect(plan.choices(.uniqueIcon).isEmpty)
    #expect(try plan.decide(.populatedSearch,response:envelope("replace")) == .replace)
    #expect(plan.choices(.emptySearch).isEmpty)
  }

  @Test func boundedAndScoped() throws {
    var plan = VisualPlan(.selectControl)
    #expect(throws:MacPlan.Issue.invalid) { try plan.decide(.unresolved,response:envelope("press")) }
    #expect(throws:MacPlan.Issue.invalid) { try plan.decide(.uniqueIcon,response:envelope("press",extra:true)) }
    #expect(plan.choices(.populatedSearch).isEmpty)
    #expect(try plan.decide(.unresolved,response:envelope("inspectCloser")) == .inspectCloser)
    #expect(!plan.choices(.unresolved).contains(.inspectCloser))
    #expect(try plan.decide(.unresolved,response:envelope("wait")) == .wait)
    #expect(plan.choices(.unresolved).isEmpty)
    #expect(try plan.decide(.uniqueIcon,response:envelope("stop")) == .stop)
    #expect(plan.choices(.uniqueIcon).isEmpty)
  }

  @Test func verifiedSearchSurvivesSilenceButNotStop() throws {
    for (state,action) in [(VisualPlan.Observation.emptySearch,"fill"),(.populatedSearch,"replace")] {
      var silent = VisualPlan(.fillSearch)
      let unanswered = silent.permits(state,response:nil)
      #expect(unanswered)
      var approved = VisualPlan(.fillSearch)
      let filled = try approved.permits(state,response:envelope(action))
      #expect(filled)
      // The single approval is spent. It can't authorize a second entry.
      let repeated = approved.permits(state,response:nil)
      #expect(!repeated)
      for reply in [try envelope("stop"),try envelope("press"),try envelope(action,extra:true),Data("{}".utf8)] {
        var plan = VisualPlan(.fillSearch)
        let refused = plan.permits(state,response:reply)
        let retried = plan.permits(state,response:nil)
        #expect(!refused && !retried)
      }
    }
  }

  @Test func silenceNeverAuthorizesAPress() {
    for state in [VisualPlan.Observation.unresolved,.layoutChanged,.uniqueIcon,.uniqueLabel] {
      var plan = VisualPlan(.fillSearch)
      let allowed = plan.permits(state,response:nil)
      #expect(!allowed)
    }
    var control = VisualPlan(.selectControl)
    let typed = control.permits(.emptySearch,response:nil)
    #expect(!typed)
  }

  @Test func verifiedSearchOutlivesPlanningLimit() throws {
    var plan = VisualPlan(.fillSearch)
    for (state,action) in [(VisualPlan.Observation.uniqueIcon,"press"),(.layoutChanged,"wait"),(.uniqueIcon,"press"),
                           (.layoutChanged,"wait"),(.uniqueIcon,"press")] {
      _ = try plan.decide(state,response:envelope(action))
    }
    #expect(plan.choices(.uniqueIcon).isEmpty)
    #expect(plan.choices(.emptySearch) == [.fill,.stop])
    var silent = plan
    let continued = silent.permits(.emptySearch,response:nil)
    #expect(continued)
    let stopped = try plan.permits(.emptySearch,response:envelope("stop"))
    #expect(!stopped)
    #expect(plan.choices(.emptySearch).isEmpty)
  }

  @Test func sarvamOnly() throws {
    let plan = VisualPlan(.fillSearch)
    let request = try plan.request(.emptySearch)
    #expect(request.url?.absoluteString == "https://api.sarvam.ai/v2/chat/completions")
    let body = try #require(JSONSerialization.jsonObject(with:request.httpBody!) as? [String:Any])
    #expect(body["model"] as? String == "sarvam-105b-conversations")
    #expect(plan.choices(.emptySearch) == [.fill,.stop])
  }
}
