// What the user has chosen in Settings, and where it is kept: API keys in the Keychain, the rest in
// the app's preferences. Everything is saved the moment it changes, so the window needs no Save button.
//
// The window itself is in SettingsView.swift, with one file for each pane.

import MitraCore
import Foundation

/// The models offered in Settings. Keep in step with helper/src/models/catalog.ts.
struct ModelChoice: Identifiable {
  let id: String
  let label: String
  /// Whose key it needs.
  let service: KeyService
  /// The company offers a fast mode for it: the same answers sooner, at twice the price.
  var hasFast = true

  static let all = [
    ModelChoice(id: "sarvam-105b-conversations", label: "Sarvam 105B Conversations", service: .sarvam, hasFast: false),
    ModelChoice(id: "sarvam-105b", label: "Sarvam 105B", service: .sarvam, hasFast: false),
    ModelChoice(id: "gemma4", label: "Gemma 4 31B", service: .sarvam, hasFast: false),
    ModelChoice(id: "gpt-6-luna", label: "GPT-6 Luna", service: .openai),
    ModelChoice(id: "gpt-6.2-sol", label: "GPT-6.2 Sol", service: .openai),
    ModelChoice(id: "gpt-6.3-astra", label: "GPT-6.3 Astra", service: .openai),
    ModelChoice(id: "claude-sonnet-5-5", label: "Claude Sonnet 5.5", service: .anthropic, hasFast: false),
    ModelChoice(id: "claude-opus-5-5", label: "Claude Opus 5.5", service: .anthropic),
    ModelChoice(id: "claude-fable-5-2", label: "Claude Fable 5.2", service: .anthropic),
  ]

  /// The helper answers with the default model for an ID it doesn't know, so Settings shows that too.
  static func with(id: String) -> ModelChoice { all.first { $0.id == id } ?? all[0] }

  var note: String {
    if id == "gemma4" { return "Sarvam Token Factory. Text and tools only." }
    return service == .sarvam ? "English, Hindi and Hinglish. Text and tools only." : "Supports screen snapshots."
  }
}

/// The voices offered in Settings. The helper tells from the id which service speaks it: see
/// helper/src/speech/voices.ts. The first one is the default, the same as DEFAULT_VOICE there.
struct VoiceChoice: Identifiable {
  enum Group: String, CaseIterable {
    case narration = "Expressive narration"
    case ishita = "Ishita"
    case hinglish = "Ishita, English and Hindi"
    case others = "Other voices"
  }

  let id: String
  let name: String
  /// The way of speaking, for a person with several.
  var style: String?
  let group: Group
  var note: String?
  var service = KeyService.sarvam

  /// The whole name, for when the voice stands on its own.
  var fullName: String {
    let styled = style.map { "\(name), \($0.lowercased())" } ?? name
    return group == .hinglish ? "\(styled), English and Hindi" : styled
  }

  // Optional provider identifiers live on the participant's Mac, outside the bundle.
  static let narrationModel: String? = {
    let url = URL.applicationSupportDirectory.appending(path: "Mitra/narration-model")
    guard let data = try? Data(contentsOf: url), data.count < 100,
      let value = String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
      value.range(of: #"^[A-Za-z0-9:_-]{1,80}$"#, options: .regularExpression) != nil else { return nil }
    return value
  }()

  static let all = [
    // Sarvam has many voices named Ishita. A plain "ishita" belongs to the older v3 model; the ones
    // with a style in the name (ishita_en_social) belong to the newer v4 model. The "enhi" ones mix
    // English with Hindi words. Every one is listed so the right one can be picked by ear.
    VoiceChoice(id: "ishita", name: "Ishita", style: "Original", group: .ishita),
    VoiceChoice(id: "ishita_en_social", name: "Ishita", style: "Social", group: .ishita),
    VoiceChoice(id: "ishita_en_stories", name: "Ishita", style: "Stories", group: .ishita),
    VoiceChoice(id: "ishita_en_customer", name: "Ishita", style: "Customer care", group: .ishita),
    VoiceChoice(id: "ishita_en_medical", name: "Ishita", style: "Medical", group: .ishita),
    VoiceChoice(id: "ishita_en_numbers", name: "Ishita", style: "Numbers", group: .ishita),
    VoiceChoice(id: "ishita_enhi_companion", name: "Ishita", style: "Companion", group: .hinglish),
    VoiceChoice(id: "ishita_enhi_customer", name: "Ishita", style: "Customer care", group: .hinglish),
    VoiceChoice(id: "ishita_enhi_customer_expressive", name: "Ishita", style: "Expressive", group: .hinglish),
    VoiceChoice(id: "amelia_en_conversational", name: "Amelia", group: .others),
    VoiceChoice(id: "sophia_en_conversational", name: "Sophia", group: .others),
    VoiceChoice(id: "dev_en_conversational", name: "Dev", group: .others),
    // American English, but it starts speaking later and needs a Fish Audio key.
    VoiceChoice(
      id: "536d3a5e000945adb7038665781a4aca", name: "Ethan", group: .others,
      note: "American English, from Fish Audio. Starts a little later.", service: .fish),
  ] + (narrationModel == nil ? [] : [
    VoiceChoice(id: "narration", name: "Mitra", style: "Expressive", group: .narration,
                note: "Requires access to Sarvam’s latest TTS model.")
  ])

  static func with(id: String) -> VoiceChoice { all.first { $0.id == id } ?? all[0] }
}

/// An app whose windows never appear in a snapshot. The bundle ID is the app's unique name for macOS.
struct BlockedApp: Codable, Identifiable, Hashable, Sendable {
  let id: String
  let name: String

