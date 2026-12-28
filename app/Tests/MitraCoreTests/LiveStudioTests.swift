import Foundation
import MitraCore
import Testing
import AVFoundation

/// Paid integration checks, using only synthetic speech. MITRA_LIVE_DUB=1 also creates
/// a persistent dubbing job. No microphone or user files are accessed.
@Suite(.enabled(if: ProcessInfo.processInfo.environment["MITRA_LIVE_STUDIO"] == "1"))
struct LiveStudioTests {
  private final class DirectOnly: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
      completionHandler(nil)
    }
  }

  private enum Failure: Error { case network, http(Int), timedOut, jobFailed }
  private func send(_ request:URLRequest, storage:Bool = false) async throws -> Data {
    var req = request
    if !storage {
      let url = try #require(req.url)
      let header = try #require(SarvamService.header(for:url))
      guard let key = ProcessInfo.processInfo.environment["SARVAM_API_KEY"], !key.isEmpty else {
        throw Failure.http(401)
      }
      req.setValue(key,forHTTPHeaderField:header)
    }
    let session = URLSession(configuration:.ephemeral,delegate:DirectOnly(),delegateQueue:nil)
    defer { session.invalidateAndCancel() }
    let (data,response): (Data,URLResponse)
    do { (data,response) = try await session.data(for:req) }
    catch { throw Failure.network } // Do not log storage URLs
    let code = (response as? HTTPURLResponse)?.statusCode ?? 0
    guard (200...299).contains(code) else { throw Failure.http(code) }
    return data
  }

  @Test func brief() async throws {
    let req = try SarvamWorkspace.draftBrief("Prepare a one page guide for visiting Mumbai in July.")
    let brief = try SarvamWorkspace.brief(await send(req))
    #expect(brief.localizedCaseInsensitiveContains("Mumbai"))
  }

  @Test func studio() async throws {
    let script = "The library opens at nine each morning. Please bring your reading list and return the books before the end of the week."
    let voice = try Studio.voiceover(script,speaker:"ishita",language:"en-IN")
    let audio = try Studio.audio(await send(voice))
    let player = try AVAudioPlayer(data:audio)
    let transcription = try Studio.transcription(audio,format:"wav",duration:player.duration)
    let words = try Studio.transcript(await send(transcription))
    try #require(words.localizedCaseInsensitiveContains("library"))
    guard ProcessInfo.processInfo.environment["MITRA_LIVE_DUB"] == "1" else { return }
    typealias Workspace = SarvamWorkspace
    let target = try Workspace.decode(Workspace.Upload.self,from:await send(Workspace.create(language:"hi-IN")))
    var put = try Workspace.upload(target,mime:"audio/wav")
    put.httpBody = audio
    _ = try await send(put,storage:true)
    _ = try await send(Workspace.job(target.job_id,.start))
    for _ in 0..<36 {
      try await Task.sleep(for:.seconds(5))
      let job = try Workspace.decode(Workspace.Progress.self,from:await send(Workspace.job(target.job_id,.progress)))
      try #require(job.job_id == target.job_id)
      switch job.status {
      case "queued","in_progress","not_started": continue
      case "completed","partial_failure":
        let files = try Workspace.decode(Workspace.Exports.self,from:await send(Workspace.job(target.job_id,.exports)))
        if let url = files.ready(for:"hi-IN") {
          let result = try await send(URLRequest(url:url),storage:true)
          let dubbed = try AVAudioPlayer(data:result)
          #expect(dubbed.duration > 1)
          return
        }
        if files.exports.contains(where: { $0.status == "failed" }) { throw Failure.jobFailed }
      default: throw Failure.jobFailed
      }
    }
    throw Failure.timedOut
  }
}
