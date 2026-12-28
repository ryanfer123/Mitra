import Foundation
import Testing
@testable import MitraCore

@Suite struct SarvamWorkspaceTests {
  @Test func voiceSession() throws {
    let request = try AgentConversation.session(org:"org",workspace:"work",app:"app",version:3)
    let url = try #require(request.url)
    #expect(SarvamService.header(for:url) == "X-API-Key")
    #expect(url.absoluteString.hasSuffix("/apps/app/url?interaction_type=call&version=3"))
    let response = #"{"url":"wss://apps.sarvam.ai/session?sig=mock","reference_id":"r"}"#
    let socket = try AgentConversation.socket(Data(response.utf8))
    #expect(socket.query()?.contains("output_sample_rate=16000") == true)
    #expect(SarvamService.header(for:socket) == nil)
    for bad in ["ws://apps.sarvam.ai","wss://apps.sarvam.ai.example.com","wss://someone@apps.sarvam.ai"] {
      let data = Data(response.replacingOccurrences(of:"wss://apps.sarvam.ai",with:bad).utf8)
      #expect(throws:MacPlan.Issue.self) { try AgentConversation.socket(data) }
    }
    let pcm = Data([1,2,3,4])
    let audio = try AgentConversation.Outbound.audio(pcm).json()
    let decoded = try JSONDecoder().decode(AgentConversation.Event.self,from:Data(audio.utf8))
    #expect(decoded.type == "client.media.audio_chunk" && decoded.audio_base64 == pcm)
  }

  @Test func managedAgent() throws {
    let request = try SarvamWorkspace.searchSetup(.create)
    #expect(SarvamService.header(for:try #require(request.url)) == "Authorization")
    #expect(request.value(forHTTPHeaderField:"X-Panja-Origin") == "managed_agents")
    let data = try #require(request.httpBody)
    let body = try #require(JSONSerialization.jsonObject(with:data) as? [String:Any])
    let settings = try #require(body["settings"] as? [String:Any])
    let tools = try #require(settings["builtin_tools"] as? [String:Bool])
    #expect(tools.filter(\.value).map(\.key) == ["web_search"])
    #expect(try SarvamWorkspace.searchSetup(.deploy("a-1")).url?.path == "/v2/agents/a-1/deploy")
    #expect(throws:MacPlan.Issue.self) { try SarvamWorkspace.searchSetup(.version("a/../../")) }
  }

