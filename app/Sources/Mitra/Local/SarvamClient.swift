import Foundation
import MitraCore

/// Only first-party requests can carry the account header. Storage URLs are
/// handled separately, without credentials. Never follow a redirect with a key.
@MainActor enum SarvamClient {
  static let connect = "Connect Sarvam in Settings → Accounts to use Mitra."
  enum Failure: Error { case account, credits, busy, response }

  static func message(_ error:Error) -> String {
    switch error {
    case Failure.account: "Check your Sarvam key and workspace access in Accounts."
    case Failure.credits: "Check your Sarvam credit balance."
    case Failure.busy: "Sarvam is busy. Try again shortly."
    default: "Couldn’t verify the response from Sarvam. Try again."
    }
  }

  static func send(_ request:URLRequest, using settings:SettingsStore) async throws -> Data {
    guard let key = settings.sarvamKey, let url = request.url,
          let header = SarvamService.header(for:url) else { throw Failure.account }
    var authorized = request
    authorized.setValue(header == "Authorization" ? "Bearer " + key : key,forHTTPHeaderField:header)
    let config = URLSessionConfiguration.ephemeral
    config.httpCookieStorage = nil
    config.urlCache = nil
    config.timeoutIntervalForResource = 35
    let client = URLSession(configuration:config)
    defer { client.invalidateAndCancel() }
    try Task.checkCancellation()
    let (data,response) = try await client.data(for:authorized,delegate:NoMitraRedirect())
    try Task.checkCancellation()
    guard settings.sarvamKey == key else { throw Failure.account }
    switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
    case 200...299: return data
    case 401,403: throw Failure.account
    case 402: throw Failure.credits
    case 429, 500...599: throw Failure.busy
    default: throw Failure.response
    }
  }
}
