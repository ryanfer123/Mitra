// Dates and words for reminders, notes and calendar events.
//
// Where it fits: Planner (the app) adds items with Apple's EventKit and Notes. The AI gives local times
// as text ("2026-12-20T18:00"); localTime reads them strictly, so a date that doesn't exist, such as
// 30 February, is refused instead of quietly becoming 2 March. The lines for the AI and the card are
// made here too, so they are tested.

import Foundation

public struct LocalTime: Equatable, Sendable {
  public var date: Date
  /// False for a date alone, which means all day.
  public var hasTime: Bool
}

/// "2026-12-20" or "2026-12-20T18:00", in the given calendar's time zone. Nil if it isn't a real date.
public func localTime(_ text: String, calendar: Calendar = .current) -> LocalTime? {
  let parts = text.split(separator: "T", omittingEmptySubsequences: false)
  guard parts.count <= 2 else { return nil }
  let day = parts[0].split(separator: "-").compactMap { Int($0) }
  guard day.count == 3, parts[0].count == 10 else { return nil }
  var wanted = DateComponents(year: day[0], month: day[1], day: day[2])
  if parts.count == 2 {
    let clock = parts[1].split(separator: ":").compactMap { Int($0) }
    guard clock.count == 2, parts[1].count == 5, (0..<24).contains(clock[0]), (0..<60).contains(clock[1]) else { return nil }
    wanted.hour = clock[0]
    wanted.minute = clock[1]
  }
  guard let date = calendar.date(from: wanted) else { return nil }
  // Calendar rolls 30 February over into March. Reading the date back shows that it wasn't real.
  let back = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
  guard back.year == wanted.year, back.month == wanted.month, back.day == wanted.day else { return nil }
  if let hour = wanted.hour, back.hour != hour || back.minute != wanted.minute { return nil }  // a time skipped by daylight saving
  return LocalTime(date: date, hasTime: parts.count == 2)
}

/// "Sat 20 Dec, 18:00", or "Sat 20 Dec" for a whole day. In English, as Mitra speaks English.
public func dayAndTime(_ date: Date, hasTime: Bool, calendar: Calendar = .current) -> String {
  let format = Date.FormatStyle(date: .omitted, time: .omitted, locale: Locale(identifier: "en_GB"), calendar: calendar, timeZone: calendar.timeZone)
    .weekday(.abbreviated).day().month(.abbreviated)
  let day = date.formatted(format)
  guard hasTime else { return day }
  let clock = Date.FormatStyle(date: .omitted, time: .shortened, locale: Locale(identifier: "en_GB"), calendar: calendar, timeZone: calendar.timeZone)
  return "\(day), \(date.formatted(clock))"
}

/// One calendar event as a line for the AI. Names and places are other people's words, so line breaks
/// and brackets are taken out, and the AI is told they are information.
public func eventLine(title: String, start: Date, end: Date, allDay: Bool, place: String?, calendar: Calendar = .current) -> String {
  let when: String
  if allDay {
    when = dayAndTime(start, hasTime: false, calendar: calendar) + ", all day"
  } else {
    let clock = Date.FormatStyle(date: .omitted, time: .shortened, locale: Locale(identifier: "en_GB"), calendar: calendar, timeZone: calendar.timeZone)
    when = "\(dayAndTime(start, hasTime: true, calendar: calendar)) to \(end.formatted(clock))"
  }
  let at = place.map(flat).flatMap { $0.isEmpty ? nil : " (at \($0))" } ?? ""
  return "\(when): \(flat(title))\(at)"
}

/// A note's text as the HTML that Notes reads, with the title as its first line.
public func noteHTML(title: String, text: String) -> String {
  func escape(_ s: String) -> String {
    s.replacingOccurrences(of: "&", with: "&amp;").replacingOccurrences(of: "<", with: "&lt;").replacingOccurrences(of: ">", with: "&gt;")
  }
  let lines = text.split(separator: "\n", omittingEmptySubsequences: false).map { "<div>\(escape(String($0)))</div>" }
  return "<div><h1>\(escape(title))</h1></div>" + lines.joined()
}

/// No line breaks or brackets, 120 characters at most.
public func flat(_ text: String) -> String {
  String(text.map { $0.isNewline || $0 == "[" || $0 == "]" ? " " : $0 }.prefix(120)).trimmingCharacters(in: .whitespaces)
}