  @Test func deploymentPage() throws {
    let r = try SarvamWorkspace.agents(org:"one",workspace:"two",offset:20)
    #expect(r.url?.absoluteString == "https://apps.sarvam.ai/api/app-authoring/v1/orgs/one/workspaces/two/deployments?limit=20&offset=20")
    #expect(SarvamService.header(for:try #require(r.url)) == "X-API-Key")
    let page = try JSONDecoder().decode(SarvamWorkspace.Page.self,from:Data(#"{"items":[{"deployment_id":"id","name":"Reception","status":"active"}],"total":21}"#.utf8))
    #expect(page.items.first?.id == "id" && page.total == 21)
    for bad in ["","..","foo/bar","one?foo","two#three","%2f","x@y"] {
      #expect(throws:MacPlan.Issue.self) { try SarvamWorkspace.agents(org:bad,workspace:"ok") }
      #expect(throws:MacPlan.Issue.self) { try SarvamWorkspace.job(bad,.start) }
    }
  }

  @Test func dubbing() throws {
    let r = try SarvamWorkspace.create(language:"hi-IN")
    let data = try #require(r.httpBody)
    let body = try #require(JSONSerialization.jsonObject(with:data) as? [String:Any])
    #expect(body["voice_cloning"] as? Bool == false && body["target_langs"] as? [String] == ["hi-IN"])
    #expect(SarvamService.header(for:try #require(r.url)) == "api-subscription-key")
    #expect(throws:MacPlan.Issue.self) { try SarvamWorkspace.create(language:"bogus") }
    let mock = #"{"status":"success","data":{"job_id":"job-1","upload_url":"https://account.blob.core.windows.net/input?sig=mock","voice_cloning":false}}"#
    func upload(_ json:String) throws -> URLRequest {
      try SarvamWorkspace.upload(SarvamWorkspace.decode(SarvamWorkspace.Upload.self,from:Data(json.utf8)),mime:"audio/wav")
    }
    let put = try upload(mock)
    #expect(put.httpMethod == "PUT" && put.value(forHTTPHeaderField:"x-ms-blob-type") == "BlockBlob")
    #expect(SarvamService.header(for:try #require(put.url)) == nil)
    #expect(throws:MacPlan.Issue.self) { try upload(mock.replacingOccurrences(of:"false",with:"true")) }
    #expect(throws:MacPlan.Issue.self) { try upload(mock.replacingOccurrences(of:"windows.net",with:"windows.net.example.org")) }
    let s3 = mock.replacingOccurrences(of:"account.blob.core.windows.net",with:"saas-prod-studio-app.s3.amazonaws.com")
    let signed = try upload(s3)
    #expect(signed.value(forHTTPHeaderField:"x-ms-blob-type") == nil)
    #expect(SarvamService.header(for:try #require(signed.url)) == nil)
    #expect(throws:MacPlan.Issue.self) { try upload(s3.replacingOccurrences(of:"saas-prod-studio-app",with:"other")) }
    #expect(try SarvamWorkspace.job("job-1",.start).httpMethod == "POST")
    #expect(try SarvamWorkspace.job("job-1",.progress).url?.path == "/dubbing/jobs/job-1/live-status")
    let exports = try SarvamWorkspace.decode(SarvamWorkspace.Exports.self,from:Data(#"{"status":"success","data":{"exports":[{"export_type":"audio","target_language":"hi-IN","status":"completed","is_stale":true,"download_url":"https://cdn.sarvam.ai/old"},{"export_type":"audio","target_language":"hi-IN","status":"completed","is_stale":false,"download_url":"https://cdn.sarvam.ai/new"}]}}"#.utf8))
    #expect(exports.ready(for:"hi-IN")?.path == "/new")
    #expect(exports.ready(for:"en-IN") == nil)
  }

  @Test func limitedHeadersAndSpeech() throws {
    for bad in ["https://api.sarvam.ai.example.org","http://api.sarvam.ai","https://apps.sarvam.ai/login","https://a@api.sarvam.ai","https://api.sarvam.ai:8080"] {
      #expect(SarvamService.header(for:try #require(URL(string:bad))) == nil)
    }
    let r = try SarvamService.speech("नमस्ते",speaker:"ishita",language:nil)
    let data = try #require(r.httpBody)
    let body = try JSONDecoder().decode([String:String].self,from:data)
    #expect(body["language_code"] == "hi-IN" && body["model"] == "bulbul:v3")
  }

  @Test func nativeRouting() throws {
    for line in ["Scan documents","Cowork, scan a PDF","Read a document"] {
      #expect(DesktopRequest(line) == .document)
    }
    #expect(DesktopRequest("Search the web for monsoon in Mumbai") == .searchApp("Default browser","monsoon in Mumbai"))
    #expect(DesktopRequest("Cowork, search online for C++") == .searchApp("Default browser","C++"))
    #expect(AppIntent.search("search the web for javascript:alert(1)") == nil)
    let request = try #require(NamedControl("Open Music and click Search"))
    #expect(request.evidence(title:"🔎",description:"",linkedLabel:"",help:"Show search field (⌘F)") == .named)
    #expect(request.evidence(title:"",description:"",linkedLabel:"",help:"",actionDescription:"Open Search") == .named)
    #expect(request.evidence(title:"🔎",description:"",linkedLabel:"",help:"Delete") == .conflict)
    #expect(request.evidence(title:"Search",description:"",linkedLabel:"Share",help:"") == .conflict)
  }

  @Test func replacementRequiresReview() throws {
    let choices = [MacPlan.Choice(.type,"Existing search")]
    let response = Data(#"{"choices":[{"finish_reason":"stop","message":{"content":"{\"index\":0,\"text\":\"Mumbai\"}"}}]}"#.utf8)
    let plan = MacPlan(goal:"Search Maps for Mumbai")
    guard case .perform(_,let step) = try plan.decide(response:response,app:"Maps",choices:choices)
      else { Issue.record("Expected a reviewed search"); return }
    #expect(!MacApproval.full.automatic(step))
    for goal in ["Open Mumbai","Search for Pune"] {
      #expect(throws:MacPlan.Issue.self) { try MacPlan(goal:goal).decide(response:response,app:"Maps",choices:choices) }
    }
  }
}
