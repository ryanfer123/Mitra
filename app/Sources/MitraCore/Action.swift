// Things the helper can ask the app to do on the Mac: type text, open or quit an app, open a website,
// play a song, control the music, set the volume.
//
// Where it fits: the helper sends app.do with one of these (Messages.swift). ActionPolicy.swift decides
// whether it runs at once, needs the user's click on a card, or is refused, and the app's ActionRunner
// carries it out. The helper only ever asks; it never says whether something is safe.
//
// The TypeScript twin is the `action` union of app.do in helper/src/protocol.ts.

import Foundation

public enum MusicCommand: String, Codable, Equatable, Sendable {
  case play, pause, next, previous, what
}

public enum AppAction: Equatable, Sendable {
  /// Type where the cursor is. Never presses Enter or Send.
  case type(text: String)
  case openApp(name: String)
  /// Always asks first, because work that isn't saved could be lost.
  case quitApp(name: String)
  /// named: the helper heard the user say this site's name this turn (the model can't set it).
  case openSite(url: String, named: Bool = false)
  /// A Spotify track, by its 22-letter ID. The title is only for the user to read.
  case playTrack(trackId: String, title: String)
  case music(MusicCommand)
  case volume(percent: Int)
  /// Put up to four windows in place, such as Chrome on the left and Notion on the right.
  case windows([WindowMove])
  /// Close, move or resize Mitra's own widgets, or pause and resume its video (WidgetControl.swift).
  case widgets(WidgetChange)
  /// Times are local, such as "2026-12-20T18:00". A date alone means all day (PlannerText.swift).
  case reminder(title: String, at: String?)
  case event(title: String, from: String, to: String?, place: String?)
  case note(title: String, text: String)
  case meeting(title: String, from: String, to: String?, place: String?, task: String, minutesBefore: Int)
  case mailDraft(subject: String, text: String, recipient: String?)
  case readCalendar(from: String, to: String)
  case readReminders
  /// Browser tabs: list them, switch to one, close one (closing asks first).
  case tabs
  case goToTab(query: String)
  case closeTab(query: String)
  /// An AppleScript the AI wrote. Checked (ScriptCheck.swift), shown, and run only after a click.
  case script(about: String, script: String)
  /// A program and its arguments, never a shell line (CommandCheck.swift).
  case command(program: String, arguments: [String], folder: String?)
}

public struct WindowMove: Codable, Equatable, Sendable {
  public var app: String
  public var spot: WindowSpot

  public init(app: String, spot: WindowSpot) {
    self.app = app
    self.spot = spot
  }
}

extension AppAction: Codable {
  private enum Key: String, CodingKey {
    case kind, text, name, url, named, trackId, title, command, percent
    case moves, at, from, to, place, query, about, script, program, arguments, folder
    case task, minutesBefore, subject, recipient
  }
  private enum Kind: String, Codable {
    case type, openApp, quitApp, openSite, playTrack, music, volume
    case windows, widgets, reminder, event, note, meeting, mailDraft, readCalendar, readReminders, tabs, goToTab, closeTab, script, command
  }

  public init(from decoder: any Decoder) throws {
    let box = try decoder.container(keyedBy: Key.self)
    switch try box.decode(Kind.self, forKey: .kind) {
    case .type: self = .type(text: try box.decode(String.self, forKey: .text))
    case .openApp: self = .openApp(name: try box.decode(String.self, forKey: .name))
    case .quitApp: self = .quitApp(name: try box.decode(String.self, forKey: .name))
    case .openSite:
      self = .openSite(url: try box.decode(String.self, forKey: .url), named: try box.decodeIfPresent(Bool.self, forKey: .named) ?? false)
    case .playTrack:
      self = .playTrack(trackId: try box.decode(String.self, forKey: .trackId), title: try box.decode(String.self, forKey: .title))
    case .music: self = .music(try box.decode(MusicCommand.self, forKey: .command))
    case .volume: self = .volume(percent: try box.decode(Int.self, forKey: .percent))
    case .windows: self = .windows(try box.decode([WindowMove].self, forKey: .moves))
    case .widgets: self = .widgets(try WidgetChange(from: decoder))
    case .reminder:
      self = .reminder(title: try box.decode(String.self, forKey: .title), at: try box.decodeIfPresent(String.self, forKey: .at))
    case .event:
      self = .event(
        title: try box.decode(String.self, forKey: .title), from: try box.decode(String.self, forKey: .from),
        to: try box.decodeIfPresent(String.self, forKey: .to), place: try box.decodeIfPresent(String.self, forKey: .place))
    case .meeting:
      self = .meeting(
        title: try box.decode(String.self, forKey: .title), from: try box.decode(String.self, forKey: .from),
        to: try box.decodeIfPresent(String.self, forKey: .to), place: try box.decodeIfPresent(String.self, forKey: .place),
        task: try box.decode(String.self, forKey: .task), minutesBefore: try box.decode(Int.self, forKey: .minutesBefore))
    case .mailDraft:
      self = .mailDraft(
        subject: try box.decode(String.self, forKey: .subject), text: try box.decode(String.self, forKey: .text),
        recipient: try box.decodeIfPresent(String.self, forKey: .recipient))
    case .note: self = .note(title: try box.decode(String.self, forKey: .title), text: try box.decode(String.self, forKey: .text))
    case .readCalendar:
      self = .readCalendar(from: try box.decode(String.self, forKey: .from), to: try box.decode(String.self, forKey: .to))
    case .readReminders: self = .readReminders
    case .tabs: self = .tabs
    case .goToTab: self = .goToTab(query: try box.decode(String.self, forKey: .query))
    case .closeTab: self = .closeTab(query: try box.decode(String.self, forKey: .query))
    case .script: self = .script(about: try box.decode(String.self, forKey: .about), script: try box.decode(String.self, forKey: .script))
    case .command:
      self = .command(
        program: try box.decode(String.self, forKey: .program), arguments: try box.decode([String].self, forKey: .arguments),
        folder: try box.decodeIfPresent(String.self, forKey: .folder))
    }
  }

