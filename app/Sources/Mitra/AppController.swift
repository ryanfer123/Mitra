// The middle of the app. Everything that happens becomes a TurnEvent, TurnMachine decides what to
// do about it, and this file carries out the answer. It makes no decisions of its own.
//
//   keys, microphone, screen, helper, speaker ── TurnEvent ──▶ TurnMachine
//   microphone, screen, helper, speaker, notch, drawing panel ◀── TurnEffect ──┘

import AppKit
import CoreGraphics
import MitraCore
import Foundation
import Observation

@MainActor @Observable
final class AppController {
  /// The notch watches these four.
  private(set) var state: AgentState = .idle
  /// The state as the notch draws it. The same, except that a long pause in the middle of an answer
  /// looks like thinking, because voice bars that move with no voice look broken.
  private(set) var shownState: AgentState = .idle
  private(set) var message: String?
  private(set) var micLevel: Float = 0
  /// The robot that waits for the user, if any. The notch glows for it while Mitra is idle.
  private(set) var waitingRobot: JobView?
  /// Robots at work right now. While Mitra itself is quiet, the island shows them.
  private(set) var busyRobots: [JobView] = []
  /// Something is drawn on the screen (widgets or pen marks), so the Clear pill can wipe it.
  private(set) var canClear = false
  /// The walkthrough step circled now, for "Step 2 · Stop" under the notch. Nil when none is on.
  private(set) var walk: WalkStep?

  /// What hangs from the notch as a card: the home, a question, a robot (Robots/DockPanel.swift).
  private(set) var stage: NotchStage = .hidden

  /// Called when the keys go down, so the notch can move to the display in use.
  @ObservationIgnored var onTurnStarted: () -> Void = {}
  /// The gear in the notch's home.
  @ObservationIgnored var onSettings: () -> Void = {}

  @ObservationIgnored private let settings: SettingsStore
  /// What the Settings window looks at. It lives here because its key checks and voice samples go
  /// through the helper.
  @ObservationIgnored let settingsModel: SettingsModel
  @ObservationIgnored private var machine = TurnMachine(makeId: { UUID().uuidString })
  @ObservationIgnored private let hotkey = HotkeyMonitor()
  @ObservationIgnored private let mic = MicRecorder()
  let focusTimer = FocusTimer()
  @ObservationIgnored private let documentReader = DocumentReader()
  @ObservationIgnored private let draft = NotchDictation()
  @ObservationIgnored private var workspacePair: WorkspacePair?
  @ObservationIgnored private var appLaunch: Task<Void,Never>?
  @ObservationIgnored private let macTask = MacTask()
  private(set) var operatingMac = false
  private(set) var dictating = false
  @ObservationIgnored private let timing = TurnTiming()
  @ObservationIgnored private let voice = VoicePlayer()
  @ObservationIgnored private let screen: ScreenWatcher
  @ObservationIgnored private let panel = DrawingPanel()
  /// Mitra's pen over the whole display: circles, lines, notes and the spotlight.
  @ObservationIgnored private let canvas = CanvasPanel()
  @ObservationIgnored private let video = VideoPanel()
  /// Live cards such as a GitHub build, under the menu bar.
  @ObservationIgnored private let live = WidgetPanel()
  /// All three kinds of widgets above as one list, for the AI.
  @ObservationIgnored private let desk: WidgetDesk
  /// Background robots, in the dock that opens from the notch.
  @ObservationIgnored private let dock = DockPanel()
  @ObservationIgnored private var robots = JobList()
  /// Mitra's own question, until the user replies or closes it.
  @ObservationIgnored private var question: OpenQuestion?
  /// Robots whose question shows in full. The ✕ takes one out: then only "Nova needs you" stays.
  @ObservationIgnored private var askingRobots: Set<String> = []
  /// Robots that just started or finished, each shown for a few seconds, one after another.
  @ObservationIgnored private var moments: [JobView] = []
  @ObservationIgnored private var momentClock: Task<Void, Never>?
  @ObservationIgnored private let helper: HelperProcess
  @ObservationIgnored private var helperReady = false
  @ObservationIgnored private var accountLoad: Task<Void, Never>?

  private var startingVoice: Bool {
    settings.loadingAccounts || (!helperReady && !settings.needsSetup)
  }
  @ObservationIgnored private let places = PlaceFinder()
  /// Typing and controlling apps, when the helper asks. ActionPolicy decides what needs a click.
  @ObservationIgnored private let actions = ActionRunner()
  /// Card number → link for the whole run. Cards of an earlier answer can still be on the panel while
  /// a new question is asked, so this is never cleared when a turn starts.
  @ObservationIgnored private var links = LinkBook()
  /// Listens to each answer, and keeps the ones in 3D so they can be saved as clips from the home.
  @ObservationIgnored private var recorder = TakeRecorder()
  @ObservationIgnored private let clips = ClipLibrary()

  /// Watches what the user does while a walkthrough step is circled.
  @ObservationIgnored private let walker = WalkWatcher()
  /// The display the walkthrough's circles are on, for its pictures.
  @ObservationIgnored private var walkScreen: NSScreen?
  /// Finding the button for the circle, while the screen is being read.
  @ObservationIgnored private var circling: Task<Void, Never>?
  /// The last thing the user did was click the circle, so the next page may still be loading.
  @ObservationIgnored private var walkClicked = false
  /// The circled words weren't on the screen and the helper was asked to look again. Only once in a row.
  @ObservationIgnored private var walkLookedAgain = false
  /// The pen marks on screen are the walkthrough's, so ending it may clear them.
  @ObservationIgnored private var walkOwnsMarks = false

  @ObservationIgnored private var events: [TurnEvent] = []
  @ObservationIgnored private var working = false
  @ObservationIgnored private var lastWords: Task<Void, Never>?
  @ObservationIgnored private var hideMessage: Task<Void, Never>?

  init(settings: SettingsStore, helper: HelperProcess = HelperProcess()) {
    self.helper = helper
    self.settings = settings
    settingsModel = SettingsModel(store: settings)
    screen = ScreenWatcher(settings: settings)
    desk = WidgetDesk(drawing: panel, video: video, live: live)
  }

  @ObservationIgnored private let captions = TurnCaptions()
  private var localActivity: AgentState = .idle
  var islandState: AgentState {
    if stage == .home { return .idle }
    return state == .idle ? localActivity : shownState
  }

