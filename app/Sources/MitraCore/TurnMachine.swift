// The rules of one voice conversation turn: what the agent is doing, and what to do next.
//
// Where it fits: this is a "state machine" with no hardware inside. The real app feeds it events
// (hotkey, microphone sound, messages from the helper, playback news) with handle(_:), and it returns
// a list of effects (start the mic, send a message, play sound, show text) that the app carries out.
// Because it only turns events into effects, every rule can be tested with plain values.
//
//        hotkey start             hotkey commit            first sound starts playing
//   idle ─────────────▶ listening ─────────────▶ thinking ─────────────────▶ speaking
//    ▲                     │                        │                            │
//    │   cancel / Esc /    │                        │  turn.done AND sound done  │
//    │   micFailed         │                        │  (or turn.empty/failed)    │
//    └─────────────────────┴────────────────────────┴────────────────────────────┘
//   A hotkey start while thinking or speaking cancels that turn and goes straight to a new listening.
//
// Marks (red lines the user draws while the keys are down) and the screen picture follow the turn:
//   start    -> startMarks          (the app begins watching for mouse drags)
//   commit   -> finishMarks(id)     (the app captures the screen; later it reports screenReady)
//   screenReady while thinking, same ID -> send turn.screen to the helper
//   any ending while listening or thinking, and any interrupting start -> discardMarks
// Once speaking, the screen was already sent and the marks are gone, so there is nothing to discard.
// Finishing a turn normally (turn.done and sound done) emits no mark effects.
//
// Drawings (3D parts that appear while they are talked about) follow the voice:
//   the turn's first turn.drawing -> startDrawing, then draw    (a new drawing, or changes)
//   a line starts playing         -> revealLine                 (its parts may appear now)
//   the turn ends, in any way     -> finishDrawing              (what is drawn stays on screen)
// An answer without drawings leaves the panel alone, so the user can ask about what is in it.
//
// Cards (links and photos for news and the like) belong to the answer's turn:
//   turn.source -> addSource       only while that turn is live (thinking or speaking)
//   turn.map    -> drawMap         the same. The finished picture comes back as a turn.photo
//   turn.photo  -> showPhoto       also after the answer ended or was interrupted, because a photo can
//                                  arrive long after the voice stopped. Until the next turn STARTS.
// If the user closed the panel, neither is passed on. A photo never opens the panel.
//
// Videos wait for the voice:
//   video.play -> playVideo   when the answer is over. An interrupted answer plays nothing.
// Pausing or closing one is a widget change (WidgetControl.swift) and doesn't pass through here.
//
// Questions stay in the notch, so the user knows Mitra waits for a reply:
//   turn.question      -> askQuestion   when the answer is over. An interrupted answer asks nothing.
//   turn.transcribed   -> endQuestion   the next turn's words were heard, so they are the reply
//   an answer clicked  -> endQuestion   and a turn with those words, without the microphone
// Pressing the keys by accident, or saying nothing, leaves the question where it is.
//
// Answering a robot: when the keys go down while a robot's question is open in the dock, the turn
// carries that robot. Its words go to the robot, not the main agent: no red marks, no screen, nothing
// spoken. turn.done ends it with "Told Nova"; turn.failed says why it couldn't.
//
// Walkthroughs: the helper circles one step of a how-to (walk.step), and the app watches the user.
//   walk.step    -> watchWalk                        only for the live turn
//   .walk(report) the user did something and the screen settled: a new turn, with no microphone,
//                 straight to thinking. Like a hotkey start, it cuts off an answer still going.
//                 While the user is talking (listening), it is dropped: their words come first.
//   walk.look    -> lookForWalk(turnId)              one picture, sent back as turn.screen
//   walk.end     -> walkEnded                        at any time, because it can come after its turn
//
// Turn IDs: every turn gets a fresh ID. Helper messages carrying any other ID are old news (for
// example sound from an answer the user already interrupted) and are ignored, so they never play.

import Foundation

public enum AgentState: Equatable, Sendable {
  case idle, listening, thinking, speaking
}

/// The robot whose question the user is answering by voice.
public struct RobotAnswer: Equatable, Sendable {
  public let id: String
  public let robot: String

