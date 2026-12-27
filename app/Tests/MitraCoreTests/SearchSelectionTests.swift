import Foundation
import Testing
@testable import MitraCore

@Suite struct SearchSelectionTests {
  private func reply(_ content:String, reason:String = "stop", copies:Int = 1) throws -> Data {
    let choice: [String:Any] = ["finish_reason":reason,"message":["content":content]]
    return try JSONSerialization.data(withJSONObject:["choices":Array(repeating:choice,count:copies)])
  }

  @Test func sendsGeometryOnly() throws {
    let options: [SearchSelection.Option] = [.init(sameParent:false,sameRow:true,distance:45),
                                             .init(sameParent:true,sameRow:true,distance:12)]
    let request = try SearchSelection.request(options:options,model:"unknown")
    #expect(request.url?.absoluteString == "https://api.sarvam.ai/v2/chat/completions")
    let data = try #require(request.httpBody)
    let root = try #require(JSONSerialization.jsonObject(with:data) as? [String:Any])
    #expect(root["model"] as? String == "sarvam-105b-conversations")
    let messages = try #require(root["messages"] as? [[String:String]])
    let input = try #require(messages.last?["content"])
    let rows = try #require(JSONSerialization.jsonObject(with:Data(input.utf8)) as? [[String:Any]])
    #expect(rows.count == 2)
    #expect(rows.allSatisfy { Set($0.keys) == ["sameParent","sameRow","distance"] })
    #expect(rows.last?["distance"] as? Int == 12)
    #expect(throws: MacPlan.Issue.invalid) { try SearchSelection.request(options:[],model:"gemma4") }
  }

  @Test func onlyExactInRangeIndices() throws {
    #expect(try SearchSelection.selected(reply(#"{"index":0}"#),count:2) == 0)
    #expect(try SearchSelection.selected(reply(" \n{ \"index\": 1 }\n"),count:2) == 1)
    for bad in [#"{"index":-1}"#, #"{"index":2}"#, #"{"index":true}"#, #"{"index":1.0}"#,
                #"{"index":"1"}"#, #"{"index":01}"#, #"{"index":0,"index":1}"#, #"{"index":0,"text":"x"}"#] {
      #expect(try SearchSelection.selected(reply(bad),count:2) == nil)
    }
    let valid = #"{"index":1}"#
    #expect(try SearchSelection.selected(reply(valid,reason:"length"),count:2) == nil)
    #expect(try SearchSelection.selected(reply(valid,copies:2),count:2) == nil)
    #expect(try SearchSelection.selected(reply(valid),count:0) == nil)
    #expect(SearchSelection.selected(Data(repeating:0,count:65537),count:2) == nil)
  }
}
