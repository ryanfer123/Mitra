// The messages the app and the helper send each other, one line of JSON each.
//
//   app ── AppMessage ──▶ helper        "the user started talking", "here is some audio"
//   app ◀── HelperMessage ── helper     "play this sound", "the answer is finished"
//
// The TypeScript twin is helper/src/protocol.ts. Both are tested against protocol/examples.json,
// so change all three together.
//
// Swift could write the JSON for us, but not in this shape (a "type" field beside the others), so
// each enum has a small hand-written init(from:) and encode(to:).

import Foundation

/// API keys typed in Settings. A missing key may still come from the development .env file.
public struct ApiKeys: Codable, Equatable, Sendable {
  public var sarvam: String?
  public var fish: String?
  public var openai: String?
  public var anthropic: String?
  /// Brave Search, for news and anything recent. Everything else works without it.
  public var brave: String?

  public init(
    sarvam: String? = nil, fish: String? = nil, openai: String? = nil, anthropic: String? = nil, brave: String? = nil
  ) {
    self.sarvam = sarvam
    self.fish = fish
    self.openai = openai
    self.anthropic = anthropic
    self.brave = brave
  }
}

/// Why there are or aren't pictures of the screen.
public enum ScreenStatus: String, Codable, Sendable {
  case shown
  /// The user switched screen sharing off in Settings.
  case off
  /// macOS hasn't been told to allow Screen Recording.
  case notAllowed = "not_allowed"
  case failed
}

/// One picture of the screen.
public struct Snapshot: Codable, Equatable, Sendable {
  public var jpeg: Data
  /// Seconds since the keys went down. Only set if the user drew a red mark on this one.
  public var markedAt: Double?

  public init(jpeg: Data, markedAt: Double? = nil) {
    self.jpeg = jpeg
    self.markedAt = markedAt
  }
}

/// What was on screen while the user spoke.
public struct Screen: Equatable, Sendable {
  public var status: ScreenStatus
  /// The app in front. Nil when the user has hidden that app from us.
  public var app: String?
  /// In the order they were taken, at most five.
  public var images: [Snapshot]
  /// The text box the cursor was in when the keys went down, so the agent knows it can type there.
  public var textBox: TextBox?
  /// The windows on the captured display, front-most first, so the agent can judge what matters.
  public var windows: [ScreenWindow]?
  /// Mitra's own drawings, video and build cards that are open. Nil when there are none.
  public var widgets: [OpenWidget]?

  public init(
    status: ScreenStatus, app: String? = nil, images: [Snapshot] = [], textBox: TextBox? = nil,
    windows: [ScreenWindow]? = nil, widgets: [OpenWidget]? = nil
  ) {
    self.status = status
    self.app = app
    self.images = images
    self.textBox = textBox
    self.windows = windows
    self.widgets = widgets
  }
}

/// Visual style for an AI-drawn highlight directly on the live Mac display.
public enum ScreenMarkStyle: String, Codable, Equatable, Sendable {
  case ring
  case circle
  case arrow
  /// A long straight arrow for "scroll this way". Only the app makes these (WalkStep.shownMarks).
  case scrollDown = "scroll_down"
  case scrollUp = "scroll_up"
}

/// One highlight box/target in normalized 0..1000 coordinates (0,0 top-left of the captured display).
public struct ScreenMark: Codable, Equatable, Sendable {
  public var x: Double
  public var y: Double
  public var width: Double
  public var height: Double
  public var style: ScreenMarkStyle
  public var label: String?

  public init(
    x: Double, y: Double, width: Double, height: Double,
    style: ScreenMarkStyle = .ring, label: String? = nil
  ) {
    self.x = x
    self.y = y
    self.width = width
    self.height = height
    self.style = style
    self.label = label
  }
}

/// How big the AI wants this answer's widgets to be. The app turns it into points for the screen in use.
public enum WidgetSize: String, Codable, Equatable, Sendable {
  case small, medium, large
}

/// A spot on the captured display, in normalized 0..1000 coordinates (0,0 top-left), that the
/// answer's widgets should stand next to, such as the washing machine in a video.
public struct ScreenAnchor: Codable, Equatable, Sendable {
  public var x: Double
  public var y: Double
  public var width: Double
  public var height: Double

  public init(x: Double, y: Double, width: Double, height: Double) {
    self.x = x
    self.y = y
    self.width = width
    self.height = height
  }
}

/// Every field name used in any message.
private enum Field: String, CodingKey {
  case type, focus, turnId, pcm, line, linesPlayed, message, keys, model, fast, voiceId, status, app, images, code
  case region, city, learn, searchAgent, number, url, mime, data
  case id, queries, near, from, places, error, placeIds
  case videoId, title, action, marks
  case anchor, size, besideVideo
  case subtitle, state, rows, startedAt, finishedAt, updatedAt
  case jobs, button, text
  case jobId, textBox, summary
  case options, entries
  case item, windows, widgets
  case service, key, result
  case walkId, step, happened, at, front, why, goal, waitFor, words, reason
}

