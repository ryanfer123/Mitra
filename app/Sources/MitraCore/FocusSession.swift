import Foundation

public enum DesktopRequest: Equatable, Sendable {
  case focus(Int), pause, resume, stop, document, operate(String), launchApps([String]), tile([String]), navigate(String,AppNavigation)

  case selectControl(NamedControl)
  case sequence(WorkspaceSequence), invalidSequence
  case quitApp(String), searchApp(String,String)
  case editPair(PairEdit), workSession([String], Int)

  public var reviewAction: String? {
    switch self {
    case .searchApp(let app,let query): "Search in \(app) for “\(query)”"
    case .selectControl(let target):
      target.tabOnly ? "Select the \(target.destination) tab in \(target.app)" : "Select \(target.destination) in \(target.app)"
    case .quitApp(let app): "Quit \(app)"
    case .navigate(let app,let menu): "Open \(app) and select \(menu.rawValue)"
    case .launchApps(let names): "Open " + names.joined(separator:" and ")
    case .tile(let names): "Open " + names.joined(separator:" and ") + " side by side"
    case .workSession(let names,let minutes): "Open " + names.joined(separator:" and ") + " side by side and focus for \(minutes) minutes"
    case .editPair(.swap): "Swap the two windows"
    case .editPair(.tile): "Arrange both windows side by side"
    case .editPair(.replace(let side,let app)): "Replace the \(side) window with \(app)"
    case .focus(let minutes): "Focus for \(minutes) minutes"
    case .document, .operate, .sequence, .invalidSequence, .stop, .pause, .resume: nil
    }
  }

  public init?(_ text: String) {
    let raw = Cowork.task(text)
    guard raw.count <= 500 else { return nil }
    if AppRequest.needsPlanner(raw) { return nil }
    let normalized = AppRequest.command(raw)
    if let name = AppIntent.quitName(normalized) { self = .quitApp(name); return }
    if let target = NamedControl(raw) { self = .selectControl(target); return }
    if WorkspaceSequence.isCompound(raw) {
      if let sequence = WorkspaceSequence(raw) { self = .sequence(sequence) }
      else { self = .invalidSequence }
      return
    }
    if let search = AppIntent.search(normalized) { self = .searchApp(search.app,search.query); return }
    if let edit = PairEdit.parse(normalized) { self = .editPair(edit); return }
    // Only treat placement verbs as launches in an explicit two-window layout.
    let layout = normalized
      .replacingOccurrences(of: #"(?i)^(?:put|place|arrange|tile|show) "#, with: "open ", options: .regularExpression)
      .replacingOccurrences(of: #"(?i)\bside-by-side\b"#, with: "side by side", options: .regularExpression)
    if let session = layout.wholeMatch(of: /(?i)(.+) side by side,? (?:and then |then |and )?(?:start (?:a )?([0-9]{1,3})[- ](?:minutes?|mins?) focus (?:timer|session)|(?:focus for|start (?:a )?focus timer for) ([0-9]{1,3}) (?:minutes?|mins?))/),
       let names = AppRequest.launches(String(session.1)), names.count == 2,
       let duration = session.2 ?? session.3, let minutes = Int(duration), (1...180).contains(minutes) {
      self = .workSession(names, minutes); return
    }
    if let pair = layout.wholeMatch(of: /(?i)(.+) side by side/),
       let names = AppRequest.launches(String(pair.1)), names.count == 2 {
      self = .tile(names); return
    }
    if let (app, command) = AppNavigation.parse(raw),
       !(AppCatalog.canonical(app) == "maps" && (command == .zoomIn || command == .zoomOut)) {
      self = .navigate(app,command); return
    }
    if let names = AppRequest.launches(raw) { self = .launchApps(names); return }
    if let range = raw.range(of: #"^(?:please\s+)?(?:use\s+(?:my|this)\s+mac\s+to|control\s+my\s+mac)[,:.?!]?\s+"#, options: [.regularExpression,.caseInsensitive]) {
      let goal = raw[range.upperBound...].trimmingCharacters(in: .whitespacesAndNewlines)
      guard !goal.isEmpty else { return nil }
      self = .operate(goal)
      return
    }
    if let goal = Cowork.macGoal(raw, addressed: raw != text.trimmingCharacters(in: .whitespacesAndNewlines)) {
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
    case "read a document", "read a pdf", "scan a document", "scan documents", "scan document", "scan a pdf", "read documents": self = .document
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
