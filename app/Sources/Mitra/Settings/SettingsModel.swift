// Everything the Settings window looks at, in one place: the choices, how each key is doing, what
// macOS allows, and which pane is open. AppController makes it, so it can pass on the helper's answers.

import AppKit
import MitraCore
import Observation

enum SettingsPane: String, CaseIterable, Identifiable {
  case general, dashboard, cowork, integrations, voice, cards, permissions, screen, memory, accounts, cloud

  // Keep the original keyboard shortcuts when adding panes to the sidebar.
  var shortcut: Character {
    switch self {
    case .general: "1"
    case .dashboard: "9"
    case .cowork: "0"
    case .integrations: "i"
    case .voice: "2"
    case .screen: "3"
    case .memory: "4"
    case .accounts: "5"
    case .cloud: "6"
    case .cards: "7"
    case .permissions: "8"
    }
  }

  var id: Self { self }
  var title: String { rawValue.capitalized }
  var symbol: String {
    switch self {
    case .general: "gearshape"
    case .dashboard: "menubar.rectangle"
    case .cowork: "waveform.and.mic"
    case .integrations: "square.grid.2x2"
    case .voice: "speaker.wave.2"
    case .screen: "display"
    case .memory: "book"
    case .accounts: "person.crop.circle"
    case .cloud: "cloud"
    case .cards: "rectangle.on.rectangle"
    case .permissions: "hand.raised"
    }
  }
}

@MainActor @Observable
final class SettingsModel {
  let store: SettingsStore
  let cloud = MitraCloud()
  let keys: KeyChecker
  let preview = VoicePreview()
  let permissions = Permissions()
  @ObservationIgnored var openTour: () -> Void = {}
  @ObservationIgnored var disconnectGmail: () -> Void = {}

  var pane = SettingsPane.general
  var voiceSearch = ""
  /// The key whose box is open. Only one at a time.
  var editing: KeyService?
  /// The user came here to get started, so the status card stays on the Accounts pane until they leave
  /// it, even after the last key works.
  private(set) var isSettingUp = false

  private(set) var factCount = 0
  private(set) var gmailConnected = false

  init(store: SettingsStore) {
    self.store = store
    keys = KeyChecker(settings: store)
  }

  var chosenModel: ModelChoice { ModelChoice.with(id: store.model) }
  var voice: VoiceChoice { VoiceChoice.with(id: store.voiceId) }

  /// The keys Mitra can't talk without: hearing and speaking, and the chosen model.
  var neededKeys: [KeyService] { chosenModel.service == .sarvam ? [.sarvam] : [.sarvam, chosenModel.service] }
  var optionalKeys: [KeyService] { KeyService.allCases.filter { !neededKeys.contains($0) } }

  var nextStep: SetupStep {
    .next(
      modelService: chosenModel.service, keys: keys.results, microphone: permissions.microphone,
      accessibility: permissions.accessibility)
  }

  /// Something about the needed keys waits for the user: a dot in the sidebar.
  var accountsNeedAttention: Bool {
    neededKeys.contains { keys.results[$0] == .missing || keys.results[$0] == .refused }
  }

  func isMissing(_ service: KeyService) -> Bool { keys.results[service] == .missing }

  @ObservationIgnored private var isOpen = false
  @ObservationIgnored private var gmailCheck: Task<Void, Never>?

  func accountsRestored() {
    if isOpen { opened() } else { keys.noteWhatIsMissing() }
  }

  /// The window is about to show. Every key is checked again, which is free.
  func opened() {
    isOpen = true
    refresh()
    guard !store.loadingAccounts else { return }
    keys.checkAll()
    if store.needsSetup && !cloud.signedIn && [.general, .screen, .memory, .accounts].contains(pane) { startSetup() }
  }

  func closed() {
    isOpen = false
    gmailCheck?.cancel()
    voiceSearch = ""
    preview.stop()
    editing = nil
    isSettingUp = false
  }

  /// Things that change outside this window.
  func refresh() {
    permissions.refresh()
    guard !isSample else { return }
    factCount = MemoryFiles.factCount()
    guard !store.loadingAccounts else { return }
    gmailCheck?.cancel()
    gmailCheck = Task { [weak self] in
      let connected = await Task.detached { KeychainStore.hasGmail }.value
      if !Task.isCancelled { self?.gmailConnected = connected }
    }
  }

  /// Opens the Accounts pane at this service's box.
  func addKey(_ service: KeyService) {
    if pane != .accounts { left(pane) }
    pane = .accounts
    editing = service
  }

  private func startSetup() {
    isSettingUp = true
    pane = .accounts
    editing = neededKeys.first(where: isMissing)
  }

  func left(_ pane: SettingsPane) {
    if pane == .voice { preview.stop(); voiceSearch = "" }
    if pane == .accounts {
      editing = nil
      isSettingUp = false
    }
  }

  /// A key was just accepted. While getting started, the next missing one opens by itself.
  func keyAccepted(_ service: KeyService) {
    editing = isSettingUp ? neededKeys.first(where: isMissing) : nil
  }

  func signOutOfGmail() {
    gmailCheck?.cancel()
    disconnectGmail()
    gmailConnected = false
  }

  // ---- only for the snapshot pictures ----

  @ObservationIgnored private var isSample = false
  @ObservationIgnored var snapshotRegistration = false

  func showForSnapshot(
    pane: SettingsPane, factCount: Int = 14, gmail: Bool = true, settingUp: Bool = false, editing: KeyService? = nil
  ) {
    isSample = true
    (self.pane, self.factCount, gmailConnected) = (pane, factCount, gmail)
    (isSettingUp, self.editing) = (settingUp, editing)
  }
}