public enum AppMessage: Equatable, Sendable {
  /// region: the Mac's region, such as "IN". city: where the user lives, if they typed it in Settings.
  /// learn: whether Mitra learns about the user on its own after conversations (nil means yes).
  /// fast: whether spoken answers use the model's fast mode, at twice the price (nil means no).
  case configure(
    keys: ApiKeys, model: String, voiceId: String, region: String? = nil, city: String? = nil, learn: Bool? = nil,
    fast: Bool? = nil, searchAgent: String? = nil)
  /// jobId: these words answer that robot's question, and go to it instead of the main agent.
  case turnStart(turnId: String, jobId: String? = nil)
  /// About 100 ms of 16 kHz, 16-bit mono microphone sound.
  case turnAudio(turnId: String, pcm: Data)
  case turnEnd(turnId: String, focus: String? = nil)
  /// The user clicked an answer to Mitra's question, or typed one: a turn without the microphone.
  case turnText(turnId: String, text: String, focus: String? = nil)
  /// A clicked card has finished: Mitra says what came of it, without being asked.
  case turnCard(turnId: String)
  /// Delete the saved conversation.
  case historyClear
  case localHistory(id: String, turnId: String, summary: String, text: String)
  /// Start a fresh session: drop active context while keeping memory files and the Recent list.
  case sessionReset
  /// Sent once, a moment after turnEnd.
  case turnScreen(turnId: String, screen: Screen)
  /// linesPlayed: how many spoken lines the user heard, so only those are remembered.
  case turnCancel(turnId: String, linesPlayed: Int)
  /// The answer to placesFind with the same id.
  case placesFound(id: String, answer: PlacesAnswer)
  /// Settings > Accounts > Gmail > Disconnect: the helper signs out of Google and revokes Mitra's access.
  case googleDisconnect
  /// Settings: does this key work? Without a key, the one in use now. Answered by keyChecked.
  case keyCheck(id: String, service: KeyService, key: String? = nil)
  /// Settings: say one short sentence in this voice. Answered by voiceSample and voiceSampleEnd.
  case voiceTry(id: String, voiceId: String)
  /// A widget left the screen: a build card (the helper stops updating it), or "drawing" once the
  /// last window of the drawing closed (the AI stops talking about it).
  case widgetClosed(id: String)
  /// The user pressed a button on a robot in the dock.
  case jobDo(id: String, button: JobButton)
  /// The user answered a robot's question.
  case jobAnswer(id: String, text: String)
  /// The answer to appDo with the same id.
  case appDid(id: String, result: ActionResult)
  /// What became of a card that waited for the user's click. text: what a script or command printed.
  case appOutcome(summary: String, status: CardOutcome, text: String? = nil)
  /// The user did something during a walkthrough. A new turn, with no sound.
  case walkNext(turnId: String, WalkReport)
  /// The user ended the walkthrough on the Mac.
  case walkStop(walkId: String, why: WalkStopReason)
}

extension AppMessage: Codable {
  private enum Kind: String, Codable {
    case configure
    case turnStart = "turn.start"
    case turnAudio = "turn.audio"
    case turnEnd = "turn.end"
    case turnText = "turn.text"
    case turnCard = "turn.card"
    case localHistory = "history.local"
    case historyClear = "history.clear"
    case sessionReset = "session.reset"
    case turnScreen = "turn.screen"
    case turnCancel = "turn.cancel"
    case placesFound = "places.found"
    case widgetClosed = "widget.closed"
    case googleDisconnect = "google.disconnect"
    case keyCheck = "key.check"
    case voiceTry = "voice.try"
    case jobDo = "job.do"
    case jobAnswer = "job.answer"
    case appDid = "app.did"
    case appOutcome = "app.outcome"
    case walkNext = "walk.next"
    case walkStop = "walk.stop"
  }

