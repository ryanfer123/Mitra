import Foundation
import Testing

@testable import MitraCore

private func build(_ id: String, _ state: LiveState) -> LiveWidget {
  LiveWidget(
    id: id, title: "app", state: state, url: "https://github.com/me/app/actions/runs/1",
    startedAt: "2026-12-19T12:00:00Z", updatedAt: "2026-12-19T12:02:14Z")
}

@Test func aCardSaysOnceThatItFinished() {
  var list = LiveWidgetList()
  #expect(list.update(build("a", .running)) == false)
  #expect(list.update(build("a", .passed)) == true)
  #expect(list.update(build("a", .passed)) == false)  // still finished: no second notice
  #expect(list.update(build("a", .running)) == false)  // a new build started in the same card
  #expect(list.widgets.count == 1)
}

@Test func atMostThreeCardsNewestFirst() {
  var list = LiveWidgetList()
  for id in ["a", "b", "c", "d"] { list.update(build(id, .running)) }
  #expect(list.widgets.map(\.id) == ["d", "c", "b"])
  let closed = list.close("c")
  let closedAgain = list.close("c")
  #expect(closed)
  #expect(!closedAgain)
  #expect(list.widgets.map(\.id) == ["d", "b"])
}

@Test func onlyGitHubLinksOpen() {
  var widget = build("a", .running)
  #expect(widget.link?.host() == "github.com")
  widget.url = "https://evil.example/x"
  #expect(widget.link == nil)
  widget.url = "javascript:alert(1)"
  #expect(widget.link == nil)
}

@Test func elapsedTimeReadsLikeAStopwatch() {
  let widget = build("a", .running)
  let now = ISO8601DateFormatter().date(from: "2026-12-19T12:02:14Z")!
  #expect(widget.elapsed(now: now) == "2m 14s")
  var finished = widget
  finished.finishedAt = "2026-12-19T12:00:18Z"
  #expect(finished.elapsed(now: now) == "18s")
}
