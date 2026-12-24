import Testing

@testable import MitraCore

private func job(_ id: String, _ state: JobState, robot: String = "Mochi") -> JobView {
  JobView(id: id, robot: robot, name: "A job", kind: .research, state: state, color: 0, line: "")
}

@Test func theFirstListGlowsForNothing() {
  var list = JobList()
  #expect(list.update([job("a", .question)]).isEmpty)  // already waiting when Mitra started
}

@Test func onlyChangesGlow() {
  var list = JobList()
  _ = list.update([job("a", .running), job("b", .running, robot: "Nova")])
  let (done, asks) = (job("a", .done), job("b", .question, robot: "Nova"))
  #expect(list.update([done, asks]) == [.finished(done), .needsYou(asks)])
  #expect(list.update([job("a", .done), job("b", .question, robot: "Nova")]).isEmpty)
  #expect(list.waiting?.robot == "Nova")
}

@Test func whoNeedsTheUserComesFirst() {
  var list = JobList()
  _ = list.update([job("a", .running), job("b", .done), job("c", .question), job("d", .failed)])
  #expect(list.ordered.map(\.id) == ["c", "d", "b", "a"])
}

@Test func aNewRobotArrivesOnce() {
  var list = JobList()
  _ = list.update([])
  #expect(list.update([job("a", .queued)]) == [.started(job("a", .queued))])
  #expect(list.update([job("a", .running)]).isEmpty)  // it only got its turn
  #expect(list.update([job("a", .running), job("b", .failed)]) == [.failed(job("b", .failed))])  // failed at once
}