  public init(from decoder: any Decoder) throws {
    let box = try decoder.container(keyedBy: Field.self)
    switch try box.decode(Kind.self, forKey: .type) {
    case .appDid:
      self = .appDid(
        id: try box.decode(String.self, forKey: .id),
        result: ActionResult(
          try box.decode(ActionStatus.self, forKey: .status), try box.decodeIfPresent(String.self, forKey: .text)))
    case .appOutcome:
      self = .appOutcome(
        summary: try box.decode(String.self, forKey: .summary), status: try box.decode(CardOutcome.self, forKey: .status),
        text: try box.decodeIfPresent(String.self, forKey: .text))
    case .walkNext:
      self = .walkNext(
        turnId: try box.decode(String.self, forKey: .turnId),
        WalkReport(
          walkId: try box.decode(String.self, forKey: .walkId), step: try box.decode(Int.self, forKey: .step),
          happened: try box.decode([WalkHappening].self, forKey: .happened),
          at: try box.decodeIfPresent(WalkPoint.self, forKey: .at),
          front: try box.decodeIfPresent(WalkFront.self, forKey: .front)))
    case .walkStop:
      self = .walkStop(
        walkId: try box.decode(String.self, forKey: .walkId), why: try box.decode(WalkStopReason.self, forKey: .why))
    case .widgetClosed:
      self = .widgetClosed(id: try box.decode(String.self, forKey: .id))
    case .googleDisconnect:
      self = .googleDisconnect
    case .keyCheck:
      self = .keyCheck(
        id: try box.decode(String.self, forKey: .id), service: try box.decode(KeyService.self, forKey: .service),
        key: try box.decodeIfPresent(String.self, forKey: .key))
    case .voiceTry:
      self = .voiceTry(id: try box.decode(String.self, forKey: .id), voiceId: try box.decode(String.self, forKey: .voiceId))
    case .jobDo:
      self = .jobDo(id: try box.decode(String.self, forKey: .id), button: try box.decode(JobButton.self, forKey: .button))
    case .jobAnswer:
      self = .jobAnswer(id: try box.decode(String.self, forKey: .id), text: try box.decode(String.self, forKey: .text))
    case .configure:
      self = .configure(
        keys: try box.decode(ApiKeys.self, forKey: .keys),
        model: try box.decode(String.self, forKey: .model),
        voiceId: try box.decode(String.self, forKey: .voiceId),
        region: try box.decodeIfPresent(String.self, forKey: .region),
        city: try box.decodeIfPresent(String.self, forKey: .city),
        learn: try box.decodeIfPresent(Bool.self, forKey: .learn),
        fast: try box.decodeIfPresent(Bool.self, forKey: .fast),
        searchAgent: try box.decodeIfPresent(String.self, forKey: .searchAgent))
    case .turnStart:
      self = .turnStart(
        turnId: try box.decode(String.self, forKey: .turnId), jobId: try box.decodeIfPresent(String.self, forKey: .jobId))
    case .turnAudio:
      self = .turnAudio(
        turnId: try box.decode(String.self, forKey: .turnId), pcm: try box.decode(Data.self, forKey: .pcm))
    case .turnEnd:
      self = .turnEnd(turnId: try box.decode(String.self, forKey: .turnId), focus: try box.decodeIfPresent(String.self, forKey: .focus))
    case .turnText:
      self = .turnText(turnId: try box.decode(String.self, forKey: .turnId), text: try box.decode(String.self, forKey: .text), focus: try box.decodeIfPresent(String.self, forKey: .focus))
    case .turnCard:
      self = .turnCard(turnId: try box.decode(String.self, forKey: .turnId))
    case .localHistory:
      self = .localHistory(id: try box.decode(String.self, forKey: .id),
                           turnId: try box.decode(String.self, forKey: .turnId),
                           summary: try box.decode(String.self, forKey: .summary),
                           text: try box.decode(String.self, forKey: .text))
    case .historyClear:
      self = .historyClear
    case .sessionReset:
      self = .sessionReset
    case .turnScreen:
      self = .turnScreen(
        turnId: try box.decode(String.self, forKey: .turnId),
        screen: Screen(
          status: try box.decode(ScreenStatus.self, forKey: .status),
          app: try box.decodeIfPresent(String.self, forKey: .app),
          images: try box.decode([Snapshot].self, forKey: .images),
          textBox: try box.decodeIfPresent(TextBox.self, forKey: .textBox),
          windows: try box.decodeIfPresent([ScreenWindow].self, forKey: .windows),
          widgets: try box.decodeIfPresent([OpenWidget].self, forKey: .widgets)))
    case .turnCancel:
      self = .turnCancel(
        turnId: try box.decode(String.self, forKey: .turnId),
        linesPlayed: try box.decode(Int.self, forKey: .linesPlayed))
    case .placesFound:
      self = .placesFound(
        id: try box.decode(String.self, forKey: .id),
        answer: PlacesAnswer(
          from: try box.decodeIfPresent(String.self, forKey: .from),
          places: try box.decodeIfPresent([FoundPlace].self, forKey: .places),
          error: try box.decodeIfPresent(PlacesProblem.self, forKey: .error)))
    }
  }

