// What hangs from the notch, for every mix of things going on at once.
import Testing

@testable import MitraCore

private let robot = JobView(id: "a", robot: "Mochi", name: "Build a page", kind: .coding, state: .running, color: 0, line: "")
private let question = OpenQuestion(text: "Which size?", options: ["27 inch"])

@Test func aQuestionWaitsForQuietAndThenStays() {
  func stage(_ state: AgentState) -> NotchStage { .pick(homeIsOpen: false, state: state, moment: nil, question: question) }
  #expect(stage(.speaking) == .hidden)  // it is being said right now
  #expect(stage(.idle) == .question(question))
  #expect(stage(.listening) == .hidden)  // the user is replying
}

@Test func aNewRobotShowsWhileMitraSpeaksButNotWhileTheUserDoes() {
  func stage(_ state: AgentState) -> NotchStage { .pick(homeIsOpen: false, state: state, moment: robot, question: question) }
  #expect(stage(.speaking) == .arrival(robot))
  #expect(stage(.idle) == .arrival(robot))
  #expect(stage(.listening) == .hidden)
  var finished = robot
  finished.state = .done
  #expect(NotchStage.pick(homeIsOpen: false, state: .idle, moment: finished, question: nil) == .news(finished))
  #expect(NotchStage.pick(homeIsOpen: false, state: .speaking, moment: finished, question: nil) == .hidden)  // it waits
}

@Test func theHomeComesFirstAndAnApprovalCardGetsTheSpace() {
  #expect(NotchStage.pick(homeIsOpen: true, state: .listening, moment: robot, question: question) == .home)
  #expect(NotchStage.pick(homeIsOpen: false, state: .idle, moment: robot, question: question, cardShowing: true) == .hidden)
  #expect(NotchStage.pick(homeIsOpen: false, state: .idle, moment: nil, question: nil) == .hidden)
}

@Test func anEntryKnowsItsTime() {
  #expect(ConversationEntry(id: "a", at: "2026-12-20T10:00:00.000Z", question: "", reply: "").date != nil)
  #expect(ConversationEntry(id: "a", at: "soon", question: "", reply: "").date == nil)
}
