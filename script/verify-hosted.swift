// Local-only checks compiled with the actual app settings and networking code.
// No real sign-in, Keychain access, microphone, or provider requests.
import Foundation
import MitraCore

private final class Fixture: URLProtocol, @unchecked Sendable {
  static let firstSentence = DispatchSemaphore(value: 0)
  override class func canInit(with request: URLRequest) -> Bool { true }
  override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
  override func stopLoading() {}

  override func startLoading() {
    func headers(_ content: String, status: Int = 200) {
      let response = HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: "HTTP/1.1",
                                     headerFields: ["Content-Type": content])!
      client!.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
    }
    func write(_ line: String) {
      client!.urlProtocol(self, didLoad: Data((line + "\n").utf8))
    }
    switch request.url!.path {
    case "/auth/v1/token":
      headers("application/json")
      write(#"{"access_token":"fixture","refresh_token":"unused","expires_in":3600}"#)
    case "/v1/ask":
      precondition(request.value(forHTTPHeaderField:"Authorization") == "Bearer fixture")
      precondition(request.value(forHTTPHeaderField:"Accept") == "application/x-ndjson")
      precondition(request.value(forHTTPHeaderField:"apikey") == nil)
      let mode = request.value(forHTTPHeaderField:"X-Test-Mode")
      if mode == "legacy" {
        headers("application/json")
        write(#"{"answer":"Legacy answer."}"#)
      } else if mode == "limit" {
        headers("application/json", status: 429)
        write(#"{"error":"access_denied"}"#)
      } else {
        headers("application/x-ndjson")
        write(#"{"text":"First sentence. "}"#)
        if mode == "stream" {
          // Wait until Swift has delivered the speech callback before finishing.
          DispatchQueue.global().async {
            precondition(Self.firstSentence.wait(timeout: .now() + 5) == .success)
            self.client?.urlProtocol(self, didLoad: Data("{\"text\":\"दूसरा वाक्य।\"}\n{\"done\":true}\n".utf8))
            self.client?.urlProtocolDidFinishLoading(self)
          }
          return
        }
        if mode == "off" { write(#"{"text":"Never speak this."}"#); write(#"{"done":true}"#) }
      }
    default: preconditionFailure("Unexpected request")
    }
    client!.urlProtocolDidFinishLoading(self)
  }
}

@main struct VerifyHosted {
  @MainActor static func main() async throws {
    let defaults = UserDefaults(suiteName: "app.mitra.fixture." + UUID().uuidString)!
    let settings = SettingsStore(defaults: defaults)
    let checker = KeyChecker(settings: settings)
    precondition(settings.loadingAccounts && !settings.needsSetup)
    precondition(!settings.setKey(nil, for: .sarvam))
    let release = DispatchSemaphore(value: 0)
    let (started, ready) = AsyncStream.makeStream(of: Void.self)
    var updates = 0
    settings.onChanged = { updates += 1 }
    let restore = Task {
      await settings.restoreAccounts {
        precondition(!Thread.isMainThread)
        ready.finish()
        precondition(release.wait(timeout: .now() + 10) == .success)
        return ApiKeys(sarvam: "fixture")
      }
    }
    for await _ in started { }
    for mode in ["stream", "legacy", "limit", "broken", "off"] {
      let config = URLSessionConfiguration.ephemeral
      config.protocolClasses = [Fixture.self]
      config.httpAdditionalHeaders = ["X-Test-Mode":mode]
      let cloud = MitraCloud(configuration: config)
      _ = try await cloud.signIn("fixture@example.com", password: "fixture", register: false)
      cloud.hosted = true
      var spoken = [String]()
      do {
        let reply = try await cloud.ask("Test") { sentence in
          spoken.append(sentence)
          if mode == "stream" { Fixture.firstSentence.signal() }
          if mode == "off" { cloud.hosted = false }
        }
        precondition(mode == "legacy" || mode == "stream")
        precondition(reply == (mode == "legacy" ? "Legacy answer." : "First sentence. दूसरा वाक्य।"))
        precondition(spoken.joined() == reply)
      } catch {
        if mode == "limit" {
          precondition(spoken.isEmpty && error.localizedDescription.contains("allowance"))
        } else {
          precondition((mode == "broken" || mode == "off") && spoken == ["First sentence. "])
        }
      }
      print("Passed", mode)
    }
    precondition(settings.loadingAccounts && updates == 0)
    release.signal()
    await restore.value
    checker.noteWhatIsMissing()
    precondition(updates == 1 && !settings.loadingAccounts && !settings.needsSetup)
    precondition(checker.results[.sarvam] == nil && checker.results[.openai] == .missing)
    print("Hosted answers worked during a blocked account lookup. Direct settings restored once.")
  }
}