  public func encode(to encoder: any Encoder) throws {
    var box = encoder.container(keyedBy: Field.self)
    switch self {
    case .configure(let keys, let model, let voiceId, let region, let city, let learn, let fast, let searchAgent):
      try box.encode(Kind.configure, forKey: .type)
      try box.encode(keys, forKey: .keys)
      try box.encode(model, forKey: .model)
      try box.encode(voiceId, forKey: .voiceId)
      try box.encodeIfPresent(region, forKey: .region)
      try box.encodeIfPresent(city, forKey: .city)
      try box.encodeIfPresent(learn, forKey: .learn)
      try box.encodeIfPresent(fast, forKey: .fast)
      try box.encodeIfPresent(searchAgent, forKey: .searchAgent)
    case .turnStart(let turnId, let jobId):
      try box.encode(Kind.turnStart, forKey: .type)
      try box.encode(turnId, forKey: .turnId)
      try box.encodeIfPresent(jobId, forKey: .jobId)
    case .turnAudio(let turnId, let pcm):
      try box.encode(Kind.turnAudio, forKey: .type)
      try box.encode(turnId, forKey: .turnId)
      try box.encode(pcm, forKey: .pcm)  // JSONEncoder writes Data as base64 text
    case .turnEnd(let turnId, let focus):
      try box.encodeIfPresent(focus, forKey: .focus)
      try box.encode(Kind.turnEnd, forKey: .type)
      try box.encode(turnId, forKey: .turnId)
    case .turnText(let turnId, let text, let focus):
      try box.encodeIfPresent(focus, forKey: .focus)
      try box.encode(Kind.turnText, forKey: .type)
      try box.encode(turnId, forKey: .turnId)
      try box.encode(text, forKey: .text)
    case .turnCard(let turnId):
      try box.encode(Kind.turnCard, forKey: .type)
      try box.encode(turnId, forKey: .turnId)
    case .localHistory(let id, let turnId, let summary, let text):
      try box.encode(Kind.localHistory, forKey: .type)
      try box.encode(id, forKey: .id)
      try box.encode(turnId, forKey: .turnId)
      try box.encode(summary, forKey: .summary)
      try box.encode(text, forKey: .text)
    case .historyClear:
      try box.encode(Kind.historyClear, forKey: .type)
    case .sessionReset:
      try box.encode(Kind.sessionReset, forKey: .type)
    case .turnScreen(let turnId, let screen):
      try box.encode(Kind.turnScreen, forKey: .type)
      try box.encode(turnId, forKey: .turnId)
      try box.encode(screen.status, forKey: .status)
      try box.encodeIfPresent(screen.app, forKey: .app)
      try box.encode(screen.images, forKey: .images)
      try box.encodeIfPresent(screen.textBox, forKey: .textBox)
      try box.encodeIfPresent(screen.windows, forKey: .windows)
      try box.encodeIfPresent(screen.widgets, forKey: .widgets)
    case .turnCancel(let turnId, let linesPlayed):
      try box.encode(Kind.turnCancel, forKey: .type)
      try box.encode(turnId, forKey: .turnId)
      try box.encode(linesPlayed, forKey: .linesPlayed)
    case .placesFound(let id, let answer):
      try box.encode(Kind.placesFound, forKey: .type)
      try box.encode(id, forKey: .id)
      try box.encodeIfPresent(answer.from, forKey: .from)
      try box.encodeIfPresent(answer.places, forKey: .places)
      try box.encodeIfPresent(answer.error, forKey: .error)
    case .googleDisconnect:
      try box.encode(Kind.googleDisconnect, forKey: .type)
    case .keyCheck(let id, let service, let key):
      try box.encode(Kind.keyCheck, forKey: .type)
      try box.encode(id, forKey: .id)
      try box.encode(service, forKey: .service)
      try box.encodeIfPresent(key, forKey: .key)
    case .voiceTry(let id, let voiceId):
      try box.encode(Kind.voiceTry, forKey: .type)
      try box.encode(id, forKey: .id)
      try box.encode(voiceId, forKey: .voiceId)
    case .widgetClosed(let id):
      try box.encode(Kind.widgetClosed, forKey: .type)
      try box.encode(id, forKey: .id)
    case .jobDo(let id, let button):
      try box.encode(Kind.jobDo, forKey: .type)
      try box.encode(id, forKey: .id)
      try box.encode(button, forKey: .button)
    case .jobAnswer(let id, let text):
      try box.encode(Kind.jobAnswer, forKey: .type)
      try box.encode(id, forKey: .id)
      try box.encode(text, forKey: .text)
    case .appDid(let id, let result):
      try box.encode(Kind.appDid, forKey: .type)
      try box.encode(id, forKey: .id)
      try box.encode(result.status, forKey: .status)
      try box.encodeIfPresent(result.text, forKey: .text)
    case .appOutcome(let summary, let status, let text):
      try box.encode(Kind.appOutcome, forKey: .type)
      try box.encode(summary, forKey: .summary)
      try box.encode(status, forKey: .status)
      try box.encodeIfPresent(text, forKey: .text)
    case .walkNext(let turnId, let report):
      try box.encode(Kind.walkNext, forKey: .type)
      try box.encode(turnId, forKey: .turnId)
      try box.encode(report.walkId, forKey: .walkId)
      try box.encode(report.step, forKey: .step)
      try box.encode(report.happened, forKey: .happened)
      try box.encodeIfPresent(report.at, forKey: .at)
      try box.encodeIfPresent(report.front, forKey: .front)
    case .walkStop(let walkId, let why):
      try box.encode(Kind.walkStop, forKey: .type)
      try box.encode(walkId, forKey: .walkId)
      try box.encode(why, forKey: .why)
    }
  }
}

