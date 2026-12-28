// Knows how each API key is doing, for the marks in Settings, and saves a new one only once its
// service has had a look at it.
//
//   pasted key ──▶ helper asks the service ──▶ works, or no answer ──▶ saved in the Keychain
//                                          └─▶ refused             ──▶ not saved, the old key stays
//
// The check is free: helper/src/settings/keyCheck.ts says how.

import MitraCore
import Foundation
import Observation

@MainActor @Observable
final class KeyChecker {
  /// The newest answer for each service. Nothing yet: not asked, or still waiting for the first answer.
  private(set) var results: [KeyService: KeyResult] = [:]
  private(set) var checking: Set<KeyService> = []

  /// Sends a message to the helper. False if the helper isn't running.
  @ObservationIgnored var send: (AppMessage) -> Bool = { _ in false }
  @ObservationIgnored private let settings: SettingsStore
  @ObservationIgnored private var waiting: [String: CheckedContinuation<KeyResult, Never>] = [:]

  init(settings: SettingsStore) {
    self.settings = settings
    noteWhatIsMissing()
  }

  /// Settings opened: look at every key again, because one may have been switched off meanwhile.
  func checkAll() {
    noteWhatIsMissing()
    for service in KeyService.allCases where results[service] != .missing { check(service) }
  }

  /// Checks a new key and saves it. Returns what the service said about it.
  func submit(_ key: String, for service: KeyService) async -> KeyResult {
    let result = await ask(service, key: key)
    guard result == .works || result == .unsure else { return result }
    guard settings.setKey(key, for: service) else { return .missing }
    results[service] = result
    checking.remove(service)  // an older look at the old key no longer matters
    return result
  }

  /// Takes the key out of the Keychain. One in the .env file then counts again.
  func remove(_ service: KeyService) -> Bool {
    guard settings.setKey(nil, for: service) else { return false }
    results[service] = nil
    if SettingsStore.envFile == nil { results[service] = .missing } else { check(service) }
    return true
  }

  /// The key comes from the .env file, not from Settings.
  func isFromEnvFile(_ service: KeyService) -> Bool {
    settings.keys[service] == nil && results[service].map { $0 != .missing } ?? false
  }

  func received(id: String, result: KeyResult) {
    waiting.removeValue(forKey: id)?.resume(returning: result)
  }

  /// Without a .env file there is no need to ask: a key that isn't in the Keychain isn't anywhere.
  func noteWhatIsMissing() {
    guard !settings.loadingAccounts, SettingsStore.envFile == nil else { return }
    for service in KeyService.allCases where settings.keys[service] == nil { results[service] = .missing }
  }

  private func check(_ service: KeyService) {
    guard checking.insert(service).inserted else { return }
    let key = settings.keys[service]
    Task {
      let result = await ask(service, key: nil)
      checking.remove(service)
      // The user may have changed the key while its service was thinking.
      if settings.keys[service] == key { results[service] = result }
    }
  }

  private func ask(_ service: KeyService, key: String?) async -> KeyResult {
    let id = UUID().uuidString
    return await withCheckedContinuation { answer in
      waiting[id] = answer
      guard send(.keyCheck(id: id, service: service, key: key)) else { return received(id: id, result: .unsure) }
      // The helper gives a service 8 seconds. If the helper itself stops, nobody would ever answer.
      Task {
        try? await Task.sleep(for: .seconds(11))
        received(id: id, result: .unsure)
      }
    }
  }

  /// Only for the snapshot pictures.
  func showForSnapshot(_ results: [KeyService: KeyResult]) { self.results = results }
}
