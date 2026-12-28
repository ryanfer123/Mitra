import Foundation
import Observation
import MitraCore

@MainActor @Observable
final class MitraCloud {
  typealias Example = SharedExample
  private struct Session: Decodable {
    let access_token, refresh_token: String
    let expires_in: Int
  }
  private struct Preferences: Codable { let model, voice: String }
  private struct Reply: Decodable {
    let answer: String?  // Older gateways return one JSON object.
    let text: String?
    let done: Bool?
  }
  private enum Failure: LocalizedError {
    case message(String)
    var errorDescription: String? { if case let .message(text) = self { return text }; return nil }
  }
  // This is the project's public client identifier. Access is controlled by database policies.
  private static let project = "https://tnbtkvoxbhonpkqawvsy.supabase.co"
  private static let publishable = "sb_publishable_eHaNsuSe7za21Yx6959Rqg_pULWdLIj"
  private static let gateway = "https://mitra-mac-ryan.onrender.com"
  private final class DirectOnly: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask,
                    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                    completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
      completionHandler(nil)
    }
  }
  private let http: URLSession

  init(configuration: URLSessionConfiguration = .ephemeral) {
    http = URLSession(configuration: configuration, delegate: DirectOnly(), delegateQueue: nil)
  }
  private var session: Session?
  private var expires = Date.distantPast
  private var generation = UUID()
  private(set) var email = ""
  private(set) var examples: [Example] = []
  private(set) var busy = false
  private(set) var status = ""
  @ObservationIgnored var stopHosted: () -> Void = {}
  var hosted = false {
    didSet { if oldValue && !hosted { stopHosted() } }
  }
  var signedIn: Bool { session != nil }
  var useHosted: Bool { signedIn && hosted }
  @ObservationIgnored var compose: (String) -> Void = { _ in }

  private func request(_ path: String, method: String, body: [String:String]?,
                       bearer: String?, gateway: Bool) throws -> URLRequest {
    let origin = gateway ? Self.gateway : Self.project
    var req = URLRequest(url: URL(string: origin + path)!, timeoutInterval: gateway ? 95 : 25)
    req.httpMethod = method
    req.cachePolicy = .reloadIgnoringLocalCacheData
    if !gateway { req.setValue(Self.publishable, forHTTPHeaderField: "apikey") }
    if let bearer { req.setValue("Bearer " + bearer, forHTTPHeaderField: "Authorization") }
    if let body {
      req.httpBody = try JSONEncoder().encode(body)
      req.setValue("application/json", forHTTPHeaderField: "Content-Type")
    }
    if path.hasPrefix("/rest/") && method == "POST" {
      req.setValue("resolution=merge-duplicates,return=minimal", forHTTPHeaderField: "Prefer")
    }
    return req
  }

  private func send(_ path: String, method: String = "GET", body: [String:String]? = nil,
                    bearer: String? = nil, gateway: Bool = false) async throws -> Data {
    let req = try request(path, method: method, body: body, bearer: bearer, gateway: gateway)
    let (data, response) = try await http.data(for: req)
    try validate(response, path: path, gateway: gateway, data: data)
    return data
  }

  private func validate(_ response: URLResponse, path: String, gateway: Bool, data: Data = Data()) throws {
    try Task.checkCancellation()
    let code = (response as? HTTPURLResponse)?.statusCode ?? 0
    if path.hasPrefix("/auth/"), [400, 422, 429].contains(code) {
      let fields = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
      throw Failure.message(EmailConfirmation.message(code: fields?["error_code"] as? String, status: code))
    }
    switch code {
    case 200...299: return
    case 401: throw Failure.message("Sign in again to continue.")
    case 403: throw Failure.message("Hosted answers require approval from the project owner.")
    case 429: throw Failure.message(gateway ? "Daily allowance reached. It resets at midnight UTC." : "Too many requests. Try again later.")
    case 503 where gateway: throw Failure.message("Hosted service unavailable. Local tools still work.")
    default: throw Failure.message("Couldn’t complete the request. Try again later.")
    }
  }

  func perform(_ action: @escaping @MainActor () async throws -> String) {
    guard !busy else { return }
    busy = true
    status = ""
    Task {
      defer { busy = false }
      do { status = try await action() }
      catch { status = error.localizedDescription }
    }
  }

  private func set(_ value: Session) {
    session = value
    expires = Date().addingTimeInterval(Double(value.expires_in) - 60)
  }

  func resendConfirmation(_ email: String) async throws -> String {
    let address = email.trimmingCharacters(in: .whitespacesAndNewlines)
    guard EmailConfirmation.validAddress(address) else { throw Failure.message("Enter a valid email address.") }
    _ = try await send(EmailConfirmation.path(resend: true), method: "POST", body: ["type":"signup", "email":address])
    return "If confirmation is pending, open the newest email and then sign in."
  }

  func clearStatus() { if !busy { status = "" } }

  func signIn(_ email: String, password: String, register: Bool) async throws -> String {
    let address = email.trimmingCharacters(in: .whitespacesAndNewlines)
    guard EmailConfirmation.validAddress(address) else { throw Failure.message("Enter a valid email address.") }
    let data = try await send(register ? EmailConfirmation.path(resend: false) : "/auth/v1/token?grant_type=password",
                              method: "POST", body: ["email": address, "password": password])
    if register, (try? JSONDecoder().decode(Session.self, from: data)) == nil {
      return "Check your email to confirm your account, then sign in here."
    }
    set(try JSONDecoder().decode(Session.self, from: data))
    self.email = address
    return "Signed in for this app session."
  }

  private var refreshTask: Task<Session,Error>?
  private func token() async throws -> String {
    guard let session else { throw Failure.message("Sign in first.") }
    if Date() < expires { return session.access_token }
    let id = generation
    if refreshTask == nil {
      refreshTask = Task {
        let data = try await send("/auth/v1/token?grant_type=refresh_token", method: "POST",
                                  body: ["refresh_token":session.refresh_token])
        return try JSONDecoder().decode(Session.self, from: data)
      }
    }
    defer { if id == generation { refreshTask = nil } }
    guard let next = try await refreshTask?.value, id == generation else { throw CancellationError() }
    set(next)
    return next.access_token
  }

  func signOut() async -> String {
    let old = session
    generation = UUID()
    refreshTask?.cancel()
    refreshTask = nil
    session = nil
    hosted = false
    email = ""
    if let old { _ = try? await send("/auth/v1/logout?scope=local", method:"POST", bearer: old.access_token) }
    return "Signed out on this Mac."
  }

  func save(_ store: SettingsStore) async throws -> String {
    let body = ["model":store.model, "voice":store.voiceId]
    _ = try await send("/rest/v1/preferences?on_conflict=user_id", method:"POST", body:body, bearer:token())
    return "Model and voice saved."
  }
  func restore(_ store: SettingsStore) async throws -> String {
    let data = try await send("/rest/v1/preferences?select=model,voice&limit=1", bearer:token())
    guard let pref = try JSONDecoder().decode([Preferences].self, from:data).first else { return "No settings saved yet." }
    guard ModelChoice.all.contains(where:{$0.id == pref.model}), VoiceChoice.all.contains(where:{$0.id == pref.voice})
      else { return "These settings require a different version of Mitra." }
    store.model = pref.model
    store.voiceId = pref.voice
    return "Model and voice restored on this Mac."
  }
  func loadExamples() async throws -> String {
    let data = try await send("/v1/examples", gateway:true)
    examples = try SharedExample.library(data)
    return examples.isEmpty ? "No examples published yet." : ""
  }
  func ask(_ question: String, onSentence: (String) -> Void) async throws -> String {
    guard useHosted else { throw CancellationError() }
    guard question.utf16.count <= 2000 else { throw Failure.message("Shorten your question to 2,000 characters.") }
    let id = generation
    func checkSession() throws {
      try Task.checkCancellation()
      guard id == generation && useHosted else { throw Failure.message("Hosted answers are off.") }
    }
    let bearer = try await token()
    try checkSession()
    var req = try request("/v1/ask", method:"POST", body:["question":question], bearer:bearer, gateway:true)
    req.setValue("application/x-ndjson", forHTTPHeaderField:"Accept")
    // One POST reserves one allowance. Never retry a partial response.
    let (bytes, response) = try await http.bytes(for: req)
    defer { bytes.task.cancel() }
    try checkSession()
    try validate(response, path: "/v1/ask", gateway: true)
    let streaming = response.mimeType == "application/x-ndjson"
    let incomplete = Failure.message("The hosted reply was interrupted. Try again.")
    var answer = ""
    for try await line in bytes.lines {
      try checkSession()
      guard line.utf8.count <= 131072,
            let part = try? JSONDecoder().decode(Reply.self, from: Data(line.utf8)) else { throw incomplete }
      if streaming && part.done == true && !answer.isEmpty { return answer.trimmingCharacters(in: .whitespacesAndNewlines) }
      guard let text = streaming ? part.text : part.answer,
            !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
            answer.utf16.count + text.utf16.count <= 16384 else { throw incomplete }
      answer += text
      onSentence(text)
      if !streaming { return answer }
    }
    throw incomplete
  }
}