  func launcherReady(since launch: ContinuousClock.Instant) {
    timing.launcherReady(since: launch)
  }

  func connect(_ commands: LocalCommands, openLauncher: Bool) {
    commands.cloud = settingsModel.cloud
    settingsModel.cloud.compose = { [weak commands] prompt in
      commands?.query = prompt
      commands?.show()
    }
    commands.indicate = { [weak self] activity in
      guard let self else { return }
      if activity != .idle { self.onTurnStarted() }
      self.localActivity = activity
    }
    commands.meter = { [weak self] value in
      guard let self, self.state == .idle else { return }
      self.micLevel = value
    }
    commands.onVoiceGuide = { [weak self] in self?.showVoiceGuide() }
    actions.hiddenApps = { [weak self] in self?.settings.blockedIDs ?? [] }
    commands.screenExclusions = { [weak self] in self?.settings.blockedIDs ?? [] }
    commands.onLocalScreen = { [weak self] request in
      self?.handle(.escape)
      self?.readLocally(request)
    }
    commands.onWindowRead = { [weak self] in
      self?.handle(.escape)
      self?.readLocally(.explain, chooseWindow: true)
    }
    commands.useCloud = { [weak self] in self?.sarvamReady == true }
    commands.sarvamSettings = settings
    commands.answers.onCloud = { [weak self] in
      self?.settingsModel.pane = .cloud
      self?.dock.actions.openSettings()
    }
    commands.answers.onSettings = { [weak self] in
      self?.settingsModel.pane = .accounts
      self?.dock.actions.openSettings()
    }
    commands.startingVoice = startingVoice
    commands.holdAvailable = hotkey.isMonitoring
    settings.onMacApprovalChanged = { [weak self] in
      guard let self, macTask.active else { return }
      macTask.cancel()
      show("Mac task stopped because permissions changed.")
    }
    macTask.startFocus = { [weak self] minutes in
      guard let self, focusTimer.session == .idle || focusTimer.session == .finished else { return false }
      focusTimer.apply(.focus(minutes))
      return true
    }
    macTask.changed = { [weak self] in
      guard let self else { return }
      dock.model.macTask = actions.review ?? macTask.presentation
      operatingMac = macTask.active
      refreshStage()
      runMoments()
    }
    commands.focusTimer = focusTimer
    commands.desktopRequest = { [weak self] in self?.desktopRequest($0,transcript:$1) }
    commands.start(in: dock, openLauncher: openLauncher)
    dock.observeCodingApps(settings)
    focusTimer.changed = { [weak self] in
      guard let self else { return }
      dock.updateFocus(focusTimer.session)
      refreshStage()
      runMoments()
    }
    focusTimer.restore()
    dock.updateFocus(focusTimer.session)
    draft.allowed = { [weak self] in
      guard let self else { return false }
      return settings.dictateAtCursor && !frontAppIsHidden && settings.sarvamKey != nil
    }
    draft.changed = { [weak self] in
      guard let self else { return }
      dock.model.dictation = draft.presentation
      dictating = draft.active
      refreshStage()
    }
    commands.onDictation = { [weak self] pressed in
      guard let self else { return }
      if !pressed { draft.finish(using: settings); return }
      guard !operatingMac, settings.dictateAtCursor, training() == nil, !draft.active, state == .idle,
        localActivity == .idle, walk == nil, !actions.hasCard, dock.model.local?.busy != true,
        stage == .hidden || stage == .home else { return }
      dock.closeHome()
      draft.begin()
    }
    settings.onDictationChanged = { [weak self] in self?.updateDictationShortcut() }
    updateDictationShortcut()
  }