public enum HelperMessage: Equatable, Sendable {
  case ready
  /// The answer to keyCheck with the same id.
  case keyChecked(id: String, result: KeyResult)
  /// A piece of the sound for voiceTry with the same id, at 24 kHz.
  case voiceSample(id: String, pcm: Data)
  /// No more sound for that sample. message: what went wrong, if it didn't work.
  case voiceSampleEnd(id: String, message: String? = nil)
  case turnVoiceGuide(turnId: String)
  case turnLocalScreen(turnId: String, text: String)
  case turnLocalTool(turnId: String, text: String)
  case turnCaption(turnId: String, text: String)
  case turnTranscribed(turnId: String)
  /// A piece of one spoken line at 24 kHz. A line usually arrives in many pieces.
  case turnSpeech(turnId: String, line: Int, pcm: Data, text: String? = nil)
  /// No more sound for this line. `text` is its words, for the captions of a clip (Take.swift).
  case turnSpeechEnd(turnId: String, line: Int, text: String? = nil)
  /// One statement of the 3D drawing, such as a part or a label. It appears while `line` is spoken.
  case turnDrawing(turnId: String, line: Int, code: String)
  /// Where card `number` leads. Opened only when the user clicks that card.
  case turnSource(turnId: String, number: Int, url: String)
  /// The picture for card `number`. It may come long after the card, or never.
  case turnPhoto(turnId: String, number: Int, mime: String, data: Data)
  /// Draw a map of these places, with pins numbered in this order. It becomes the photo of card `number`.
  case turnMap(turnId: String, number: Int, placeIds: [String])
  /// Find places with Apple's maps. One query gives up to 5 places, and several give the best match of
  /// each. Without `near`, search around the user.
  case placesFind(id: String, queries: [String], near: String?)
  /// Nobody waits for this answer any more.
  case placesCancel(id: String)
  /// Play this YouTube video in its own window, once the answer has been spoken.
  case videoPlay(turnId: String, VideoID, title: String)
  /// One line of the red pen (see Canvas.swift). It appears while `line` is spoken.
  case canvasDraw(turnId: String, line: Int, item: CanvasItem)
  /// Put this answer's widgets next to `anchor` (if any), or next to the video window, at this size.
  case widgetPlace(turnId: String, anchor: ScreenAnchor?, besideVideo: Bool = false, size: WidgetSize)
  /// A live widget, such as a build, that keeps changing after the answer. It belongs to no turn.
  case widgetUpdate(LiveWidget)
  /// Every background robot, after each change.
  case jobs([JobView])
  /// What was said so far, newest first.
  case history([ConversationEntry])
  /// The answer ends with this question. The notch keeps it until the user replies.
  case turnQuestion(turnId: String, text: String, options: [String])
  /// Do something on the Mac. The app decides whether it runs, waits for a click, or is refused.
  case appDo(id: String, turnId: String, action: AppAction)
  /// Nobody waits for that action any more. If it hasn't started, it never will.
  case appCancel(id: String)
  /// Circle the next step of a walkthrough and watch what the user does.
  case walkStep(turnId: String, WalkStep)
  /// Take one picture of the walkthrough's display and send it as turn.screen for this turn.
  case walkLook(turnId: String, walkId: String)
  /// The walkthrough is over. It belongs to no turn, because it can end after its turn did.
  case walkEnd(walkId: String, reason: WalkEndReason)
  /// One short sentence for the notch, such as "Can't reach Sarvam. Using your Mac's voice." It
  /// belongs to no turn, and an answer that is going on just carries on.
  case notice(message: String)
  case turnDone(turnId: String)
  /// Nothing was said.
  case turnEmpty(turnId: String)
  /// message is ready to show to the user as it is.
  case turnFailed(turnId: String, message: String)
}

