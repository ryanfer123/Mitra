// Tests for guided walkthroughs: the turn rules in TurnMachine and the timing in WalkTracker.
import CoreGraphics
import Foundation
import Synchronization
import Testing

@testable import MitraCore

private func machine() -> TurnMachine {
  let counter = Mutex(0)
  return TurnMachine(makeId: { counter.withLock { n in n += 1; return "t\(n)" } })
}

private let mark = ScreenMark(x: 100, y: 50, width: 80, height: 30)
private let step = WalkStep(walkId: "w", step: 1, goal: "Open a pull request", marks: [mark], waitFor: .click)
private let clicked = WalkReport(walkId: "w", step: 1, happened: [.clickedTarget])

/// A spoken question, thinking, with the helper about to circle the first step.
private func askedHowTo() -> TurnMachine {
  var m = machine()
  _ = m.handle(.hotkey(.start))
  _ = m.handle(.hotkey(.commit))
  return m
}

// ---- TurnMachine ----

@Test func aStepIsCircledAndWatchedOnlyForTheLiveTurn() {
  var m = askedHowTo()
  #expect(m.handle(.helper(.walkStep(turnId: "t1", step))) == [.watchWalk(step)])
  #expect(m.handle(.helper(.walkStep(turnId: "old", step))).isEmpty)
}

@Test func whatTheUserDidStartsATurnWithNoMicrophoneStraightToThinking() {
  var m = askedHowTo()
  _ = m.handle(.helper(.turnDone(turnId: "t1")))
  #expect(m.state == .idle)
  #expect(m.handle(.walk(clicked)) == [.clearHighlights, .send(.walkNext(turnId: "t2", clicked))])
  #expect(m.state == .thinking)
  #expect(m.handle(.helper(.walkLook(turnId: "t2", walkId: "w"))) == [.lookForWalk(turnId: "t2")])
  let screen = Screen(status: .shown, app: "Safari", images: [Snapshot(jpeg: Data([1]))])
  #expect(m.handle(.screenReady(turnId: "t2", screen)) == [.send(.turnScreen(turnId: "t2", screen: screen))])
  #expect(m.handle(.helper(.turnSpeech(turnId: "t2", line: 0, pcm: Data([1, 2])))) == [.play(line: 0, pcm: Data([1, 2]))])
}

@Test func aClickWhileTheLastStepIsStillSpokenCutsItOff() {
  var m = askedHowTo()
  _ = m.handle(.helper(.turnSpeech(turnId: "t1", line: 0, pcm: Data([1, 2]))))
  _ = m.handle(.playbackStarted)
  _ = m.handle(.linePlayed(0))
  #expect(m.state == .speaking)
  #expect(
    m.handle(.walk(clicked)) == [
      .clearHighlights, .stopPlayback, .send(.turnCancel(turnId: "t1", linesPlayed: 1)), .send(.walkNext(turnId: "t2", clicked)),
    ])
}

@Test func whileTheUserIsTalkingWhatTheyClickIsLeftAlone() {
  var m = machine()
  _ = m.handle(.hotkey(.start))
  #expect(m.handle(.walk(clicked)).isEmpty)
  #expect(m.state == .listening)
}

@Test func aWalkthroughCanEndAfterItsTurnDid() {
  var m = askedHowTo()
  _ = m.handle(.helper(.turnDone(turnId: "t1")))
  #expect(m.handle(.helper(.walkEnd(walkId: "w", reason: .done))) == [.walkEnded(walkId: "w", reason: .done)])
}

@Test func aLookIsOnlyTakenWhileThatTurnThinks() {
  var m = askedHowTo()
  #expect(m.handle(.helper(.walkLook(turnId: "nope", walkId: "w"))).isEmpty)
  _ = m.handle(.helper(.turnDone(turnId: "t1")))
  #expect(m.handle(.helper(.walkLook(turnId: "t1", walkId: "w"))).isEmpty)
}

// ---- WalkTracker ----

@Test func aClickWaitsALittleForThePageToReact() {
  var tracker = WalkTracker(waitFor: .click, startedAt: 0)
  #expect(tracker.due == nil)
  tracker.note(.clickedTarget, at: 10)
  #expect(tracker.due == 10.8)
  // The click opened a menu: the picture waits for it, but not long.
  tracker.note(.menu, at: 10.2)
  #expect(tracker.due == 11.0)
  #expect(tracker.report(walkId: "w", step: 1, front: nil).happened == [.clickedTarget, .menu])
}