  func start() {
    captions.onReply = { [weak self] in self?.timing.mark("reply_caption") }
    captions.stop = { [weak self] in
      self?.lastWords?.cancel()
      self?.handle(.escape)
    }
    hotkey.onAction = { [weak self] in self?.hotkeyAction($0) }
    hotkey.onEscape = { [weak self] in
      guard let self else { return }
      self.appLaunch?.cancel()
      if self.macTask.active { self.macTask.cancel(); return }
      if self.draft.active { self.draft.cancel(); return }
      // Esc is watched in every app, so it only means "stop" while Mitra is plainly doing something
      // the user can see: listening, speaking, showing a card, asking a question, or showing a widget.
      // Escape cancels work while the Thinking indicator is visible, too.
      if self.localActivity != .idle { self.dock.model.local?.stop() }
      else if self.dock.model.local?.answers.visible == true { self.dock.model.local?.answers.close() }
      if self.actions.hasCard { self.actions.escape() }
      // While a walkthrough is on, Esc is the plain way out of it.
      if self.walk != nil { return self.stopWalk(.esc) }
      if case .question = self.stage { self.closeQuestion() }
      if self.panel.isVisible { self.panel.closeAll() }
      self.lastWords?.cancel()
      self.handle(.escape)
    }
    mic.onAudio = { [weak self] in self?.handle(.micAudio($0)) }
    mic.onLevel = { [weak self] in self?.micLevel = $0; self?.captions.level = $0 }
    mic.onFailed = { [weak self] in self?.handle(.micFailed($0)) }
    voice.onStarted = { [weak self] in
      self?.timing.mark("player_started")
      self?.handle(.playbackStarted)
    }
    voice.onBufferPlayed = { [weak self] in self?.timing.mark("first_buffer_played") }
    panel.onFrame = { [weak self] id in
      guard let self, id == self.timing.serial else { return }
      self.timing.mark("widget_frame")
    }
    voice.onLineStarted = { [weak self] in
      self?.captions.playing($0)
      self?.recorder.lineStarted($0)
      self?.handle(.lineStarted($0, seconds: $1))
    }
    voice.onLinePlayed = { [weak self] in self?.handle(.linePlayed($0)) }
    voice.onFinished = { [weak self] in self?.handle(.playbackFinished) }
    voice.onFailed = { [weak self] in self?.handle(.playbackFailed($0)) }
    screen.ownWidgets = { [weak self] in
      Set(self?.desk.windowNumbers.map { CGWindowID($0) } ?? [])
    }
    panel.onClosed = { [weak self] in
      self?.handle(.drawingClosed)
      // Every way of closing it (✕, Esc, Clear, voice) ends here, so the helper always hears of it.
      _ = self?.helper.send(.widgetClosed(id: "drawing"))
      self?.refreshClear()
    }
    canvas.onChanged = { [weak self] in self?.refreshClear() }
    // The pen points at parts of the widgets by name, and follows them when they move.
    canvas.widgetAnchors = { [weak self] in self?.panel.anchors ?? [:] }
    canvas.widgetFrames = { [weak self] in self?.panel.visibleFrames ?? [] }
    panel.onAnchorsChanged = { [weak self] in self?.canvas.anchorsMoved() }
    // What the AI asked to keep in view, and what its pen marks: widgets step out of the way.
    canvas.onKeepChanged = { [weak self] in
      guard let self else { return }
      self.panel.keepClear(self.canvas.keepClearRects)
    }
    walker.onReport = { [weak self] in
      self?.walkClicked = $0.happened.contains(.clickedTarget)
      self?.handle(.walk($0))
    }
    // The page scrolled under the circle: take it off at once, and put it back on the button.
    walker.onPageMoving = { [weak self] moving in
      guard let self, let step = self.walker.step, step.words != nil, let target = self.walkScreen else { return }
      if moving {
        self.circling?.cancel()
        self.canvas.show([], on: target)
      } else {
        self.circle(step, on: target, pageMoved: true)
      }
    }
    walker.onIdle = { [weak self] in self?.stopWalk(.idle) }
    walker.hiddenApps = { [weak self] in self?.settings.blockedIDs ?? [] }
    // A click on one of Mitra's own windows that take clicks (the Stop pill, a widget) isn't a step.
    // The notch's window is bigger than its card, and clicks beside the card reach the app below, so
    // only the card itself counts.
    walker.isOwnWindow = { [weak self] point in
      if self?.dock.cardContains(point) == true { return true }
      return NSApp.windows.contains {
        $0.isVisible && !$0.ignoresMouseEvents && !($0 is DockPanel) && $0.frame.contains(point)
      }
    }
    panel.onOpen = { [weak self] in self?.openCard($0) }
    video.onMessage = { [weak self] in self?.show($0) }
    live.onClosed = { [weak self] id in _ = self?.helper.send(.widgetClosed(id: id)) }
    dock.actions.press = { [weak self] id, button in _ = self?.helper.send(.jobDo(id: id, button: button)) }
    dock.actions.answerRobot = { [weak self] id, text in _ = self?.helper.send(.jobAnswer(id: id, text: text)) }
    dock.actions.reply = { [weak self] words in
      guard let self else { return }
      guard self.sarvamReady else { self.show(SarvamClient.connect); return }
      self.onTurnStarted()
      self.helper.wakeIfStopped()
      self.walker.stop()  // as when the keys go down: the answer may carry a walkthrough on, or end it
      self.dock.closeHome()
      self.message = nil
      self.panel.resetPlacement()
      self.timing.begin(voice: false)
      self.handle(.reply(words))
    }
    dock.actions.closeQuestion = { [weak self] in self?.closeQuestion() }
    dock.actions.clearHistory = { [weak self] in
      self?.appLaunch?.cancel()
      self?.workspacePair = nil
      _ = self?.helper.send(.historyClear)
      self?.clips.clear()
    }
    dock.actions.newSession = { [weak self] in
      self?.appLaunch?.cancel()
      self?.workspacePair = nil
      self?.dock.model.openEntry = nil
      self?.dock.model.local?.answers.close()
      self?.dock.model.local?.focus = UUID()
      _ = self?.helper.send(.sessionReset)
    }
    dock.actions.openSettings = { [weak self] in
      self?.dock.closeHome()
      self?.onSettings()
    }
    dock.model.clips = clips
    clips.isBusy = { [weak self] in self?.machine.state != .idle }
    clips.start()
    dock.onHomeChanged = { [weak self] in
      guard let self else { return }
      if self.dock.homeIsOpen { self.draft.cancel(); self.macTask.cancel() }
      self.refreshStage()
      if self.dock.homeIsOpen { self.clips.homeOpened() } else { self.clips.homeClosed() }
    }
    dock.ignoresHover = { [weak self] in
      self?.operatingMac == true || self?.dictating == true || self?.machine.state == .listening || self?.localActivity == .listening || self?.dock.model.local?.busy == true
    }
    actions.changeWidgets = { [weak self] change in
      guard let self else { return ActionResult(.failed) }
      return self.desk.change(change, display: self.screen.lastCapturedScreen)
    }
    actions.onCardsChanged = { [weak self] in
      guard let self else { return }
      if actions.review != nil { dock.closeHome() }
      dock.model.macTask = actions.review ?? macTask.presentation
      refreshStage()
    }
    actions.onOutcome = { [weak self] summary, status, text in
      _ = self?.helper.send(.appOutcome(summary: summary, status: status, text: text))
      // The user already knows about a card they cancelled or left alone.
      if status == .done || status == .failed { self?.handle(.cardFinished) }
    }
    settings.onChanged = { [weak self] in self?.settingsChanged() }
    settingsModel.keys.send = { [weak self] in self?.helper.send($0) ?? false }
    settingsModel.preview.send = { [weak self] in self?.helper.send($0) ?? false }
    settingsModel.disconnectGmail = { [weak self] in _ = self?.helper.send(.googleDisconnect) }
    // The settings must be the helper's first message, or a quick question would miss the keys.
    helper.onReady = { [weak self] launch in
      guard let self else { return }
      timing.helperReady(since: launch)
      helperReady = true
      dock.model.local?.startingVoice = startingVoice
    }
    helper.onStarted = { [weak self] in
      guard let self else { return }
      helperReady = false
      dock.model.local?.startingVoice = startingVoice
      settingsChanged()
    }
    helper.onMessage = { [weak self] in self?.received($0) }
    helper.onStopped = { [weak self] givingUp in
      if let self {
        helperReady = false
        dock.model.local?.startingVoice = startingVoice
      }
      self?.actions.reset()
      self?.handle(.helperStopped)
      if givingUp { self?.show("Mitra's helper keeps stopping. It will try again in a moment, or when you press the keys.") }
    }
    // Local push-to-talk is available before account setup.
    hotkey.start()
    if helper.isRunning { settingsChanged() } else { helper.start() }
    accountLoad = Task { [weak self, settings] in
      let began = ContinuousClock.now
      await settings.restoreAccounts()
      guard let self, !Task.isCancelled else { return }
      timing.accountsReady(since: began)
      settingsModel.accountsRestored()
      dock.model.local?.startingVoice = startingVoice
    }
  }