  /// Password apps that start on the list. The user can remove any of them.
  static let defaults = [
    BlockedApp(id: "com.apple.Passwords", name: "Passwords"),
    BlockedApp(id: "com.apple.keychainaccess", name: "Keychain Access"),
    BlockedApp(id: "com.1password.1password", name: "1Password"),
    BlockedApp(id: "com.bitwarden.desktop", name: "Bitwarden"),
  ]
}

@MainActor @Observable
final class SettingsStore {
  @ObservationIgnored private let defaults: UserDefaults
  /// Keys given for the snapshot pictures stay out of the Keychain.
  @ObservationIgnored private let isSample: Bool
  /// Something the helper has to know has changed: a key, the model, its speed, the voice, the city
  /// or learning.
  @ObservationIgnored var onChanged: () -> Void = {}

  private(set) var keys: ApiKeys
  private(set) var loadingAccounts: Bool

  /// A Keychain prompt can stay open indefinitely. Only direct accounts
  /// depend on it. The launcher, local tools and Supabase remain usable.
  func restoreAccounts(using load: @escaping @Sendable () -> ApiKeys = KeychainStore.load) async {
    guard loadingAccounts else { return }
    let saved = await Task.detached(priority: .userInitiated, operation: load).value
    guard !Task.isCancelled, loadingAccounts else { return }
    keys = saved
    loadingAccounts = false
    onChanged()
  }

  @ObservationIgnored var onDictationChanged: () -> Void = {}
  var shortcutUnavailable = false
  var dictateAtCursor: Bool {
    didSet {
      guard !isSample, oldValue != dictateAtCursor else { return }
      defaults.set(dictateAtCursor, forKey: "MitraDictateAtCursor")
      onDictationChanged()
    }
  }

  @ObservationIgnored var onMacApprovalChanged: () -> Void = {}
  // Local-only consent. Never inherit a chat provider's image-sharing preference.
  var coworkWindowRecognition: Bool {
    didSet {
      guard !isSample, oldValue != coworkWindowRecognition else { return }
      defaults.set(coworkWindowRecognition, forKey:"MitraCoworkWindowRecognition")
      onMacApprovalChanged()
    }
  }
  var macApproval: MacApproval {
    didSet {
      guard !isSample, oldValue != macApproval else { return }
      defaults.set(macApproval.rawValue, forKey:"MitraMacApproval")
      onMacApprovalChanged()
    }
  }
  var showCodingApps: Bool {
    didSet {
      if !isSample && oldValue != showCodingApps { defaults.set(showCodingApps, forKey:"MitraShowCodingApps") }
    }
  }
  var cardToolbar: CardToolbarLayout {
    didSet { if !isSample && oldValue != cardToolbar { cardToolbar.save(to: defaults) } }
  }
  var autoHideToolbar: Bool {
    didSet { if !isSample && oldValue != autoHideToolbar { CardToolbarLayout.setAutoHide(autoHideToolbar, in: defaults) } }
  }

