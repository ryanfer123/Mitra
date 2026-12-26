import Foundation

public enum DesktopRequest: Equatable, Sendable {
  case focus(Int), pause, resume, stop, document, operate(String)

  public init?(_ text: String) {
    let raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
    guard raw.count <= 500 else { return nil }
    if let range = raw.range(of: #"^(?:please )?(?:use (?:my|this) mac to |control my mac[:,]? )"#, options: [.regularExpression,.caseInsensitive]) {
      let goal = raw[range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
      guard !goal.isEmpty else { return nil }
      self = .operate(goal)
      return
    }
    let words = raw.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: ".!?"))
      .replacingOccurrences(of: "^please | please$", with: "", options: .regularExpression)
      .replacingOccurrences(of: "(?<=\\d)-(?=min)", with: " ", options: .regularExpression).split(whereSeparator: \.isWhitespace).joined(separator: " ")
    switch words {
    case "pause focus", "pause focus timer": self = .pause
    case "resume focus", "resume focus timer": self = .resume
    case "end focus", "stop focus", "cancel focus", "stop focus timer", "cancel focus timer": self = .stop
    case "start focus", "start a focus", "start a focus timer", "start focus timer": self = .focus(25)
    case "read a document", "read a pdf", "scan a document": self = .document
    default:
      guard let match = words.wholeMatch(of: /(?:focus (?:for )?|start (?:a )?focus timer for |start (?:a )?)([0-9]{1,3}) (?:minutes?|mins?)( focus (?:timer|session))?/),
        let minutes = Int(match.1), (1...180).contains(minutes),
        words.contains("focus") else { return nil }
      self = .focus(minutes)
    }
  }
}

public enum FocusSession: Equatable, Codable, Sendable {
  case idle, running(Date), paused(Int), finished
  public func seconds(at now: Date) -> Int {
    switch self {
    case .running(let end): Int(min(10800,max(0,end.timeIntervalSince(now))).rounded(.up))
    case .paused(let left): min(10800,max(0,left))
    default: 0
    }
  }
  public mutating func update(_ command: DesktopRequest?, at now: Date) {
    let left = seconds(at: now)
    if case .running = self, left == 0 { self = .finished }
    switch (command,self) {
    case (.focus(let m),.idle),(.focus(let m),.finished):
      if (1...180).contains(m) { self = .running(now.addingTimeInterval(Double(m * 60))) }
    case (.pause,.running): self = .paused(left)
    case (.resume,.paused): self = .running(now.addingTimeInterval(Double(left)))
    case (.stop,_): self = .idle
    default: break
    }
  }
  public var concentrating: Bool { if case .running = self { true } else { false } }
}
