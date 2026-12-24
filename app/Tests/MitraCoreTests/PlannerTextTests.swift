// Tests for PlannerText.swift: reading local times strictly, and the lines for the AI and the card.
import Foundation
import Testing

@testable import MitraCore

private var delhi: Calendar {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = TimeZone(identifier: "Asia/Kolkata")!
  return calendar
}

@Test func readsDatesAndTimesInTheUsersTimeZone() throws {
  let evening = try #require(localTime("2026-12-20T18:00", calendar: delhi))
  #expect(evening.hasTime)
  #expect(evening.date == ISO8601DateFormatter().date(from: "2026-12-20T12:30:00Z"))
  let day = try #require(localTime("2026-12-20", calendar: delhi))
  #expect(!day.hasTime)
}

@Test func refusesDatesAndTimesThatDontExist() {
  #expect(localTime("2026-02-30", calendar: delhi) == nil)
  #expect(localTime("2026-12-20T24:00", calendar: delhi) == nil)
  #expect(localTime("2026-12-20T18:60", calendar: delhi) == nil)
  #expect(localTime("tomorrow at 6", calendar: delhi) == nil)
  #expect(localTime("2026-12-20T18:00:00", calendar: delhi) == nil)
  // 2:30 on 8 March 2026 never happened in New York: the clocks jumped from 2:00 to 3:00.
  var newYork = Calendar(identifier: .gregorian)
  newYork.timeZone = TimeZone(identifier: "America/New_York")!
  #expect(localTime("2026-03-08T02:30", calendar: newYork) == nil)
}

@Test func linesForTheAIAreFlatAndSayWhen() throws {
  let start = try #require(localTime("2026-12-21T13:00", calendar: delhi)).date
  let line = eventLine(title: "Lunch\n[with] Riya", start: start, end: start.addingTimeInterval(3600), allDay: false, place: "MG Road", calendar: delhi)
  #expect(line.contains("21 Dec"))
  #expect(line.contains("13:00 to 14:00"))
  #expect(line.hasSuffix(": Lunch  with  Riya (at MG Road)"))
  #expect(!line.contains("\n"))
}

@Test func noteTextBecomesSafeHTML() {
  #expect(noteHTML(title: "A <b> & c", text: "one\ntwo") == "<div><h1>A &lt;b&gt; &amp; c</h1></div><div>one</div><div>two</div>")
}