  /// Only for the snapshot pictures (Snapshots.swift): show one look without a real turn.
  func showForSnapshot(
    state: AgentState, message: String? = nil, waiting: JobView? = nil, busy: [JobView] = [], canClear: Bool = false
  ) {
    self.state = state
    shownState = state
    self.message = message
    waitingRobot = waiting
    busyRobots = busy
    self.canClear = canClear
  }

  /// The Clear pill under the notch: every widget and every pen mark goes. Videos and live build
  /// cards stay, because each has its own close button and the user may still be watching it.
  func clearScreen() {
    panel.closeAll()
    canvas.clear()
    refreshClear()
  }

  /// Draw a walkthrough step's circle on the button itself. The AI only estimates where it is, so the
  /// button's words are looked for on the screen as it is now.
  ///
  ///   found           ──▶ circle them
  ///   not there yet   ──▶ look a few more times, the page may still be loading
  ///   still not there ──▶ ask the helper to look at the page again, once, instead of circling a guess
  ///   scrolled away   ──▶ no circle until the user scrolls back to it
  private func circle(_ step: WalkStep, on target: NSScreen, pageMoved: Bool) {
    circling?.cancel()
    guard let words = step.words else {
      if !pageMoved { canvas.show(step.shownMarks, on: target) }
      return
    }
    circling = Task { [weak self] in
      var found: [FoundWords] = []
      for attempt in 0..<(pageMoved ? 1 : 4) {
        if attempt > 0 { try? await Task.sleep(for: .milliseconds(300)) }
        guard let reading = self?.screen.find(words, on: target) else { return }
        found = await reading.value
        // The user may have clicked, scrolled, spoken or stopped while the screen was being read.
        guard !Task.isCancelled, self?.walker.step == step else { return }
        if !found.isEmpty { break }
      }
      guard let self else { return }
      if found.isEmpty {
        if pageMoved { return }
        if !self.walkLookedAgain {
          self.walkLookedAgain = true
          return self.walker.lookAgain()
        }
      }
      self.walkLookedAgain = false
      let placed = step.placed(on: found, display: target.frame.size)
      self.canvas.show(placed.shownMarks, on: target)
      self.walker.move(to: placed.marks.map { screenRect(for: $0, in: target.frame) })
    }
  }

  /// The user ends the walkthrough: Esc, the Stop pill, or a minute with nothing done. An answer
  /// still going for it stops too, and its circles go.
  func stopWalk(_ why: WalkStopReason) {
    guard let step = walk else { return }
    walker.stop()
    walk = nil
    helper.send(.walkStop(walkId: step.walkId, why: why))
    if walkOwnsMarks { perform(.clearHighlights) }
    walkOwnsMarks = false
    if machine.state == .thinking || machine.state == .speaking { handle(.escape) }
    refreshClear()
  }

  /// The island is open, so the little robot faces beside the notch step aside for it.
  func islandOpened(_ open: Bool) {
    dock.islandOpened(open)
  }

  /// The display the island is on, so questions and robots appear there too.
  func islandMoved(to screen: NSScreen) {
    dock.display = screen
  }

  /// Mitra's open widgets, with their places on the display in the pictures. Nil when there are none.
  private func openWidgets() -> [OpenWidget]? {
    let open = desk.list(on: screen.lastCapturedScreen?.frame)
    return open.isEmpty ? nil : open
  }

  private func refreshClear() {
    let drawn = panel.isVisible || canvas.hasDrawing
    if canClear != drawn { canClear = drawn }
  }

  /// Send the current keys, model and voice. The helper keeps the conversation.
  private func updateDictationShortcut() {
    let enabled = settings.dictateAtCursor && settings.sarvamKey != nil
    if !enabled { draft.cancel() }
    settings.shortcutUnavailable = dock.model.local?.enableDictationShortcut(enabled) == false
  }

  @ObservationIgnored private var configuredKey:String?
  private func settingsChanged() {
    if !settings.hasSarvam || (configuredKey != nil && configuredKey != settings.sarvamKey) {
      appLaunch?.cancel()
      documentReader.cancel()
      draft.cancel()
      dock.model.local?.answers.close()
      if actions.hasCard { actions.escape() }
      if configuredKey != nil { handle(.escape) }
      macTask.cancel()
      dock.model.local?.stop()
    }
    configuredKey = settings.sarvamKey
    updateDictationShortcut()
    let city = cleanCity(settings.city)
    helper.send(
      .configure(
        keys: ApiKeys(sarvam:settings.sarvamKey), model: settings.model, voiceId: settings.voiceId,
        region: cleanRegion(Locale.current.region?.identifier), city: city.isEmpty ? nil : city,
        learn: settings.learnsAboutMe, fast: settings.fast,
        searchAgent: settings.searchAgent.isEmpty ? nil : settings.searchAgent))
  }

  private func showVoiceGuide() {
    if settingsModel.pane != .voice { settingsModel.left(settingsModel.pane) }
    settingsModel.voiceSearch = ""
    settingsModel.pane = .voice
    dock.actions.openSettings()
  }

  private func startMacTask(_ goal: String) {
    guard !actions.hasCard, walk == nil, question == nil else {
      show("Finish the current action first.")
      return
    }
    dock.closeHome()
    macTask.start(goal, settings:settings)
  }

  private var sarvamReady: Bool {
    settings.hasSarvam && settingsModel.keys.results[.sarvam] != .refused
  }

  private func desktopRequest(_ request: DesktopRequest, transcript:String) {
    guard sarvamReady else { show(SarvamClient.connect); return }
    guard !operatingMac, !dictating, training() == nil else { return }
    appLaunch?.cancel()
    if let action = request.reviewAction {
      guard !actions.hasCard, walk == nil, question == nil else { show("Finish the current action first."); return }
      dock.closeHome()
      macTask.check(transcript,action:action,settings:settings) { [weak self] in
        self?.performDesktopRequest(request)
      }
    } else { performDesktopRequest(request) }
  }