extension HelperMessage: Codable {
  private enum Kind: String, Codable {
    case ready
    case keyChecked = "key.checked"
    case voiceSample = "voice.sample"
    case voiceSampleEnd = "voice.sampleEnd"
    case turnVoiceGuide = "turn.voiceGuide"
    case turnLocalScreen = "turn.localScreen"
    case turnLocalTool = "turn.localTool"
    case turnCaption = "turn.caption"
    case turnTranscribed = "turn.transcribed"
    case turnSpeech = "turn.speech"
    case turnSpeechEnd = "turn.speechEnd"
    case turnDrawing = "turn.drawing"
    case turnSource = "turn.source"
    case turnPhoto = "turn.photo"
    case turnMap = "turn.map"
    case placesFind = "places.find"
    case placesCancel = "places.cancel"
    case videoPlay = "video.play"
    case canvasDraw = "canvas.draw"
    case widgetPlace = "widget.place"
    case widgetUpdate = "widget.update"
    case jobs
    case history
    case turnQuestion = "turn.question"
    case appDo = "app.do"
    case appCancel = "app.cancel"
    case walkStep = "walk.step"
    case walkLook = "walk.look"
    case walkEnd = "walk.end"
    case notice
    case turnDone = "turn.done"
    case turnEmpty = "turn.empty"
    case turnFailed = "turn.failed"
  }

  public init(from decoder: any Decoder) throws {
    let box = try decoder.container(keyedBy: Field.self)
    let kind = try box.decode(Kind.self, forKey: .type)
    switch kind {  // These don't belong to a turn, so they have no turnId.
    case .ready:
      self = .ready
      return
    case .keyChecked:
      self = .keyChecked(
        id: try box.decode(String.self, forKey: .id), result: try box.decode(KeyResult.self, forKey: .result))
      return
    case .voiceSample:
      self = .voiceSample(id: try box.decode(String.self, forKey: .id), pcm: try box.decode(Data.self, forKey: .pcm))
      return
    case .voiceSampleEnd:
      self = .voiceSampleEnd(
        id: try box.decode(String.self, forKey: .id), message: try box.decodeIfPresent(String.self, forKey: .message))
      return
    case .notice:
      self = .notice(message: try box.decode(String.self, forKey: .message))
      return
    case .placesFind:
      self = .placesFind(
        id: try box.decode(String.self, forKey: .id), queries: try box.decode([String].self, forKey: .queries),
        near: try box.decodeIfPresent(String.self, forKey: .near))
      return
    case .placesCancel:
      self = .placesCancel(id: try box.decode(String.self, forKey: .id))
      return
    case .widgetUpdate:
      self = .widgetUpdate(
        LiveWidget(
          id: try box.decode(String.self, forKey: .id), title: try box.decode(String.self, forKey: .title),
          subtitle: try box.decodeIfPresent(String.self, forKey: .subtitle),
          state: try box.decode(LiveState.self, forKey: .state), rows: try box.decode([LiveRow].self, forKey: .rows),
          url: try box.decodeIfPresent(String.self, forKey: .url),
          startedAt: try box.decodeIfPresent(String.self, forKey: .startedAt),
          finishedAt: try box.decodeIfPresent(String.self, forKey: .finishedAt),
          updatedAt: try box.decode(String.self, forKey: .updatedAt)))
      return
    case .jobs:
      self = .jobs(try box.decode([JobView].self, forKey: .jobs))
      return
    case .history:
      self = .history(try box.decode([ConversationEntry].self, forKey: .entries))
      return
    case .appCancel:
      self = .appCancel(id: try box.decode(String.self, forKey: .id))
      return
    case .walkEnd:
      self = .walkEnd(
        walkId: try box.decode(String.self, forKey: .walkId), reason: try box.decode(WalkEndReason.self, forKey: .reason))
      return
    default: break
    }
    let turnId = try box.decode(String.self, forKey: .turnId)
    switch kind {
    case .ready, .keyChecked, .voiceSample, .voiceSampleEnd, .notice, .placesFind, .placesCancel, .widgetUpdate, .jobs, .history, .appCancel, .walkEnd:
      preconditionFailure("handled above")
    case .turnQuestion:
      self = .turnQuestion(
        turnId: turnId, text: try box.decode(String.self, forKey: .text),
        options: try box.decode([String].self, forKey: .options))
    case .walkStep:
      self = .walkStep(
        turnId: turnId,
        WalkStep(
          walkId: try box.decode(String.self, forKey: .walkId), step: try box.decode(Int.self, forKey: .step),
          goal: try box.decode(String.self, forKey: .goal), marks: try box.decode([ScreenMark].self, forKey: .marks),
          waitFor: try box.decode(WalkWait.self, forKey: .waitFor),
          words: try box.decodeIfPresent(String.self, forKey: .words)))
    case .walkLook:
      self = .walkLook(turnId: turnId, walkId: try box.decode(String.self, forKey: .walkId))
    case .appDo:
      self = .appDo(
        id: try box.decode(String.self, forKey: .id), turnId: turnId, action: try box.decode(AppAction.self, forKey: .action))
    case .turnVoiceGuide: self = .turnVoiceGuide(turnId: turnId)
    case .turnLocalScreen: self = .turnLocalScreen(turnId: turnId, text: try box.decode(String.self, forKey: .text))
    case .turnLocalTool: self = .turnLocalTool(turnId: turnId, text: try box.decode(String.self, forKey: .text))
    case .turnCaption: self = .turnCaption(turnId: turnId, text: try box.decode(String.self, forKey: .text))
    case .turnTranscribed: self = .turnTranscribed(turnId: turnId)
    case .turnSpeech:
      self = .turnSpeech(
        turnId: turnId, line: try box.decode(Int.self, forKey: .line), pcm: try box.decode(Data.self, forKey: .pcm), text: try box.decodeIfPresent(String.self, forKey: .text))
    case .turnSpeechEnd:
      self = .turnSpeechEnd(
        turnId: turnId, line: try box.decode(Int.self, forKey: .line), text: try box.decodeIfPresent(String.self, forKey: .text))
    case .turnDrawing:
      self = .turnDrawing(
        turnId: turnId, line: try box.decode(Int.self, forKey: .line), code: try box.decode(String.self, forKey: .code))
    case .turnSource:
      self = .turnSource(
        turnId: turnId, number: try box.decode(Int.self, forKey: .number), url: try box.decode(String.self, forKey: .url))
    case .turnPhoto:
      self = .turnPhoto(
        turnId: turnId, number: try box.decode(Int.self, forKey: .number),
        mime: try box.decode(String.self, forKey: .mime), data: try box.decode(Data.self, forKey: .data))
    case .turnMap:
      self = .turnMap(
        turnId: turnId, number: try box.decode(Int.self, forKey: .number),
        placeIds: try box.decode([String].self, forKey: .placeIds))
    case .videoPlay:
      self = .videoPlay(
        turnId: turnId, try box.decode(VideoID.self, forKey: .videoId), title: try box.decode(String.self, forKey: .title))
    case .canvasDraw:
      self = .canvasDraw(
        turnId: turnId, line: try box.decode(Int.self, forKey: .line), item: try box.decode(CanvasItem.self, forKey: .item))
    case .widgetPlace:
      self = .widgetPlace(
        turnId: turnId, anchor: try box.decodeIfPresent(ScreenAnchor.self, forKey: .anchor),
        besideVideo: try box.decodeIfPresent(Bool.self, forKey: .besideVideo) ?? false,
        size: try box.decode(WidgetSize.self, forKey: .size))
    case .turnDone: self = .turnDone(turnId: turnId)
    case .turnEmpty: self = .turnEmpty(turnId: turnId)
    case .turnFailed: self = .turnFailed(turnId: turnId, message: try box.decode(String.self, forKey: .message))
    }
  }