  public init(id: String, robot: String) {
    self.id = id
    self.robot = robot
  }
}

/// Things that happen, fed in by the app.
public enum TurnEvent: Equatable, Sendable {
  /// `answering`: only with .start, when a robot's question is open in the dock.
  case hotkey(HotkeyAction, answering: RobotAnswer? = nil)
  case escape
  /// The user clicked an answer to Mitra's question, or typed one.
  case reply(String)
  /// About 100 ms of microphone sound.
  case micAudio(Data)
  case helper(HelperMessage)
  /// The speaker actually began making sound.
  case playbackStarted
  /// A spoken line began playing. `seconds` is about how long it lasts.
  case lineStarted(Int, seconds: Double)
  /// A whole spoken line (its number) has been heard.
  case linePlayed(Int)
  /// The speaker has nothing left to play (it may run dry between two lines, too).
  case playbackFinished
  /// The speaker could not be used; the text is ready to show.
  case playbackFailed(String)
  /// The helper process died or disconnected.
  case helperStopped
  /// The microphone could not be used; the text is ready to show.
  case micFailed(String)
  /// The screen picture for a turn is ready (or could not be had). Only the live turn's counts.
  case screenReady(turnId: String, Screen)
  /// The user closed the drawing panel.
  case drawingClosed
  /// Nothing has happened in this turn for 90 seconds while thinking or speaking (the app's watchdog).
  case stalled(turnId: String)
  /// During a walkthrough the user did something and the screen settled.
  case walk(WalkReport)
  /// The user clicked a card and what it does is over. Mitra tells them what came of it.
  case cardFinished
}

/// Things the app must now do, in this order.
public enum TurnEffect: Equatable, Sendable {
  case startMic, stopMic
  case send(AppMessage)
  case play(line: Int, pcm: Data)
  /// No more sound is coming for this line.
  case endLine(Int)
  case stopPlayback
  case showMessage(String)
  /// The keys went down: start collecting red marks.
  case startMarks
  /// The keys came up: stop collecting, capture the screen, and report back with screenReady.
  case finishMarks(turnId: String)
  /// Throw away any marks and any capture in progress; the turn they belong to is over.
  case discardMarks
  /// This answer draws. The panel gets ready, and opens when the first part may be seen.
  case startDrawing
  /// Keep this statement ready. It appears once its line is revealed.
  case draw(line: Int, code: String)
  case revealLine(Int, seconds: Double)
  /// Nothing more will be drawn. Parts that were never talked about are dropped.
  case finishDrawing
  /// Card `number` leads to `url`. Remember it; open it only if the user clicks the card.
  case addSource(number: Int, url: String)
  /// Draw a map of these places, and hand it back as the photo of card `number`.
  case drawMap(turnId: String, number: Int, placeIds: [String])
  /// The picture for card `number`. It goes to the panel without opening it.
  case showPhoto(number: Int, mime: String, data: Data)
  case playVideo(VideoID, title: String)
  /// Keep this question in the notch until the user replies.
  case askQuestion(OpenQuestion)
  /// The user replied, so the question goes.
  case endQuestion
  /// Draw this with the pen now: its sentence has started (see Canvas.swift).
  case drawCanvas(CanvasItem)
  /// The voice has reached the `count`th thing of this Order: write its number.
  case revealOrder(id: String, count: Int)
  /// Dismiss any active on-screen highlights.
  case clearHighlights
  /// Put the answer's widgets next to this spot on the screen (or the video window), at this size.
  case placeWidgets(ScreenAnchor?, besideVideo: Bool = false, WidgetSize)
  /// Circle a walkthrough step, show "Step n" and watch what the user does.
  case watchWalk(WalkStep)
  /// Take one picture for this walkthrough turn, and report it with screenReady.
  case lookForWalk(turnId: String)
  /// The walkthrough is over: stop watching, and say "Done" when it reached its goal.
  case walkEnded(walkId: String, reason: WalkEndReason)
}