  private func performDesktopRequest(_ request:DesktopRequest) {
    guard sarvamReady else { show(SarvamClient.connect); return }
    guard !operatingMac, !dictating, training() == nil else { return }
    appLaunch?.cancel()
    switch request {
    case .document: documentReader.open(settings: settings)
    case .operate(let goal): startMacTask(goal)
    case .selectControl(let target):
      guard !actions.hasCard, walk == nil, question == nil else { show("Finish the current action first."); return }
      dock.closeHome()
      macTask.selectControl(target,settings:settings)
    case .invalidSequence:
      show("Name each app and its action. Use two apps for a side-by-side layout.")
    case .sequence(let sequence):
      guard !actions.hasCard, walk == nil, question == nil else { show("Finish the current action first."); return }
      dock.closeHome()
      if sequence.focusMinutes != nil, focusTimer.session != .idle, focusTimer.session != .finished {
        show("End the current focus timer before starting another."); return
      }
      workspacePair = nil
      macTask.sequence(sequence,settings:settings) { [weak self] names in
        guard let self else { return }
        let thread = UUID().uuidString
        self.workspacePair = WorkspacePair(names:names,thread:thread)
        _ = self.helper.send(.localHistory(id:thread,turnId:UUID().uuidString,
          summary:"Work in " + names.joined(separator:" and "),text:sequence.completion(for:names)))
      }
    case .quitApp(let name):
      guard !actions.hasCard, walk == nil, question == nil else { show("Finish the current action first."); return }
      dock.closeHome()
      macTask.quitApp(name,settings:settings)
    case .searchApp(let name,let query):
      guard !actions.hasCard, walk == nil, question == nil else { show("Finish the current action first."); return }
      dock.closeHome()
      macTask.searchApp(name,query:query,settings:settings)
    case .navigate(let name,let command):
      guard !actions.hasCard, walk == nil, question == nil else { show("Finish the current action first."); return }
      dock.closeHome()
      macTask.navigate(name,command:command,settings:settings)
    case .editPair, .launchApps, .tile, .workSession:
      let names: [String]
      var thread = UUID().uuidString
      var minutes: Int?
      var tile = true
      var editTitle: String?
      switch request {
      case .editPair(let edit):
        guard let last = workspacePair, let updated = last.applying(edit) else {
          show("Name the two apps you want side by side."); return
        }
        names = updated
        thread = last.thread
        switch edit {
        case .tile: editTitle = "Put them side by side"
        case .swap: editTitle = "Swap sides"
        case .replace(let target, let name): editTitle = "Replace " + target + " with " + name
        }
      case .workSession(let apps, let duration):
        guard focusTimer.session == .idle || focusTimer.session == .finished else {
          show("End the current focus timer before starting another."); return
        }
        names = apps
        minutes = duration
      case .tile(let apps): names = apps
      case .launchApps(let apps): names = apps; tile = false
      default: return
      }
      guard !actions.hasCard, walk == nil, question == nil else { show("Finish the current action first."); return }
      appLaunch = Task { [weak self] in
        let catalog = await AppControl.installed()
        guard let self, !Task.isCancelled else { return }
        var urls = [URL]()
        for name in names {
          switch AppControl.findInstalled(name, in:catalog) {
          case .missing(let error): show(error.text ?? "App not found."); return
          case .found(let url):
            guard let id = Bundle(url:url)?.bundleIdentifier,
                  !settings.blockedIDs.contains(where:{ $0.caseInsensitiveCompare(id) == .orderedSame }) else {
              show("Check your hidden apps in Settings."); return
            }
            guard !urls.contains(url) else { continue }
            urls.append(url)
          }
        }
        guard urls.count == names.count, Set(urls.compactMap { Bundle(url:$0)?.bundleIdentifier }).count == names.count else {
          show("Choose different apps."); return
        }
        let titles = urls.map { $0.deletingPathExtension().lastPathComponent }
        let task = "Open " + titles.joined(separator: " and ") + (tile ? " side by side" : "")
        var status = "Opened both apps."
        if tile {
          guard urls.count == 2 else { show("Choose two different apps."); return }
          let result = await WindowMover.arrangePair(urls, hiddenApps:actions.hiddenApps)
          guard !Task.isCancelled else { return }
          guard result.status == .done else {
            workspacePair = nil
            show(result.text ?? "Couldn’t arrange both windows."); return
          }
          status = result.text ?? "Arranged both windows."
          if let minutes {
            focusTimer.apply(.focus(minutes))
            status += " Focus timer started for \(minutes) minutes."
          }
          show(status)
        } else {
          for url in urls {
            guard !Task.isCancelled else { return }
            let result = await AppControl.open(url, hidden:{settings.blockedIDs})
            guard result.status == .done else { show(result.text ?? "Couldn’t open the app."); return }
          }
        }
        guard !Task.isCancelled else { return }
        workspacePair = WorkspacePair(names: titles, thread: thread)
        if workspacePair != nil {
          let title = editTitle ?? task + (minutes.map { " and focus for \($0) minutes" } ?? "")
          _ = helper.send(.localHistory(id: thread, turnId: UUID().uuidString, summary: title, text: status))
        }
      }
    default:
      if case .focus = request, focusTimer.session != .idle, focusTimer.session != .finished {
        show("End the current focus timer before starting another.")
        return
      }
      focusTimer.apply(request)
    }
  }

  private func received(_ message: HelperMessage) {
    if case .turnVoiceGuide(let id) = message {
      if machine.liveTurnId == id && state == .thinking { showVoiceGuide() }
      return
    }
    if case .turnLocalTool(let id, let text) = message {
      // Accept only a direct local utility for this turn, never an arbitrary app command.
      guard machine.liveTurnId == id, state == .thinking else { return }
      if let request = DesktopRequest(text) {
        if case .invalidSequence = request { show(WorkspaceSequence.correction(for:text)); return }
        if case .operate = request { timing.mark("cowork_request") }
        desktopRequest(request,transcript:text)
      }
      else if case .open(let name) = Command(text) {
        desktopRequest(.launchApps([name]),transcript:text)
      }
      else if let tool = MacTool(command: Command(text)) {
        dock.model.local?.startTool(tool)
      }
      return
    }
    if case .turnLocalScreen(let id, let command) = message {
      if machine.liveTurnId == id, state == .thinking, let request = LocalScreen(command) { readLocally(request) }
      return
    }
    if case .turnTranscribed(let id) = message, id == machine.liveTurnId { timing.mark("transcribed") }
    if case .turnCaption(let id, let words) = message {
      if state == .listening && id == machine.liveTurnId { captions.show(words, input: true) }
      return
    }
    if case .turnSpeech(let id, _, _, _) = message, id == machine.liveTurnId { workspacePair = nil }
    if case .turnSpeech(let id, let line, _, let text?) = message,
       state != .idle, id == machine.liveTurnId {
      captions.received(line, text)
    }
    if case .turnSpeechEnd(let id, let line, let text?) = message,
       state != .idle, id == machine.liveTurnId {
      captions.received(line, text)
    }
    switch message {
    case .placesFind(let id, let queries, let near):
      places.find(id: id, queries: queries, near: near) { [weak self] answer in
        self?.helper.send(.placesFound(id: id, answer: answer))
      }
    case .placesCancel(let id): places.cancel(id: id)
    case .notice(let text): show(text)
    case .appDo(let id, _, let action):
      Task { [weak self] in
        guard let self else { return }
        let result = await self.actions.run(id: id, action)
        self.helper.send(.appDid(id: id, result: result))
      }
    case .appCancel(let id): actions.cancel(id)
    case .keyChecked(let id, let result): settingsModel.keys.received(id: id, result: result)
    case .voiceSample(let id, let pcm): settingsModel.preview.received(id: id, pcm: pcm)
    case .voiceSampleEnd(let id, let message): settingsModel.preview.ended(id: id, message: message)
    case .jobs(let jobs): robotsChanged(jobs)
    case .history(let entries):
      let groups = ConversationEntry.grouped(entries)
      if dock.model.entries != groups { dock.model.entries = groups }
    case .widgetUpdate(let widget):
      // A build that just ended says so in the notch, once.
      if live.update(widget) { show("\(widget.title) \(widget.state.rawValue)") }
    default:
      // Before the machine hears it, because the last message of an answer can end it.
      if machine.state != .idle { recorder.hear(message, during: machine.liveTurnId) }
      handle(.helper(message))
    }
  }