  public func encode(to encoder: any Encoder) throws {
    var box = encoder.container(keyedBy: Field.self)
    func start(_ kind: Kind, _ turnId: String?) throws {
      try box.encode(kind, forKey: .type)
      try box.encodeIfPresent(turnId, forKey: .turnId)
    }
    switch self {
    case .ready: try start(.ready, nil)
    case .keyChecked(let id, let result):
      try start(.keyChecked, nil)
      try box.encode(id, forKey: .id)
      try box.encode(result, forKey: .result)
    case .voiceSample(let id, let pcm):
      try start(.voiceSample, nil)
      try box.encode(id, forKey: .id)
      try box.encode(pcm, forKey: .pcm)
    case .voiceSampleEnd(let id, let message):
      try start(.voiceSampleEnd, nil)
      try box.encode(id, forKey: .id)
      try box.encodeIfPresent(message, forKey: .message)
    case .notice(let message):
      try start(.notice, nil)
      try box.encode(message, forKey: .message)
    case .turnVoiceGuide(let id): try start(.turnVoiceGuide, id)
    case .turnLocalScreen(let turnId, let text):
      try start(.turnLocalScreen, turnId)
      try box.encode(text, forKey: .text)
    case .turnLocalTool(let turnId, let text):
      try start(.turnLocalTool, turnId)
      try box.encode(text, forKey: .text)
    case .turnCaption(let turnId, let text):
      try start(.turnCaption, turnId)
      try box.encode(text, forKey: .text)
    case .turnTranscribed(let turnId): try start(.turnTranscribed, turnId)
    case .turnSpeech(let turnId, let line, let pcm, let text):
      try start(.turnSpeech, turnId)
      try box.encodeIfPresent(text, forKey: .text)
      try box.encode(line, forKey: .line)
      try box.encode(pcm, forKey: .pcm)
    case .turnSpeechEnd(let turnId, let line, let text):
      try start(.turnSpeechEnd, turnId)
      try box.encode(line, forKey: .line)
      try box.encodeIfPresent(text, forKey: .text)
    case .turnDrawing(let turnId, let line, let code):
      try start(.turnDrawing, turnId)
      try box.encode(line, forKey: .line)
      try box.encode(code, forKey: .code)
    case .turnSource(let turnId, let number, let url):
      try start(.turnSource, turnId)
      try box.encode(number, forKey: .number)
      try box.encode(url, forKey: .url)
    case .turnPhoto(let turnId, let number, let mime, let data):
      try start(.turnPhoto, turnId)
      try box.encode(number, forKey: .number)
      try box.encode(mime, forKey: .mime)
      try box.encode(data, forKey: .data)
    case .turnMap(let turnId, let number, let placeIds):
      try start(.turnMap, turnId)
      try box.encode(number, forKey: .number)
      try box.encode(placeIds, forKey: .placeIds)
    case .placesFind(let id, let queries, let near):
      try start(.placesFind, nil)
      try box.encode(id, forKey: .id)
      try box.encode(queries, forKey: .queries)
      try box.encodeIfPresent(near, forKey: .near)
    case .placesCancel(let id):
      try start(.placesCancel, nil)
      try box.encode(id, forKey: .id)
    case .widgetUpdate(let widget):
      try start(.widgetUpdate, nil)
      try box.encode(widget.id, forKey: .id)
      try box.encode(widget.title, forKey: .title)
      try box.encodeIfPresent(widget.subtitle, forKey: .subtitle)
      try box.encode(widget.state, forKey: .state)
      try box.encode(widget.rows, forKey: .rows)
      try box.encodeIfPresent(widget.url, forKey: .url)
      try box.encodeIfPresent(widget.startedAt, forKey: .startedAt)
      try box.encodeIfPresent(widget.finishedAt, forKey: .finishedAt)
      try box.encode(widget.updatedAt, forKey: .updatedAt)
    case .jobs(let jobs):
      try start(.jobs, nil)
      try box.encode(jobs, forKey: .jobs)
    case .history(let entries):
      try start(.history, nil)
      try box.encode(entries, forKey: .entries)
    case .turnQuestion(let turnId, let text, let options):
      try start(.turnQuestion, turnId)
      try box.encode(text, forKey: .text)
      try box.encode(options, forKey: .options)
    case .appDo(let id, let turnId, let action):
      try start(.appDo, turnId)
      try box.encode(id, forKey: .id)
      try box.encode(action, forKey: .action)
    case .appCancel(let id):
      try start(.appCancel, nil)
      try box.encode(id, forKey: .id)
    case .walkStep(let turnId, let step):
      try start(.walkStep, turnId)
      try box.encode(step.walkId, forKey: .walkId)
      try box.encode(step.step, forKey: .step)
      try box.encode(step.goal, forKey: .goal)
      try box.encode(step.marks, forKey: .marks)
      try box.encode(step.waitFor, forKey: .waitFor)
      try box.encodeIfPresent(step.words, forKey: .words)
    case .walkLook(let turnId, let walkId):
      try start(.walkLook, turnId)
      try box.encode(walkId, forKey: .walkId)
    case .walkEnd(let walkId, let reason):
      try start(.walkEnd, nil)
      try box.encode(walkId, forKey: .walkId)
      try box.encode(reason, forKey: .reason)
    case .videoPlay(let turnId, let video, let title):
      try start(.videoPlay, turnId)
      try box.encode(video, forKey: .videoId)
      try box.encode(title, forKey: .title)
    case .canvasDraw(let turnId, let line, let item):
      try start(.canvasDraw, turnId)
      try box.encode(line, forKey: .line)
      try box.encode(item, forKey: .item)
    case .widgetPlace(let turnId, let anchor, let besideVideo, let size):
      try start(.widgetPlace, turnId)
      try box.encodeIfPresent(anchor, forKey: .anchor)
      if besideVideo { try box.encode(true, forKey: .besideVideo) }
      try box.encode(size, forKey: .size)
    case .turnDone(let turnId): try start(.turnDone, turnId)
    case .turnEmpty(let turnId): try start(.turnEmpty, turnId)
    case .turnFailed(let turnId, let message):
      try start(.turnFailed, turnId)
      try box.encode(message, forKey: .message)
    }
  }
}
