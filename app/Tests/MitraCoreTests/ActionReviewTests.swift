import Foundation
import Testing

@testable import MitraCore

private let meeting = AppAction.meeting(
  title: "Project review", from: "2099-04-01T00:15", to: "2099-04-01T01:00", place: "Studio",
  task: "Print notes", minutesBefore: 30)

@Test func plannerWritesAlwaysNeedAVisibleClick() throws {
  let examples: [AppAction] = [
    .note(title: "Workshop", text: "Bring coffee"), .reminder(title: "Tea", at: nil),
    .event(title: "Lunch", from: "2099-01-10T13:00", to: nil, place: nil), meeting,
    .mailDraft(subject: "Sunday", text: "Are you free?", recipient: "a@example.com"),
  ]
  for action in examples {
    let plan = try PlannerReview.prepare(action).get()
    #expect(permission(for: action) == .click(plan.approval))
    #expect(plan.approval.code == nil)
    let data = try JSONEncoder().encode(action)
    #expect(try JSONDecoder().decode(AppAction.self, from: data) == action)
  }
}

@Test func prepareMeetingUsesOnePreviewAndCrossesMidnight() throws {
  let plan = try PlannerReview.prepare(meeting).get()
  guard case .schedule(let event?, let reminder?) = plan.payload else { Issue.record("Expected two items"); return }
  #expect(event.start == localTime("2099-04-01T00:15"))
  #expect(event.end == localTime("2099-04-01T01:00")?.date)
  #expect(reminder.due == localTime("2099-03-31T23:45"))
  #expect(plan.expired(now: event.start.date))
  for value in ["Studio", "Project review", "Print notes"] {
    #expect(plan.approval.details?.contains(value) == true)
    #expect(!plan.summary.contains(value))
  }
}

@Test func calendarDefaultsArePreviewed() throws {
  for start in ["2099-03-12T23:30", "2099-03-12"] {
    let action = AppAction.event(title: "Dinner", from: start, to: nil, place: nil)
    let plan = try PlannerReview.prepare(action).get()
    guard case .schedule(let event?, nil) = plan.payload else { Issue.record("No event"); return }
    if event.start.hasTime {
      #expect(event.end.timeIntervalSince(event.start.date) == 3600)
    } else {
      #expect(event.end == localTime("2099-03-13")?.date)
      #expect(plan.approval.details?.contains("all day") == true)
    }
  }
}

@Test func malformedAndExpiredChangesAreRefused() {
  let bad: [AppAction] = [
    .note(title: "  ", text: "ok"), .note(title: "Title", text: String(repeating: "a", count: 4001)),
    .note(title: "Title", text: "body\u{202E}"), .note(title: "Title", text: "body\u{0}"),
    .reminder(title: "Lunch", at: "2000-01-01"), .reminder(title: "Lunch", at: "2099-02-30"),
    .event(title: "Lunch", from: "2099-01-12T10:30", to: "2099-01-12T10:30", place: nil),
    .event(title: "Lunch", from: "2099-01-12T10:30", to: "2099-01-12", place: nil),
    .meeting(title: "Lunch", from: "2099-01-12", to: nil, place: nil, task: "Buy bread", minutesBefore: 60),
    .meeting(title: "Lunch", from: "2099-01-12T13:30", to: nil, place: nil, task: "Buy bread", minutesBefore: -1),
    .meeting(title: "Lunch", from: "2099-01-12T13:30", to: nil, place: nil, task: "Buy bread", minutesBefore: Int.max),
    .mailDraft(subject: "Hi\nBcc: hidden", text: "Hello", recipient: nil),
    .mailDraft(subject: "Hi", text: "  ", recipient: "x@y.org"),
  ]
  for action in bad {
    guard case .refused = permission(for: action) else { Issue.record("Invalid approval"); continue }
  }
}

@Test(arguments: ["x@x.com,y@y.com", "x@x.com?cc=hidden", "x@x.com#q", "mailto:x@x.com", "x%0a@y.com", "x@x.com\n", "x@-x.org", "x@x..org", "@example.com", "test"])
func aDraftCannotAddRecipients(_ address: String) {
  let action = AppAction.mailDraft(subject: "Hello", text: "Hi there", recipient: address)
  if case .refused = permission(for: action) {} else { Issue.record("Recipient should be refused") }
}

@Test func emailBodyAndSubjectStayInTheirOwnFields() throws {
  let subject = "Visit &cc=test@example.com?"
  let body = "Thanks +1\nहिन्दी \u{1F331} # Tuesday &bcc=fake@example.com %3f"
  for recipient in ["guest+test@example.org", nil] {
    let action = AppAction.mailDraft(subject: subject, text: body, recipient: recipient)
    let review = try PlannerReview.prepare(action).get()
    guard case .mail(let url) = review.payload else { Issue.record("Expected compose URL"); return }
    #expect(url.scheme == "mailto")
    let parts = try #require(URLComponents(url: url, resolvingAgainstBaseURL: false))
    #expect(parts.path == (recipient ?? ""))
    #expect(parts.queryItems == [URLQueryItem(name: "subject", value: subject), URLQueryItem(name: "body", value: body)])
    #expect(review.approval.details?.contains(body) == true)
    #expect(review.summary == "Open an unsent draft in Mail")
  }
}
