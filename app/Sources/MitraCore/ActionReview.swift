// Validate before offering a button. The planner executes this immutable payload after approval,
// without asking the model to re-create it or interpreting the text as a command.
import Foundation

public struct PlannerReview: Equatable, Sendable {
  public struct Issue: Error, Sendable {
    public let reason: String
  }

  public struct Event: Equatable, Sendable {
    public let title: String
    public let start: LocalTime
    public let end: Date
    public let place: String?
  }

  public struct Reminder: Equatable, Sendable {
    public let title: String
    public let due: LocalTime?
  }

  public enum Payload: Equatable, Sendable {
    case schedule(Event?, Reminder?)
    case note(String, String)
    case mail(URL)
  }

  public let approval: Ask
  public let payload: Payload
  // Sent back to the helper. Omit recipients, message bodies, titles, locations and dates.
  public var summary: String {
    switch payload {
    case .schedule(.some, .some): "Create event and reminder"
    case .schedule(.some, nil): "Create calendar event"
    case .schedule(nil, _): "Create reminder"
    case .note: "Create note"
    case .mail: "Open an unsent draft in Mail"
    }
  }

  /// A once-valid time may pass while the card or macOS permission prompt is on screen.
  public func expired(now: Date = .now, calendar: Calendar = .current) -> Bool {
    guard case .schedule(let event, let reminder) = payload else { return false }
    return [event?.start, reminder?.due].compactMap { $0 }.contains {
      $0.date < ($0.hasTime ? now : calendar.startOfDay(for: now))
    }
  }

  public static func prepare(_ action: AppAction, now: Date = .now, calendar: Calendar = .current) -> Result<Self, Issue> {
    let invalid = Issue(reason: "Check the title and text, then try again.")
    let badTime = Issue(reason: "Check the date and time, then try again.")
    func display(_ value: LocalTime) -> String {
      value.date.formatted(Date.FormatStyle(
        date: .abbreviated, time: value.hasTime ? .shortened : .omitted,
        calendar: calendar, timeZone: calendar.timeZone))
    }
    func parse(_ text: String) -> LocalTime? {
      guard text.wholeMatch(of: /[0-9]{4}-[0-9]{2}-[0-9]{2}(?:T[0-9]{2}:[0-9]{2})?/) != nil else { return nil }
      return localTime(text, calendar: calendar)
    }

    let review: Self
    switch action {
    case .note(let title, let text):
      guard validLine(title), validBody(text) else { return .failure(invalid) }
      let ask = Ask(title: "New note in Notes", details: text.isEmpty ? title : "\(title)\n\n\(text)", button: "Create note")
      review = Self(approval: ask, payload: .note(title, text))
    case .mailDraft(let subject, let text, let recipient):
      guard validLine(subject), validBody(text), !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return .failure(invalid) }
      guard let url = composeURL(subject: subject, text: text, recipient: recipient) else {
        return .failure(Issue(reason: "Use a single email address or leave the recipient blank."))
      }
      let destination = recipient.map { "To \($0)\n" } ?? ""
      let ask = Ask(title: "Email draft", details: "\(destination)Subject  \(subject)\n\n\(text)", button: "Open in Mail")
      review = Self(approval: ask, payload: .mail(url))
    case .reminder(let title, let at):
      guard validLine(title) else { return .failure(invalid) }
      let due = at.flatMap(parse)
      if at != nil && due == nil { return .failure(badTime) }
      let ask = Ask(title: "New reminder", details: title + (due.map { "\n" + display($0) } ?? ""), button: "Create reminder")
      review = Self(approval: ask, payload: .schedule(nil, Reminder(title: title, due: due)))
    case .event(let title, let from, let to, let place), .meeting(let title, let from, let to, let place, _, _):
      guard validLine(title), place.map({ $0.isEmpty || validLine($0) }) ?? true else { return .failure(invalid) }
      guard let start = parse(from) else { return .failure(badTime) }
      let end: Date
      if let to {
        guard let parsed = parse(to), parsed.hasTime == start.hasTime, parsed.date > start.date else { return .failure(badTime) }
        end = parsed.date
      } else if start.hasTime {
        end = start.date.addingTimeInterval(3600)
      } else {
        guard let next = calendar.date(byAdding: .day, value: 1, to: start.date) else { return .failure(badTime) }
        end = next
      }
      let event = Event(title: title, start: start, end: end, place: place)
      let endLabel = start.hasTime ? end : end.addingTimeInterval(-1)
      let sameDay = calendar.isDate(start.date, inSameDayAs: endLabel)
      var details = "\(title)\n\(display(start))"
      if start.hasTime && sameDay {
        let clock = Date.FormatStyle(date: .omitted, time: .shortened, calendar: calendar, timeZone: calendar.timeZone)
        details += " to \(end.formatted(clock))"
      } else if !sameDay {
        details += " to " + display(LocalTime(date: endLabel, hasTime: start.hasTime))
      }
      if !start.hasTime { details += ", all day" }
      if let place, !place.isEmpty { details += "\n" + place }
      if case .meeting(_, _, _, _, let task, let minutes) = action {
        guard validLine(task), (1...10_080).contains(minutes), start.hasTime else { return .failure(badTime) }
        let due = LocalTime(date: start.date.addingTimeInterval(-Double(minutes) * 60), hasTime: true)
        let reminder = Reminder(title: task, due: due)
        details += "\n\n\(task)\nRemind me on \(display(due))"
        let ask = Ask(title: "Calendar and Reminders", details: details, button: "Create event and reminder")
        review = Self(approval: ask, payload: .schedule(event, reminder))
      } else {
        let ask = Ask(title: "New calendar event", details: details, button: "Create event")
        review = Self(approval: ask, payload: .schedule(event, nil))
      }
    default:
      return .failure(invalid)
    }
    return review.expired(now: now, calendar: calendar) ? .failure(Issue(reason: "Choose a time in the future.")) : .success(review)
  }

  private static func validLine(_ value: String) -> Bool {
    !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && value.utf16.count <= 200
      && !value.contains(where: \.isNewline) && !value.contains("\t") && validBody(value)
  }

  private static func validBody(_ text: String) -> Bool {
    text.utf16.count <= 4000 && !text.unicodeScalars.contains {
      $0.properties.isBidiControl || ($0.properties.generalCategory == .control && $0 != "\n" && $0 != "\t")
    }
  }

  // Encode both query values independently. User text, including '?', '&' and '+', can never
  // introduce another header or change the recipient. Only Apple Mail receives this URL.
  private static func composeURL(subject: String, text: String, recipient: String?) -> URL? {
    if let recipient {
      guard recipient.utf8.count <= 254, !recipient.contains(".."),
        recipient.wholeMatch(of: /[a-zA-Z0-9_+-]+(?:\.[a-zA-Z0-9_+-]+)*@(?:[a-zA-Z0-9](?:[a-zA-Z0-9-]*[a-zA-Z0-9])?\.)+[a-zA-Z]{2,63}/) != nil
      else { return nil }
    }
    let allowed = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789-._~")
    guard let title = subject.addingPercentEncoding(withAllowedCharacters: allowed),
      let body = text.addingPercentEncoding(withAllowedCharacters: allowed) else { return nil }
    return URL(string: "mailto:\(recipient ?? "")?subject=\(title)&body=\(body)")
  }
}
