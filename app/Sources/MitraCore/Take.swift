// A "take" is one finished 3D answer, kept so that it can be made into a clip later: what was drawn, what
// was said, and how long each sentence took. The voice itself is a sound file beside it.
//
//   the helper's messages ──▶ TakeRecorder ──(the answer is over)──▶ Take ──▶ TakeStore, on this Mac
//   the user exports it    ──▶ ClipStudio plays the take again out of sight and makes a video of it
//
// Nothing here looks at the screen. A take holds only Mitra's own drawing and Mitra's own words, never
// the question, the snapshots or the red marks, so none of those can end up in a clip.

import Foundation

public struct Take: Codable, Equatable, Sendable, Identifiable {
  /// One drawing statement and the sentence it belongs to.
  public struct Draw: Codable, Equatable, Sendable {
    public var line: Int
    public var code: String
    public init(line: Int, code: String) {
      self.line = line
      self.code = code
    }
  }
  /// One spoken sentence.
  public struct Line: Codable, Equatable, Sendable {
    public var line: Int
    public var text: String
    public var seconds: Double
    public init(line: Int, text: String, seconds: Double) {
      self.line = line
      self.text = text
      self.seconds = seconds
    }
  }

  /// The turn's ID, which is also the ID of its entry in the conversation.
  public var id: String
  /// The Mac was in dark mode, so the clip is dark too.
  public var dark: Bool
  /// The drawing that was already there, if this answer changed it instead of making a new one.
  public var before: [String]
  public var draws: [Draw]
  public var lines: [Line]

  public init(id: String, dark: Bool, before: [String], draws: [Draw], lines: [Line]) {
    self.id = id
    self.dark = dark
    self.before = before
    self.draws = draws
    self.lines = lines
  }
}

/// Listens to one answer at a time and gives back a take if the answer drew something in 3D.
public struct TakeRecorder: Sendable {
  /// The voice comes as 16-bit samples, 24,000 a second.
  public static let bytesPerSecond = 48_000.0

  private var turnId: String?
  private var draws: [Take.Draw] = []
  private var words: [Int: String] = [:]
  private var sound: [Int: Data] = [:]
  private var lastStarted = -1
  /// Every statement on the panel now, oldest first. A new drawing replaces it, a change adds to it.
  private var onPanel: [String] = []

  public init() {}

  /// The answer that is being listened to, if any.
  public var listeningTo: String? { turnId }

  /// `live` is the turn that is going on. What still arrives of an answer that was cut off is not wanted.
  public mutating func hear(_ message: HelperMessage, during live: String? = nil) {
    switch message {
    case .turnSpeech(let id, let line, let pcm, _) where live == nil || id == live:
      follow(id)
      sound[line, default: Data()].append(pcm)
    case .turnSpeechEnd(let id, let line, let text) where live == nil || id == live:
      follow(id)
      words[line] = text ?? ""
    case .turnDrawing(let id, let line, let code) where live == nil || id == live:
      follow(id)
      draws.append(Take.Draw(line: line, code: code))
    default: break
    }
  }

  /// The voice began this sentence.
  public mutating func lineStarted(_ line: Int) {
    if turnId != nil { lastStarted = max(lastStarted, line) }
  }

  /// The answer is over, or was cut off. Only sentences that were begun count, and what they drew.
  public mutating func finish(dark: Bool) -> (take: Take, voice: Data)? {
    guard let id = turnId else { return nil }
    let seen = draws.filter { $0.line <= lastStarted }
    let changes = seen.first.map { statementName($0.code) != "root" } ?? false
    let before = changes ? onPanel : []
    if !seen.isEmpty { onPanel = merged(before + seen.map(\.code)) }

    var lines: [Take.Line] = []
    var voice = Data()
    // A sentence whose sound never came to its end (the user cut it off) is left out.
    for line in words.keys.sorted() where line <= lastStarted {
      let pcm = sound[line] ?? Data()
      guard pcm.count >= 2, let text = words[line] else { continue }
      lines.append(Take.Line(line: line, text: text, seconds: Double(pcm.count) / Self.bytesPerSecond))
      voice.append(pcm)
    }
    forget()

    let lastWhole = lines.last?.line ?? -1
    let drawn = seen.filter { $0.line <= lastWhole }
    guard !drawn.isEmpty, (before + drawn.map(\.code)).contains(where: isFigure) else { return nil }
    return (Take(id: id, dark: dark, before: before, draws: drawn, lines: lines), voice)
  }

  /// A message of another turn means a new answer began.
  private mutating func follow(_ id: String) {
    guard id != turnId else { return }
    forget()
    turnId = id
  }

  private mutating func forget() {
    turnId = nil
    draws = []
    words = [:]
    sound = [:]
    lastStarted = -1
  }

  /// The newest statement of each name, at the place where the name first came.
  private func merged(_ codes: [String]) -> [String] {
    var places: [String: Int] = [:]
    var result: [String] = []
    for code in codes {
      let name = statementName(code) ?? code
      if let place = places[name] {
        result[place] = code
      } else {
        places[name] = result.count
        result.append(code)
      }
    }
    return result
  }
}

/// `engine` for `engine = Figure(...)`.
func statementName(_ code: String) -> String? {
  guard let equals = code.firstIndex(of: "=") else { return nil }
  let name = code[..<equals].trimmingCharacters(in: .whitespaces)
  let letters = name.hasPrefix("$") ? name.dropFirst() : name[...]
  guard !letters.isEmpty, letters.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" }) else { return nil }
  return name
}

/// A 3D model, as in `engine = Figure("Rocket engine", [...])`. Cards and sketches are not.
func isFigure(_ code: String) -> Bool {
  guard statementName(code) != nil, let equals = code.firstIndex(of: "=") else { return false }
  return code[code.index(after: equals)...].drop(while: \.isWhitespace).hasPrefix("Figure(")
}