public struct TurnMachine: Sendable {
  public private(set) var state: AgentState = .idle
  /// The live turn's ID, empty before the first. For the app's watchdog.
  public var liveTurnId: String { turnId }
  /// Mitra has spoken, nothing is playing now, and more is coming: it is still planning the 3D model
  /// after its opening line, say, or looking something up.
  public var isPausedMidAnswer: Bool { state == .speaking && speakerIdle && !helperDone }

  private let makeId: @Sendable () -> String

  // ---- facts about the current turn (all reset when a new turn starts) ----
  /// The ID of the live turn. A turn is live whenever the state is not idle.
  private var turnId = ""
  /// Which different lines the user has fully heard: this is what turn.cancel reports.
  private var linesHeard: Set<Int> = []
  /// turn.done has arrived: the helper has no more to say.
  private var helperDone = false
  /// True when no sound is playing or waiting to play. Becomes false when sound is handed to the
  /// speaker and true again on playbackFinished. Sound arriving after an early finish flips it back,
  /// which is how "the speaker ran dry between two lines" is told apart from "the answer is over".
  private var speakerIdle = true
  /// The line playing now, in case the first drawing comes after its line has started.
  private var playing: (line: Int, seconds: Double)?
  /// `closed` means the user closed the panel, so the rest of this turn's drawing is ignored.
  private var drawing = Drawing.none
  private enum Drawing { case none, open, closed }
  /// The user closed the panel during this answer (or after it), so its cards are not wanted.
  /// Unlike `drawing`, this stays set after the answer ends, until the next turn starts.
  private var panelClosed = false
  /// The answer ended by itself: everything was said and heard.
  private var answerIsOver = false
  /// Set when this turn's words answer a robot's question instead of asking the main agent.
  private var answering: RobotAnswer?
  /// A video to start when the answer is over. A later one replaces it.
  private var nextVideo: (id: VideoID, title: String)?
  /// The question this answer ends with. It is shown when the answer is over.
  private var nextQuestion: OpenQuestion?
  /// Pen lines that wait for their sentence to be spoken.
  private var canvasWaiting: [(line: Int, item: CanvasItem)] = []
  /// Each Order on the screen, with the line its first number came with. One more number shows with
  /// each later line.
  private var orders: [(id: String, line: Int)] = []
  /// A clicked card has finished, and Mitra still has to say what came of it. It waits while the
  /// user talks or another answer is going on, so it never cuts anyone off.
  private var cardToTell = false

  public init(makeId: @escaping @Sendable () -> String) {
    self.makeId = makeId
  }

  public mutating func handle(_ event: TurnEvent) -> [TurnEffect] {
    let wasDrawing = drawing == .open
    let oldTurn = turnId
    var effects = decide(event)
    // A turn can end in many ways. Checking here, once, means none of them can forget the drawing.
    if wasDrawing, state == .idle || turnId != oldTurn {
      drawing = .none
      effects.insert(.finishDrawing, at: 0)
    }
    if state == .idle || turnId != oldTurn {
      if answerIsOver, let nextVideo { effects.append(.playVideo(nextVideo.id, title: nextVideo.title)) }
      nextVideo = nil
      if answerIsOver, let nextQuestion { effects.append(.askQuestion(nextQuestion)) }
      nextQuestion = nil
      answerIsOver = false
    }
    if cardToTell, state == .idle { effects += tellAboutCard() }
    return effects
  }

