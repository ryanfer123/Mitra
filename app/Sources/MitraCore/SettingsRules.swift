// Small rules behind the Settings window: which keys there are, what a pasted key looks like once it
// is tidied, and the one thing the user should do next to get Mitra working.
//
// Where it fits: Settings/SettingsModel.swift gathers the facts and asks these rules. They have no
// windows and no network, so every one of them is tested in SettingsRulesTests.

import Foundation

/// A service that needs a key. The names are the ones the helper uses (ApiKeys in protocol.ts).
public enum KeyService: String, Codable, CaseIterable, Sendable {
  case sarvam, openai, anthropic, brave, fish
}

/// What the helper found out about a key (helper/src/settings/keyCheck.ts).
public enum KeyResult: String, Codable, Sendable {
  case works
  /// The service answered, and doesn't know this key.
  case refused
  /// No clear answer, such as when there is no internet.
  case unsure
  /// There is no key, in Settings or in the .env file.
  case missing
}

extension ApiKeys {
  public subscript(service: KeyService) -> String? {
    get {
      switch service {
      case .sarvam: sarvam
      case .openai: openai
      case .anthropic: anthropic
      case .brave: brave
      case .fish: fish
      }
    }
    set {
      switch service {
      case .sarvam: sarvam = newValue
      case .openai: openai = newValue
      case .anthropic: anthropic = newValue
      case .brave: brave = newValue
      case .fish: fish = newValue
      }
    }
  }
}

/// A key as it was pasted, without the spaces, line breaks and quotes that often come along. Nil if
/// nothing is left.
public func cleanKey(_ text: String) -> String? {
  let extra = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: "\"'“”‘’"))
  let key = text.trimmingCharacters(in: extra)
  return key.isEmpty ? nil : key
}

/// The last four characters, so a user with several keys can tell which one is here. Nil for a key
/// so short that four characters would give away much of it.
public func keyEnding(_ key: String) -> String? {
  key.count >= 16 ? String(key.suffix(4)) : nil
}

/// A whole key arrived at once, so it was pasted, not typed. Settings then checks it right away.
/// Only what is new counts, because a key can be pasted over another one of the same length.
public func looksPasted(from old: String, to new: String) -> Bool {
  let start = new.commonPrefix(with: old).count
  let rest = new.dropFirst(start)
  let end = zip(rest.reversed(), old.dropFirst(start).reversed()).prefix { $0 == $1 }.count
  return rest.count - end >= 16
}

/// The one thing to do next. Settings shows it at the top, and nothing else asks for attention.
public enum SetupStep: Hashable, Sendable {
  case addKey(KeyService)
  /// The service doesn't accept the key that is saved.
  case fixKey(KeyService)
  case allowMicrophone
  /// macOS lets Mitra notice the talk keys in other apps only with Accessibility on.
  case allowAccessibility
  case ready

  /// Hearing and speaking first, then thinking, then what macOS has to allow.
  public static func next(
    modelService: KeyService, keys: [KeyService: KeyResult], microphone: Bool, accessibility: Bool
  ) -> SetupStep {
    for service in [.sarvam, modelService] {
      switch keys[service] {
      case .missing: return .addKey(service)
      case .refused: return .fixKey(service)
      case .works, .unsure, nil: continue
      }
    }
    if !microphone { return .allowMicrophone }
    return accessibility ? .ready : .allowAccessibility
  }
}