  /// The answer that was being listened to is over, or a new one began: keep it if it was in 3D.
  private func keepTake() {
    guard let turn = recorder.listeningTo, machine.state == .idle || machine.liveTurnId != turn else { return }
    let dark = NSApp.effectiveAppearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
    if let (take, sound) = recorder.finish(dark: dark) { clips.keep(take, voice: sound) }
  }

  /// A card was clicked. A video plays in its own window, and anything else opens in the browser.
  /// Unknown numbers and links that aren't plain http(s) do nothing.
  private func openCard(_ number: Int) {
    guard let url = links.link(for: number) else { return }
    if let id = VideoID(link: url) { return video.play(id, title: "") }
    NSWorkspace.shared.open(url)
  }

  func shutDown() {
    accountLoad?.cancel()
    draft.cancel()
    macTask.cancel()
    documentReader.cancel()
    mic.stop()
    screen.discard()
    canvas.clear()
    voice.stop()
    panel.orderOut(nil)
    video.closeVideo()
    live.orderOut(nil)
    momentClock?.cancel()
    dock.shutDown()
    actions.reset()
    helper.shutDown()
  }

  // Keep the same route through release even if setup changes during a hold.
  @ObservationIgnored var training: () -> WelcomePractice? = { nil }
  private var practiceHold: WelcomePractice?
  private var permissionHold = false
  private func hotkeyAction(_ action: HotkeyAction) {
    guard !operatingMac, !dictating else { return }
    // Pair a release with its original destination even if the tour closes mid-hold.
    if action == .start { practiceHold = training() }
    if let practiceHold {
      practiceHold.practice(action)
      if action != .start { self.practiceHold = nil }
      return
    }
    if permissionHold && action != .start {
      permissionHold = false
      return
    }
    if action == .start {
      localReading?.cancel()
      guard sarvamReady else { permissionHold = true; show(SarvamClient.connect); return }
      // With neither local dictation nor a responsive helper, offer typing
      // instead of silently buffering microphone audio for a stalled process.
      if state == .idle, dock.answering == nil,
         let local = dock.model.local, local.startupDelayed {
        helper.wakeIfStopped()
        local.show()
        return
      }
    }
    if action == .start {
      permissionHold = mic.requestIfNeeded { [weak self] allowed in
        self?.show(allowed ? "Hold Control and Option again to talk." : MicRecorder.deniedMessage)
      }
      if permissionHold { return }
    }
    lastWords?.cancel()
    guard action == .commit else {
      guard action == .start else { return handle(.hotkey(action)) }
      settingsModel.preview.stop()  // or the microphone would hear it
      helper.wakeIfStopped()  // it starts with the settings, so this turn's messages come after them
      onTurnStarted()
      // The user is asking something. The walkthrough waits: the answer may carry it on, or end it.
      walker.stop()
      // With a robot's question open in the dock, the words answer that robot.
      let answering = dock.answering
      dock.model.local?.stop()
      dock.closeHome()  // the listening island needs the space
      // Listening starts first. Finding the text box asks the front app over Accessibility, which a
      // slow app can stretch out, and the user's first word must not wait for that.
      handle(.hotkey(.start, answering: answering))
      if answering == nil {
        actions.typer.remember(readSelection: settings.canShareScreen, hidden: frontAppIsHidden)
      }
      return
    }
    timing.begin(voice: true)
    screen.release()
    // People let go of the keys as they finish their last word, and the microphone hands over
    // sound about a tenth of a second late. Waiting a moment keeps that word.
    let tail = mic.releaseDelay
    lastWords = Task { [weak self] in
      try? await Task.sleep(for: tail)
      guard let self, !Task.isCancelled else { return }
      for piece in self.mic.finish() { self.handle(.micAudio(piece)) }
      self.handle(.hotkey(.commit))
    }
  }

  /// Carrying out an effect can cause another event straight away (the microphone fails to start,
  /// say). Events wait in line, so each one is finished before the next begins.
  @ObservationIgnored private var turnActivity: NSObjectProtocol?