  private mutating func decide(_ event: TurnEvent) -> [TurnEffect] {
    switch event {
    case .hotkey(let action, let answering): return handleHotkey(action, answering: answering)
    case .cardFinished:
      cardToTell = true
      return []
    case .escape:
      cardToTell = false  // Esc means quiet. The result still comes with the next question.
      return handleEscape()
    case .reply(let text):
      // The same beginning as a spoken turn, but the words are ready, so it goes straight to thinking.
      let effects = beginTurn(answering: nil)
      state = .thinking
      return effects + [.endQuestion, .send(.turnText(turnId: turnId, text: text))]
    case .stalled(let id):
      // A helper that hangs without stopping, or a speaker that went quiet without saying so, would
      // leave the notch thinking for good. End the turn as Esc would, and say why.
      guard id == turnId, state == .thinking || state == .speaking else { return [] }
      return handleEscape() + [.showMessage("That took too long, so I stopped. Try again.")]
    case .micAudio(let pcm):
      guard state == .listening else { return [] }
      return [.send(.turnAudio(turnId: turnId, pcm: pcm))]
    case .helper(let message): return handleHelper(message)
    case .walk(let report): return handleWalk(report)
    case .playbackStarted:
      if state == .thinking { state = .speaking }
      return []
    case .lineStarted(let line, let seconds):
      guard state != .idle else { return [] }
      playing = (line, seconds)
      var effects: [TurnEffect] = drawing == .open ? [.revealLine(line, seconds: seconds)] : []
      // The pen lines of this sentence, and of any before it, appear as it starts.
      let ready = canvasWaiting.filter { $0.line <= line }
      canvasWaiting.removeAll { $0.line <= line }
      for (first, item) in ready {
        effects.append(.drawCanvas(item))
        if item.kind == .order { orders.append((item.id, first)) }
      }
      for (id, first) in orders where line > first {
        effects.append(.revealOrder(id: id, count: line - first + 1))
      }
      return effects
    case .linePlayed(let line):
      if state != .idle { linesHeard.insert(line) }
      return []
    case .playbackFinished:
      speakerIdle = true
      finishIfOver()
      return []
    case .playbackFailed(let text):
      guard state == .thinking || state == .speaking else { return [] }
      var effects: [TurnEffect] = [.stopPlayback]
      if state == .thinking { effects.append(.discardMarks) }  // speaking: nothing left to discard
      effects.append(.send(.turnCancel(turnId: turnId, linesPlayed: linesHeard.count)))
      effects.append(.showMessage(text))
      state = .idle
      return effects
    case .helperStopped:
      guard state != .idle else { return [] }
      var effects = stopEverything()
      if state != .speaking { effects.append(.discardMarks) }
      effects.append(.showMessage("Something went wrong. Try again."))
      state = .idle
      return effects
    case .micFailed(let text):
      guard state == .listening else { return [] }
      state = .idle
      return [.stopMic, .discardMarks, .send(.turnCancel(turnId: turnId, linesPlayed: 0)), .showMessage(text)]
    case .screenReady(let id, let screen):
      // Only the live turn, and only once the user has finished talking. A late capture from an
      // interrupted turn has an old ID and is dropped here, so it can never reach the new question.
      guard state == .thinking, id == turnId else { return [] }
      return [.send(.turnScreen(turnId: id, screen: screen))]
    case .drawingClosed:
      // Also remembered after the answer, so a late photo is not sent to a panel the user closed.
      if state == .idle || drawing == .open { panelClosed = true }
      guard drawing == .open else { return [] }
      drawing = .closed
      return [.finishDrawing]
    }
  }

  // ---- hotkey and Esc ----

  private mutating func handleHotkey(_ action: HotkeyAction, answering robot: RobotAnswer?) -> [TurnEffect] {
    switch action {
    case .start:
      var effects = beginTurn(answering: robot)
      state = .listening
      effects.append(.startMic)
      // An answer to a robot needs no red marks and no picture of the screen.
      if robot == nil { effects.append(.startMarks) }
      effects.append(.send(.turnStart(turnId: turnId, jobId: robot?.id)))
      return effects

    case .commit:
      guard state == .listening else { return [] }
      state = .thinking
      if answering != nil { return [.stopMic, .send(.turnEnd(turnId: turnId))] }
      return [.stopMic, .send(.turnEnd(turnId: turnId)), .finishMarks(turnId: turnId)]

    case .cancel:
      return cancelListening()
    }
  }

  /// Ends the turn that is going on, if any, and resets every fact for a new one.
  private mutating func beginTurn(answering robot: RobotAnswer?) -> [TurnEffect] {
    var effects: [TurnEffect] = [.clearHighlights]
    if state != .idle {
      // Interrupting: end the old turn first, telling the helper how much was heard.
      if state == .listening { effects.append(.stopMic) }
      effects.append(.stopPlayback)
      effects.append(.send(.turnCancel(turnId: turnId, linesPlayed: linesHeard.count)))
      effects.append(.discardMarks)  // the old turn's marks and capture must not leak into the new one
    }
    resetForNewTurn()
    answering = robot
    return effects
  }