  public func encode(to encoder: any Encoder) throws {
    var box = encoder.container(keyedBy: Key.self)
    switch self {
    case .type(let text):
      try box.encode(Kind.type, forKey: .kind)
      try box.encode(text, forKey: .text)
    case .openApp(let name):
      try box.encode(Kind.openApp, forKey: .kind)
      try box.encode(name, forKey: .name)
    case .quitApp(let name):
      try box.encode(Kind.quitApp, forKey: .kind)
      try box.encode(name, forKey: .name)
    case .openSite(let url, let named):
      try box.encode(Kind.openSite, forKey: .kind)
      try box.encode(url, forKey: .url)
      if named { try box.encode(true, forKey: .named) }
    case .playTrack(let trackId, let title):
      try box.encode(Kind.playTrack, forKey: .kind)
      try box.encode(trackId, forKey: .trackId)
      try box.encode(title, forKey: .title)
    case .music(let command):
      try box.encode(Kind.music, forKey: .kind)
      try box.encode(command, forKey: .command)
    case .volume(let percent):
      try box.encode(Kind.volume, forKey: .kind)
      try box.encode(percent, forKey: .percent)
    case .windows(let moves):
      try box.encode(Kind.windows, forKey: .kind)
      try box.encode(moves, forKey: .moves)
    case .widgets(let change):
      try box.encode(Kind.widgets, forKey: .kind)
      try change.encode(to: encoder)  // its fields stand beside `kind`
    case .reminder(let title, let at):
      try box.encode(Kind.reminder, forKey: .kind)
      try box.encode(title, forKey: .title)
      try box.encodeIfPresent(at, forKey: .at)
    case .event(let title, let from, let to, let place):
      try box.encode(Kind.event, forKey: .kind)
      try box.encode(title, forKey: .title)
      try box.encode(from, forKey: .from)
      try box.encodeIfPresent(to, forKey: .to)
      try box.encodeIfPresent(place, forKey: .place)
    case .meeting(let title, let from, let to, let place, let task, let minutesBefore):
      try box.encode(Kind.meeting, forKey: .kind)
      try box.encode(title, forKey: .title)
      try box.encode(from, forKey: .from)
      try box.encodeIfPresent(to, forKey: .to)
      try box.encodeIfPresent(place, forKey: .place)
      try box.encode(task, forKey: .task)
      try box.encode(minutesBefore, forKey: .minutesBefore)
    case .mailDraft(let subject, let text, let recipient):
      try box.encode(Kind.mailDraft, forKey: .kind)
      try box.encode(subject, forKey: .subject)
      try box.encode(text, forKey: .text)
      try box.encodeIfPresent(recipient, forKey: .recipient)
    case .note(let title, let text):
      try box.encode(Kind.note, forKey: .kind)
      try box.encode(title, forKey: .title)
      try box.encode(text, forKey: .text)
    case .readCalendar(let from, let to):
      try box.encode(Kind.readCalendar, forKey: .kind)
      try box.encode(from, forKey: .from)
      try box.encode(to, forKey: .to)
    case .readReminders: try box.encode(Kind.readReminders, forKey: .kind)
    case .tabs: try box.encode(Kind.tabs, forKey: .kind)
    case .goToTab(let query):
      try box.encode(Kind.goToTab, forKey: .kind)
      try box.encode(query, forKey: .query)
    case .closeTab(let query):
      try box.encode(Kind.closeTab, forKey: .kind)
      try box.encode(query, forKey: .query)
    case .script(let about, let script):
      try box.encode(Kind.script, forKey: .kind)
      try box.encode(about, forKey: .about)
      try box.encode(script, forKey: .script)
    case .command(let program, let arguments, let folder):
      try box.encode(Kind.command, forKey: .kind)
      try box.encode(program, forKey: .program)
      try box.encode(arguments, forKey: .arguments)
      try box.encodeIfPresent(folder, forKey: .folder)
    }
  }
}

/// How an action went, for app.did. The helper turns each into one plain sentence for the AI.
public enum ActionStatus: String, Codable, Equatable, Sendable {
  case done
  /// A card on screen waits for the user's click. What becomes of it comes later, as app.outcome.
  case waiting
  case refused
  /// macOS doesn't allow it yet, such as Accessibility or Automation in System Settings.
  case notAllowed = "not_allowed"
  case notFound = "not_found"
  case failed
}

/// What became of a card that waited for the user's click.
public enum CardOutcome: String, Codable, Equatable, Sendable {
  case done, cancelled, expired, failed
}

public struct ActionResult: Equatable, Sendable {
  public var status: ActionStatus
  /// Extra words for the AI, such as the song that is playing. At most 4000 characters.
  public var text: String?

  public init(_ status: ActionStatus, _ text: String? = nil) {
    self.status = status
    self.text = text.map { String(decoding: $0.utf16.prefix(4000), as: UTF16.self) }
  }
}