  private func handle(_ event: TurnEvent) {
    events.append(event)
    guard !working else { return }
    working = true
    while !events.isEmpty {
      let effects = machine.handle(events.removeFirst())
      // The new state goes first, so a video that starts with this event already knows Mitra is quiet.
      if state != machine.state {
        if machine.state == .idle || machine.state == .listening { captions.reset() }
        if machine.state == .thinking { captions.waitForAnswer() }
        if machine.state == .idle, let turnActivity {
          ProcessInfo.processInfo.endActivity(turnActivity)
          self.turnActivity = nil
        } else if machine.state != .idle && turnActivity == nil {
          turnActivity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep, reason: "Answering a Mitra request")
        }
        state = machine.state
        video.mitra(isBusy: state != .idle)
        // The spotlight lasts while Mitra talks about the thing. The rest of the pen stays.
        if state == .idle { canvas.answerEnded() }
      }
      for effect in effects { perform(effect) }
    }
    working = false
    keepTake()
    refreshShownState()
    refreshClear()
    refreshStage()
    watchForStall()
  }

  @ObservationIgnored private var pauseClock: Task<Void, Never>?

  /// Between two sentences the speaker is often empty for a moment. Only a pause of half a second
  /// changes the look, so the notch doesn't flicker.
  private func refreshShownState() {
    guard machine.isPausedMidAnswer else {
      pauseClock?.cancel()
      pauseClock = nil
      if shownState != machine.state { shownState = machine.state }
      return
    }
    guard pauseClock == nil else { return }  // already counting, or already showing it
    pauseClock = Task { [weak self] in
      try? await Task.sleep(for: .milliseconds(500))
      guard let self, !Task.isCancelled else { return }
      self.shownState = .thinking
    }
  }

  @ObservationIgnored private var stallWatch: Task<Void, Never>?

  /// While thinking or speaking, anything that happens restarts a 90-second clock. If it runs out,
  /// the turn is stuck (a helper that hangs without stopping, say) and is ended with a message.
  private func watchForStall() {
    stallWatch?.cancel()
    guard machine.state == .thinking || machine.state == .speaking else { return }
    let turnId = machine.liveTurnId
    stallWatch = Task { [weak self] in
      try? await Task.sleep(for: .seconds(90))
      guard !Task.isCancelled else { return }
      self?.handle(.stalled(turnId: turnId))
    }
  }

  private func perform(_ effect: TurnEffect) {
    switch effect {
    case .startMic:
      timing.cancel()
      captions.show("Speak, then release ⌃ ⌥", input: true)
      message = nil
      panel.resetPlacement()
      mic.start()
    case .stopMic: mic.stop()
    case .startMarks: screen.start()
    case .discardMarks: screen.discard()
    case .finishMarks(let turnId):
      // Takes a fraction of a second. If the user has moved on by then, TurnMachine ignores it.
      let pictures = screen.finish()
      Task { [weak self] in
        var screen = await pictures.value
        // Where the cursor was when the keys went down, so the agent knows whether it can type.
        screen.textBox = self?.actions.typer.box
        // Also when the screen isn't shared: these are Mitra's own windows, not the user's.
        screen.widgets = self?.openWidgets()
        self?.handle(.screenReady(turnId: turnId, screen))
      }
    case .send(let message):
      // While the helper is restarting nobody can answer. End the turn instead of waiting forever.
      let outgoing: AppMessage
      switch message {
      case .turnEnd(let id, _): outgoing = .turnEnd(turnId: id, focus: panel.markedPart)
      case .turnText(let id, let text, _): outgoing = .turnText(turnId: id, text: text, focus: panel.markedPart)
      default: outgoing = message
      }
      if !helper.send(outgoing) { handle(.helperStopped) }
      switch message {
      case .turnEnd, .turnText: timing.mark("queued")
      default: break
      }
    case .play(let line, let pcm):
      timing.mark("audio_received")
      voice.play(line: line, pcm: pcm)
    case .endLine(let line): voice.endLine(line)
    case .stopPlayback: voice.stop()
    case .showMessage(let text): show(text)
    case .startDrawing:
      panel.setAvoidanceRects(screen.lastMarkRects + (live.shownFrame.map { [$0] } ?? []))
      panel.keepClear(canvas.keepClearRects)
      timing.mark("drawing_received")
      panel.frameID = timing.serial
      panel.startDrawing()
    case .draw(let line, let code): panel.draw(line: line, code: code)
    case .revealLine(let line, let seconds): panel.revealLine(line, seconds: seconds)
    case .finishDrawing: panel.finishDrawing()
    case .addSource(let number, let url): links.add(number: number, url: url)
    case .drawMap(let turnId, let number, let placeIds):
      // The picture goes back in as a message, so TurnMachine decides whether it still comes in time.
      let appearance = panel.effectiveAppearance
      Task { [weak self] in
        guard let jpeg = await self?.places.picture(of: placeIds, appearance: appearance) else { return }
        self?.handle(.helper(.turnPhoto(turnId: turnId, number: number, mime: "image/jpeg", data: jpeg)))
      }
    case .askQuestion(let new): question = new
    case .endQuestion: question = nil
    case .playVideo(let id, let title): video.play(id, title: title)
    case .watchWalk(let step):
      guard let target = screen.lastCapturedScreen ?? NSScreen.main else { return }
      walker.watch(step, targets: step.marks.map { screenRect(for: $0, in: target.frame) }, on: target)
      walk = step
      walkScreen = target
      walkOwnsMarks = true
      circle(step, on: target, pageMoved: false)
    case .lookForWalk(let turnId):
      guard let target = walkScreen ?? screen.lastCapturedScreen ?? NSScreen.main else {
        return handle(.screenReady(turnId: turnId, Screen(status: .failed)))
      }
      let picture = screen.snapshot(of: target, afterClick: walkClicked)
      Task { [weak self] in
        let shot = await picture.value
        self?.handle(.screenReady(turnId: turnId, shot))
      }
    case .walkEnded(let walkId, let reason):
      guard walk == nil || walk?.walkId == walkId else { return }
      walker.stop()
      let wasOn = walk != nil
      walk = nil
      if walkOwnsMarks { perform(.clearHighlights) }
      walkOwnsMarks = false
      if reason == .done, wasOn { show("Done") }
    case .drawCanvas(let item):
      // Spots are in the units of the snapshot's display.
      if let targetScreen = screen.lastCapturedScreen ?? NSScreen.main { canvas.draw(item, on: targetScreen) }
    case .revealOrder(let id, let count): canvas.reveal(order: id, count: count)
    case .clearHighlights:
      localReading?.cancel()
      canvas.clear()
    case .placeWidgets(let anchor, let besideVideo, let size):
      // Beside the video: where its window is, or where it will open when the answer ends.
      let rect =
        besideVideo
        ? video.placementFrame
        : anchor.flatMap { anchor -> CGRect? in
          guard let target = screen.lastCapturedScreen ?? NSScreen.main else { return nil }
          let mark = ScreenMark(x: anchor.x, y: anchor.y, width: anchor.width, height: anchor.height)
          return screenRect(for: mark, in: target.frame)
        }
      panel.place(anchor: rect, size: size)
    case .showPhoto(let number, let mime, let data): panel.showPhoto(number: number, mime: mime, data: data)
    }
  }

  /// The user has hidden the app in front from Mitra in Settings, so it is never read or typed into.
  private var frontAppIsHidden: Bool {
    let id = NSWorkspace.shared.frontmostApplication?.bundleIdentifier?.lowercased() ?? ""
    return settings.blockedIDs.contains { id == $0.lowercased() || id.hasPrefix($0.lowercased() + ".") }
  }

  /// The helper's newest list of robots. A robot that needs the user taps the trackpad once.
  private func robotsChanged(_ jobs: [JobView]) {
    let pulses = robots.update(jobs)
    dock.update(robots.ordered)
    // Only on a real change: each set wakes the island, and the list comes up to four times a second.
    if waitingRobot != robots.waiting { waitingRobot = robots.waiting }
    let busy = robots.ordered.filter { $0.state == .running }
    if busyRobots != busy { busyRobots = busy }
    for pulse in pulses {
      switch pulse {
      case .needsYou(let job):
        NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
        askingRobots.insert(job.id)
      case .started(let job), .finished(let job), .failed(let job):
        moments.removeAll { $0.id == job.id }
        moments.append(job)
        if moments.count > 6 { moments.removeFirst() }
      }
    }
    askingRobots.formIntersection(jobs.filter { $0.state == .question }.map(\.id))
    refreshStage()
    runMoments()
  }

  /// Picks the card for right now. Called after anything that could change it.
  private func refreshStage() {
    if dock.model.question != question { dock.model.question = question }
    let robot = robots.ordered.first { askingRobots.contains($0.id) }
    let robotAsks = robot.flatMap { job in job.question.map { OpenQuestion(text: $0.text, options: $0.options, robot: job) } }
    let new = dock.model.showingTask ? NotchStage.home : NotchStage.pick(
      homeIsOpen: dock.homeIsOpen, state: machine.state, moment: focusTimer.session.concentrating ? nil : moments.first, question: question ?? robotAsks,
      cardShowing: actions.hasCard)
    dock.show(new)
    if stage != new { stage = new }
  }

  /// Shows each robot's moment for its few seconds. The clock only runs while the user can see it, and
  /// it waits while the pointer is on the card, so nothing closes under a click.
  private func runMoments() {
    guard !operatingMac, !focusTimer.session.concentrating, momentClock == nil, !moments.isEmpty else { return }
    momentClock = Task { [weak self] in
      var seen = 0.0
      while let self, !self.operatingMac, !self.focusTimer.session.concentrating, let job = self.moments.first, !Task.isCancelled {
        // Two robots at once: the first one makes room sooner.
        let length = !job.isWorking ? 9.0 : self.moments.count > 1 ? 3.2 : 5.2
        if self.dock.homeIsOpen { seen = length }  // the home shows every robot already
        if seen < length {
          try? await Task.sleep(for: .milliseconds(100))
          if self.stage == .arrival(job) || self.stage == .news(job), !self.dock.isPointedAt { seen += 0.1 }
          continue
        }
        if self.stage == .arrival(job) {
          self.dock.robotLeaves()
          try? await Task.sleep(for: .milliseconds(520))
        }
        seen = 0
        self.moments.removeAll { $0 == job }
        self.refreshStage()
      }
      self?.momentClock = nil
    }
  }

  /// The ✕ on a question: the one that shows now goes.
  private func closeQuestion() {
    if question != nil { question = nil } else { askingRobots.removeAll() }
    refreshStage()
  }

  @ObservationIgnored private var localReading: Task<Void, Never>?

  private func readLocally(_ request: LocalScreen, chooseWindow: Bool = false) {
    let previous = localReading
    previous?.cancel()
    guard let target = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main,
          let id = target.displayID else { return }
    let excluded = settings.blockedIDs
    localReading = Task { [weak self] in
      // The system picker is shared. Let the prior observer detach before presenting again.
      await previous?.value
      guard !Task.isCancelled, excluded == self?.settings.blockedIDs else { return }
      do {
        var started = ContinuousClock.now
        var display = target
        let text: String
        let matches: [FoundWords]
        do {
          guard !chooseWindow else { throw ScreenCapturer.Failure.notAllowed }
          self?.show("Reading text on this Mac…")
          (text, matches) = try await ScreenWatcher.localRead(request, display: id, hidden: excluded)
        } catch ScreenCapturer.Failure.notAllowed {
          try Task.checkCancellation()
          self?.show("Choose one window for this question")
          let selection = try await WindowReader().read(excluding: excluded)
          guard !Task.isCancelled, excluded == self?.settings.blockedIDs else { return }
          started = .now
          self?.show("Reading window text…")
          let result = try await ScreenWatcher.recognize(request, in: selection.image)
          text = result.0
          let screens = NSScreen.screens.compactMap { screen in screen.displayID.map { (screen, CGDisplayBounds($0)) } }
          func area(_ rect: CGRect) -> CGFloat {
            let overlap = rect.intersection(selection.frame)
            return overlap.isNull ? 0 : overlap.width * overlap.height
          }
          guard let (screen, frame) = screens.max(by: { area($0.1) < area($1.1) }), area(frame) > 0
          else { throw ScreenCapturer.Failure.failed }
          display = screen
          matches = LocalScreen.onDisplay(result.1, window: selection.frame, display: frame)
        }
        guard let self, !Task.isCancelled, excluded == self.settings.blockedIDs else { return }
        self.message = nil
        switch request {
        case .point:
          let marks = LocalScreen.marks(matches, display: display.frame.size)
          self.timing.screenLookup(found: !marks.isEmpty, since: started)
          guard !marks.isEmpty else { return self.show("No matching text found.") }
          self.canvas.show(marks, on: display)
        case .explain:
          guard !text.isEmpty else { return self.show("No readable text found.") }
          self.dock.model.local?.explainLocally(text)
        }
      } catch is CancellationError {
        if !Task.isCancelled { self?.message = nil }
      } catch ScreenCapturer.Failure.notAllowed {
        if !Task.isCancelled { self?.show("Window unavailable. Check Mitra’s screen exclusions.") }
      } catch {
        if !Task.isCancelled { self?.show("Could not read this screen.") }
      }
    }
  }

  private func show(_ text: String) {
    message = text
    hideMessage?.cancel()
    hideMessage = Task { [weak self] in
      try? await Task.sleep(for: .seconds(5))
      if !Task.isCancelled { self?.message = nil }
    }
  }
}