@Test func onATypingStepAClickIntoTheBoxIsNotTheStepButTypingIs() {
  var tracker = WalkTracker(waitFor: .type, startedAt: 0)
  tracker.note(.clickedTarget, at: 1)
  #expect(!tracker.counts)
  #expect(tracker.due == nil)
  tracker.note(.typed, at: 2)
  tracker.note(.typed, at: 2.4)
  #expect(tracker.counts)
  #expect(tracker.due == 3.9)
}

@Test func longTypingIsWaitedForUntilThePause() {
  var tracker = WalkTracker(waitFor: .type, startedAt: 0)
  for second in stride(from: 1.0, through: 9.0, by: 0.5) { tracker.note(.typed, at: second) }
  #expect(tracker.due == 10.5)
}

@Test func aWaitNeverGoesPastFiveSecondsWithoutTyping() {
  var tracker = WalkTracker(waitFor: .click, startedAt: 0)
  for second in stride(from: 1.0, through: 8.0, by: 0.5) { tracker.note(.page, at: second) }
  #expect(tracker.due == 6.0)
}

@Test func aMissedClickSaysWhereItLanded() {
  var tracker = WalkTracker(waitFor: .click, startedAt: 0)
  tracker.note(.clickedElsewhere, at: 1, point: WalkPoint(x: 12, y: 980))
  #expect(tracker.report(walkId: "w", step: 2, front: nil) == WalkReport(walkId: "w", step: 2, happened: [.clickedElsewhere], at: WalkPoint(x: 12, y: 980)))
}

@Test func aMinuteWithNothingDoneIsIdle() {
  var tracker = WalkTracker(waitFor: .click, startedAt: 100)
  #expect(!tracker.isIdle(at: 159))
  #expect(tracker.isIdle(at: 160))
  tracker.note(.typed, at: 150)
  #expect(!tracker.isIdle(at: 200))
}

@Test func aClickNearTheLoopCountsAsOnIt() {
  let button = CGRect(x: 100, y: 100, width: 80, height: 30)
  #expect(walkClickHits(CGPoint(x: 120, y: 110), targets: [button]))
  #expect(walkClickHits(CGPoint(x: 95, y: 140), targets: [button]))
  #expect(!walkClickHits(CGPoint(x: 400, y: 400), targets: [button]))
}

// ---- scroll steps: the next button is further down the page ----

@Test func aScrollStepDrawsAnArrowInTheMiddleOfThePageNotACircle() {
  let page = ScreenMark(x: 100, y: 100, width: 800, height: 800)
  let scroll = WalkStep(walkId: "w", step: 2, goal: "Merge it", marks: [page], waitFor: .scrollDown)
  #expect(
    scroll.shownMarks == [ScreenMark(x: 470, y: 420, width: 60, height: 160, style: .scrollDown, label: "Scroll down")])
  #expect(step.shownMarks == [mark])  // a click step is still circled
  // What GPT-6 Luna really sent once: the middle of the page as its corner.
  let offScreen = ScreenMark(x: 500, y: 500, width: 970, height: 950, style: .arrow)
  let odd = WalkStep(walkId: "w", step: 2, goal: "Merge it", marks: [offScreen], waitFor: .scrollDown)
  #expect(odd.shownMarks.map { [$0.x, $0.y] } == [[470, 420]])
}

@Test func aScrollStepWaitsUntilThePageStopsMoving() {
  var tracker = WalkTracker(waitFor: .scrollDown, startedAt: 0)
  tracker.scroll(by: -10, at: 1)  // a finger resting on the trackpad
  #expect(tracker.due == nil)
  for second in stride(from: 2.0, through: 9.0, by: 0.25) { tracker.scroll(by: -30, at: second) }
  #expect(tracker.due == 9.8)
  #expect(tracker.report(walkId: "w", step: 2, front: nil).happened == [.scrolled])
}

@Test func aClickIntoThePageIsNotTheScroll() {
  var tracker = WalkTracker(waitFor: .scrollDown, startedAt: 0)
  tracker.note(.clickedTarget, at: 1)
  #expect(tracker.due == nil)
}

@Test func scrollingOnAClickStepIsNotTheStep() {
  var tracker = WalkTracker(waitFor: .click, startedAt: 0)
  tracker.scroll(by: -500, at: 1)
  #expect(tracker.due == nil)
}