  var model: String {
    didSet { save(model, as: "model", if: model != oldValue) }
  }
  /// Fast mode for spoken answers. Off until the user picks Fast, because it costs twice as much.
  var fast: Bool {
    didSet { save(fast, as: "fast", if: fast != oldValue) }
  }
  /// Saved as "voice". The old "voiceId" setting held Fish Audio ids from before Sarvam became the
  /// voice, so it is left alone: everyone starts with the new default. An unknown id does too.
  var voiceId: String {
    didSet { save(voiceId, as: "voice", if: voiceId != oldValue) }
  }
  /// Where the user lives, for the weather. Empty when not set. Tidy it with cleanCity first.
  var city: String {
    didSet { save(city, as: "city", if: city != oldValue) }
  }
  /// Whether Mitra learns about the user on its own after conversations. On until turned off.
  var learnsAboutMe: Bool {
    didSet { save(learnsAboutMe, as: "learnsAboutMe", if: learnsAboutMe != oldValue) }
  }

  /// Whether Mitra may take snapshots of the screen. On until the user turns it off.
  var canShareScreen: Bool { sharesScreen && ModelChoice.with(id: model).service != .sarvam }
  var sharesScreen: Bool {
    didSet { defaults.set(sharesScreen, forKey: "sharesScreen") }
  }
  /// Apps left out of snapshots. Kept as JSON; if nothing valid is saved, the default list is used.
  var blockedApps: [BlockedApp] {
    didSet { defaults.set(try? JSONEncoder().encode(blockedApps), forKey: "blockedApps") }
  }

  /// sampleKeys: only for the snapshot pictures (Snapshots.swift), with preferences of their own.
  init(defaults: UserDefaults = .standard, sampleKeys: ApiKeys? = nil) {
    self.defaults = defaults
    dictateAtCursor = defaults.bool(forKey: "MitraDictateAtCursor")
    coworkWindowRecognition = sampleKeys == nil && defaults.bool(forKey:"MitraCoworkWindowRecognition")
    macApproval = sampleKeys == nil ? MacApproval(saved:defaults.string(forKey:"MitraMacApproval")) : .ask
    showCodingApps = defaults.bool(forKey: "MitraShowCodingApps")
    cardToolbar = CardToolbarLayout.read(from: defaults)
    autoHideToolbar = CardToolbarLayout.shouldHide(in: defaults)
    isSample = sampleKeys != nil
    keys = sampleKeys ?? ApiKeys()
    loadingAccounts = sampleKeys == nil
    model = ModelChoice.with(id: defaults.string(forKey: "model") ?? "").id
    fast = defaults.bool(forKey: "fast")
    voiceId = VoiceChoice.with(id: defaults.string(forKey: "voice") ?? "").id
    city = cleanCity(defaults.string(forKey: "city") ?? "")
    learnsAboutMe = defaults.object(forKey: "learnsAboutMe") as? Bool ?? true
    sharesScreen = defaults.object(forKey: "sharesScreen") as? Bool ?? true
    blockedApps =
      defaults.data(forKey: "blockedApps").flatMap { try? JSONDecoder().decode([BlockedApp].self, from: $0) }
      ?? BlockedApp.defaults
  }

  private func save(_ value: Any, as name: String, if changed: Bool) {
    guard changed else { return }
    defaults.set(value, forKey: name)
    onChanged()
  }

  /// Keeps a key in the Keychain, or takes it out with nil. Returns false if macOS refused.
  func setKey(_ key: String?, for service: KeyService) -> Bool {
    guard !loadingAccounts else { return false }
    var new = keys
    new[service] = key
    guard new != keys else { return true }
    guard isSample || KeychainStore.save(new) else { return false }
    keys = new
    onChanged()
    return true
  }

  /// The bundle IDs to hand to `ScreenCapturer`.
  var blockedIDs: Set<String> { Set(blockedApps.map(\.id)) }

  /// Adds apps to the list. An app already there (same ID, ignoring case) is skipped.
  func block(_ apps: [BlockedApp]) {
    for app in apps where !blockedApps.contains(where: { $0.id.caseInsensitiveCompare(app.id) == .orderedSame }) {
      blockedApps.append(app)
    }
  }

  func unblock(_ app: BlockedApp) {
    blockedApps.removeAll { $0.id == app.id }
  }

  /// The development .env file, written into the app's Info.plist by scripts/make-app.sh.
  static var envFile: String? {
    guard let path = Bundle.main.object(forInfoDictionaryKey: "MitraEnvFile") as? String,
      FileManager.default.fileExists(atPath: path)
    else { return nil }
    return path
  }

  /// True on a first run with no keys anywhere.
  var needsSetup: Bool { !loadingAccounts && keys == ApiKeys() && Self.envFile == nil }
}
