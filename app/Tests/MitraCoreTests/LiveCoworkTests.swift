import Foundation
import Testing
import MitraCore

/// Paid, opt-in regression check. Sends synthetic tasks only. No app launches or UI actions.
/// With SARVAM_API_KEY in the environment, run
/// MITRA_LIVE_COWORK=1 swift test --package-path app --filter LiveCoworkTests
@Suite(.enabled(if: ProcessInfo.processInfo.environment["MITRA_LIVE_COWORK"] == "1"))
struct LiveCoworkTests {
  private final class DirectOnly: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
      completionHandler(nil)
    }
  }

  @Test func compareRealPlans() async throws {
    let session = URLSession(configuration:.ephemeral, delegate:DirectOnly(), delegateQueue:nil)
    defer { session.invalidateAndCancel() }
    guard let key = ProcessInfo.processInfo.environment["SARVAM_API_KEY"], !key.isEmpty else {
      Issue.record("Live test needs SARVAM_API_KEY")
      return
    }
    var visual = VisualPlan(.fillSearch)
    let steps:[(VisualPlan.Observation,VisualPlan.Action)] = [
      (.unresolved,.inspectCloser), (.uniqueIcon,.press), (.populatedSearch,.replace)
    ]
    for (observation, expected) in steps {
      var request = try visual.request(observation)
      try #require(request.url?.absoluteString == "https://api.sarvam.ai/v2/chat/completions")
      request.setValue(key,forHTTPHeaderField:"api-subscription-key")
      let (data,response) = try await session.data(for:request)
      try #require((response as? HTTPURLResponse)?.statusCode == 200)
      try #require(visual.decide(observation,response:data) == expected)
      if expected == .press { visual.dispatched() }
    }
    let tasks = [
      "Cowork, search the web for Mumbai monsoon rainfall",
      "Open Dictionary and search for monsoon",
      "Open Field Lab and search for rainfall",
      "Open Sample Reader and select Library",
      "Open Sample Reader and select the Reading Queue tab",
      "Open Brave and search for monsoon in Mumbai, then open Dictionary and search for monsoon"
    ]
    let mismatches = [
      ("Open Dictionary and search for monsoon", "Search in Dictionary for “rainfall”"),
      ("Open Sample Reader and select Files", "Select Library in Sample Reader"),
      ("Open Dictionary and search for monsoon", "Search in Brave for “monsoon”")
    ]
    let model = "sarvam-105b-conversations"
    for (task, mismatch) in tasks.map({ ($0, nil as String?) }) + mismatches.map({ ($0.0, Optional($0.1)) }) {
      let parsed = try #require(DesktopRequest(task))
      var request: URLRequest
      let count: Int
      if case .sequence(let plan) = parsed {
        request = try plan.request(model:model)
        count = plan.count
      } else {
        let action = try #require(mismatch ?? parsed.reviewAction)
        request = try WorkspaceSequence.singleRequest(task:task, action:action, model:model)
        count = 1
      }
      try #require(request.url?.absoluteString == "https://api.sarvam.ai/v2/chat/completions")
      request.setValue(key, forHTTPHeaderField:"api-subscription-key")
      let (data, response) = try await session.data(for:request)
      try #require((response as? HTTPURLResponse)?.statusCode == 200)
      let verdict = WorkspaceSequence.verification(data,count:count)
      let expected: WorkspaceSequence.Verification = mismatch == nil ? .verified : .declined
      #expect(verdict == expected, "Task \(task), mismatch \(mismatch ?? "none")")
    }
  }
}