  /// A new ID, and every fact about the old turn forgotten.
  private mutating func resetForNewTurn() {
    turnId = makeId()
    linesHeard = []
    helperDone = false
    speakerIdle = true
    playing = nil
    canvasWaiting = []  // pen lines of an answer that was cut off
    orders = []
    drawing = .none
    panelClosed = false
  }

  private mutating func handleEscape() -> [TurnEffect] {
    switch state {
    case .idle: return [.clearHighlights]
    case .listening: return [.clearHighlights] + cancelListening()
    case .thinking, .speaking:
      // While speaking, the marks were already used, so only a thinking turn has any to discard.
      let discard: [TurnEffect] = state == .thinking ? [.discardMarks] : []
      state = .idle
      return [.clearHighlights, .stopPlayback] + discard + [.send(.turnCancel(turnId: turnId, linesPlayed: linesHeard.count))]
    }
  }

  /// The user did something during a walkthrough. The next step is a turn of its own.
  private mutating func handleWalk(_ report: WalkReport) -> [TurnEffect] {
    guard state != .listening else { return [] }
    var effects: [TurnEffect] = [.clearHighlights]
    if state != .idle {
      // An answer still going is about the step before. End it, as a hotkey start would.
      effects.append(.stopPlayback)
      if state == .thinking { effects.append(.discardMarks) }
      effects.append(.send(.turnCancel(turnId: turnId, linesPlayed: linesHeard.count)))
    }
    resetForNewTurn()
    answering = nil
    state = .thinking
    effects.append(.send(.walkNext(turnId: turnId, report)))
    return effects
  }

  /// A turn nobody asked for, straight to thinking. The pen and any walkthrough stay as they are. If
  /// a question has already told the helper's AI about the card, the helper answers turn.empty.
  private mutating func tellAboutCard() -> [TurnEffect] {
    cardToTell = false
    resetForNewTurn()
    answering = nil
    state = .thinking
    return [.send(.turnCard(turnId: turnId))]
  }

  /// Stops recording and throws the turn away, with no message.
  private mutating func cancelListening() -> [TurnEffect] {
    guard state == .listening else { return [] }
    state = .idle
    return [.stopMic, .discardMarks, .send(.turnCancel(turnId: turnId, linesPlayed: 0))]
  }

  // ---- messages from the helper ----

