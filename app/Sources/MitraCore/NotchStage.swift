// What hangs from the notch right now, as one clickable card.
//
// Where it fits: AppController tells NotchStage.pick what is going on, and the window in
// Robots/DockPanel.swift draws the answer. Keeping the choice here, without any window, means every
// rule can be tested with plain values.
//
//   the user opened it            ──▶ .home        robots and past conversations
//   a robot just started          ──▶ .arrival     it flies up and docks, then the card closes
//   a robot just finished         ──▶ .news        what it made, with buttons to open it
//   Mitra or a robot asked       ──▶ .question    stays until the user replies or closes it
//   anything else                 ──▶ .hidden
//
// While the user is talking, only the home stays: the listening island needs the space.

import Foundation

/// A question that waits for the user: Mitra's own, or a robot's.
public struct OpenQuestion: Equatable, Sendable {
  public var text: String
  /// Ready answers, shown as buttons. At most three.
  public var options: [String]
  /// The robot that asks. Nil when it is Mitra itself.
  public var robot: JobView?

  public init(text: String, options: [String] = [], robot: JobView? = nil) {
    self.text = text
    self.options = options
    self.robot = robot
  }
}

/// One thing Mitra and the user said, from the saved conversation.
public struct ConversationEntry: Codable, Equatable, Sendable, Identifiable {
  public var id: String
  /// When, as an ISO 8601 date.
  public var at: String
  /// What the user said.
  public var question: String
  /// What Mitra really spoke. Empty when the user stopped it before the first word.
  public var reply: String

  public var threadId: String?
  public var updates: [ConversationEntry]?
  public var latest: ConversationEntry { updates?.last ?? self }

  /// The helper retains individual turn IDs for interruption and clips.
  /// Collapse only linked turns, preserving the original title and chronology.
  public static func grouped(_ newest:[Self]) -> [Self] {
    var groups = [String:Self]()
    var order = [String]()
    for item in newest.reversed() {
      let key = item.threadId ?? item.id
      if var root = groups[key] {
        root.updates = (root.updates ?? []) + [item]
        groups[key] = root
        order.removeAll { $0 == key }
      } else { groups[key] = item }
      order.append(key)
    }
    return order.reversed().compactMap { groups[$0] }
  }

  public init(id: String, at: String, question: String, reply: String, threadId:String? = nil) {
    self.threadId = threadId
    self.id = id
    self.at = at
    self.question = question
    self.reply = reply
  }

  public var date: Date? {
    try? Date(at, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true))
  }
}

public enum NotchStage: Equatable, Sendable {
  case hidden, home
  case question(OpenQuestion)
  case arrival(JobView)
  case news(JobView)

  /// `moment` is a robot that just started or finished, shown for a few seconds.
  /// `cardShowing`: Mitra is asking to run something, in a card that hangs at the same place.
  public static func pick(
    homeIsOpen: Bool, state: AgentState, moment: JobView?, question: OpenQuestion?, cardShowing: Bool = false
  ) -> NotchStage {
    if homeIsOpen { return .home }
    if state == .listening || cardShowing { return .hidden }
    if let moment, moment.isWorking { return .arrival(moment) }
    if state == .idle, let moment { return .news(moment) }
    // The question is also being spoken until Mitra is quiet, so the card waits for that.
    if state == .idle, let question { return .question(question) }
    return .hidden
  }
}