  private mutating func handleHelper(_ message: HelperMessage) -> [TurnEffect] {
    // A photo may come after the answer is over. Its turn is still `turnId` until the next one starts.
    if case .turnPhoto(let id, let number, let mime, let data) = message {
      guard id == turnId, !turnId.isEmpty, !panelClosed else { return [] }
      return [.showPhoto(number: number, mime: mime, data: data)]
    }

    // A walkthrough can end after its turn did, so this counts at any time.
    if case .walkEnd(let walkId, let reason) = message { return [.walkEnded(walkId: walkId, reason: reason)] }

    // Everything else: only the live turn's messages count. .ready has no turn at all.
    guard state != .idle else { return [] }

    switch message {
    case .ready:
      return []
    case .turnLocalScreen, .turnLocalTool, .turnVoiceGuide: return []  // Handled locally by the controller.
    case .turnCaption: return []  // Display only. Never starts an answer.
    case .turnTranscribed(let id):
      // The notch is already in "thinking". The words were heard, so an open question has its reply.
      return id == turnId ? [.endQuestion] : []
    case .turnQuestion(let id, let text, let options):
      guard id == turnId else { return [] }
      nextQuestion = OpenQuestion(text: text, options: options)
      return []
    case .turnSource(let id, let number, let url):
      guard id == turnId, !panelClosed else { return [] }
      return [.addSource(number: number, url: url)]
    case .turnMap(let id, let number, let placeIds):
      guard id == turnId, !panelClosed else { return [] }
      return [.drawMap(turnId: id, number: number, placeIds: placeIds)]
    case .turnPhoto:
      return []  // handled above, before the idle check
    case .videoPlay(let id, let video, let title):
      guard id == turnId else { return [] }
      nextVideo = (video, title)
      return []
    case .canvasDraw(let id, let line, let item):
      guard id == turnId else { return [] }
      // A Spot only names a place on the screen, and Keep only tells the layout what to leave
      // visible, so both are known at once. The rest waits for its sentence.
      if item.kind == .spot || item.kind == .keep || (playing.map { line <= $0.line } ?? false) {
        guard item.kind == .order else { return [.drawCanvas(item)] }
        // Its sentence is already playing, or a later one: as many numbers as the voice has reached.
        orders.removeAll { $0.id == item.id }
        orders.append((item.id, line))
        let reached = (playing?.line ?? line) - line + 1
        return [.drawCanvas(item)] + (reached > 1 ? [.revealOrder(id: item.id, count: reached)] : [])
      }
      canvasWaiting.append((line, item))
      return []
    case .widgetPlace(let id, let anchor, let besideVideo, let size):
      guard id == turnId, !panelClosed else { return [] }
      return [.placeWidgets(anchor, besideVideo: besideVideo, size)]
    case .notice, .placesFind, .placesCancel, .widgetUpdate, .jobs, .history, .appDo, .appCancel:
      return []  // AppController handles these itself. They don't change the turn.
    case .keyChecked, .voiceSample, .voiceSampleEnd:
      return []  // for the Settings window
    case .walkStep(let id, let step):
      guard id == turnId else { return [] }
      return [.watchWalk(step)]
    case .walkLook(let id, _):
      guard id == turnId, state == .thinking else { return [] }
      return [.lookForWalk(turnId: id)]
    case .walkEnd:
      return []  // handled above, before the idle check
    case .turnDrawing(let id, let line, let code):
      guard id == turnId, drawing != .closed else { return [] }
      if drawing == .open { return [.draw(line: line, code: code)] }
      drawing = .open
      var effects: [TurnEffect] = [.startDrawing, .draw(line: line, code: code)]
      if let playing { effects.append(.revealLine(playing.line, seconds: playing.seconds)) }
      return effects

    case .turnSpeech(let id, let line, let pcm, _):
      // Less than one 16-bit sample is no sound: the player drops it and would never say it finished.
      guard id == turnId, pcm.count >= 2 else { return [] }
      speakerIdle = false  // sound is now playing or queued
      return [.play(line: line, pcm: pcm)]
    case .turnSpeechEnd(let id, let line, _):
      guard id == turnId else { return [] }
      return [.endLine(line)]
    case .turnDone(let id):
      guard id == turnId else { return [] }
      helperDone = true
      finishIfOver()
      if let answering, state == .idle { return [.showMessage("Told \(answering.robot)")] }
      return []
    case .turnEmpty(let id):
      guard id == turnId else { return [] }
      // The mic could still be open if this arrives early; close it. Otherwise nothing to do.
      var effects: [TurnEffect] = []
      if state == .listening { effects.append(.stopMic) }
      if state != .speaking { effects.append(.discardMarks) }
      state = .idle
      return effects
    case .turnFailed(let id, let text):
      guard id == turnId else { return [] }
      var effects: [TurnEffect] = []
      if state == .listening { effects.append(.stopMic) }
      if !speakerIdle { effects.append(.stopPlayback) }
      // Marks are discarded right after the hardware stops and before any message goes out.
      if state != .speaking { effects.append(.discardMarks) }
      if !speakerIdle {
        // Some sound was sent but never heard. Say how much was heard, so the helper doesn't
        // remember telling the user things they missed.
        effects.append(.send(.turnCancel(turnId: turnId, linesPlayed: linesHeard.count)))
      }
      effects.append(.showMessage(text))
      state = .idle
      return effects
    }
  }

  // ---- shared pieces ----

  /// The turn is over once the helper is done AND the speaker has nothing left to play.
  /// Only a turn that is thinking or speaking can end this way (not one still being recorded).
  private mutating func finishIfOver() {
    if (state == .thinking || state == .speaking) && helperDone && speakerIdle {
      state = .idle
      answerIsOver = true
    }
  }

  /// Effects that stop whatever hardware work is running.
  private func stopEverything() -> [TurnEffect] {
    state == .listening ? [.stopMic, .stopPlayback] : [.stopPlayback]
  }
}
