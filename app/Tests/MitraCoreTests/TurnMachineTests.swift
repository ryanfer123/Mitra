import Foundation
import Synchronization
import Testing

@testable import MitraCore

// ---- helpers ---------------------------------------------------------------------------------

/// Hands out "t1", "t2", ... so tests can predict every turn ID.
private func makeMachine() -> TurnMachine {
  let counter = Mutex(0)
  return TurnMachine(makeId: { counter.withLock { n in n += 1; return "t\(n)" } })
}

private let pcm = Data([1, 2, 3, 4])

/// Starts turn t1 and leaves the machine listening.
private func listening() -> TurnMachine {
  var m = makeMachine()
  _ = m.handle(.hotkey(.start))
  return m
}

/// Listening, then committed: thinking.
private func thinking() -> TurnMachine {
  var m = listening()
  _ = m.handle(.hotkey(.commit))
  return m
}

/// Thinking, then one speech piece and playbackStarted: speaking.
private func speaking() -> TurnMachine {
  var m = thinking()
  _ = m.handle(.helper(.turnSpeech(turnId: "t1", line: 0, pcm: pcm)))
  _ = m.handle(.playbackStarted)
  return m
}

// ---- the happy path ----------------------------------------------------------------------------

@Test func startCommitSoundDoneFinishedWalksThroughEveryState() {
  var m = makeMachine()
  #expect(m.state == .idle)
  #expect(m.handle(.hotkey(.start)) == [.clearHighlights, .startMic, .startMarks, .send(.turnStart(turnId: "t1"))])
  #expect(m.state == .listening)
  #expect(m.handle(.hotkey(.commit)) == [.stopMic, .send(.turnEnd(turnId: "t1")), .finishMarks(turnId: "t1")])
  #expect(m.state == .thinking)
  #expect(m.handle(.helper(.turnTranscribed(turnId: "t1"))) == [.endQuestion])
  #expect(m.handle(.helper(.turnSpeech(turnId: "t1", line: 0, pcm: pcm))) == [.play(line: 0, pcm: pcm)])
  #expect(m.state == .thinking)  // sound has arrived but is not playing yet
  #expect(m.handle(.playbackStarted).isEmpty)
  #expect(m.state == .speaking)
  #expect(m.handle(.helper(.turnSpeechEnd(turnId: "t1", line: 0))) == [.endLine(0)])
  #expect(m.handle(.helper(.turnDone(turnId: "t1"))).isEmpty)
  #expect(m.state == .speaking)  // still playing
  #expect(m.handle(.linePlayed(0)).isEmpty)
  #expect(m.handle(.playbackFinished).isEmpty)
  #expect(m.state == .idle)
}

@Test func playbackFinishingBeforeDoneStaysSpeakingUntilDone() {
  var m = speaking()
  _ = m.handle(.linePlayed(0))
  _ = m.handle(.playbackFinished)
  #expect(m.state == .speaking)
  _ = m.handle(.helper(.turnDone(turnId: "t1")))
  #expect(m.state == .idle)
}

@Test func aPauseInTheMiddleOfAnAnswerIsKnownUntilMoreSoundComes() {
  var m = speaking()
  #expect(!m.isPausedMidAnswer)  // line 0 is playing
  _ = m.handle(.playbackFinished)
  #expect(m.isPausedMidAnswer)  // the opening line is over, and the answer is still being planned
  _ = m.handle(.helper(.turnSpeech(turnId: "t1", line: 1, pcm: pcm)))
  #expect(!m.isPausedMidAnswer)
  _ = m.handle(.helper(.turnDone(turnId: "t1")))
  _ = m.handle(.playbackFinished)
  #expect(!m.isPausedMidAnswer)  // over, not paused
  #expect(m.state == .idle)
}

@Test func aNoticeFromTheHelperNeverChangesTheTurn() {
  var m = speaking()
  #expect(m.handle(.helper(.notice(message: "Can't reach Sarvam. Using your Mac's voice."))).isEmpty)
  #expect(m.state == .speaking)
}

@Test func theSpeakerRunningDryBetweenTwoLinesDoesNotEndTheTurn() {
  var m = speaking()
  _ = m.handle(.playbackFinished)  // ran dry after line 0
  #expect(m.handle(.helper(.turnSpeech(turnId: "t1", line: 1, pcm: pcm))) == [.play(line: 1, pcm: pcm)])
  // done arrives, but line 1 is still queued/playing: the earlier finish must not count.
  _ = m.handle(.helper(.turnDone(turnId: "t1")))
  #expect(m.state == .speaking)
  _ = m.handle(.playbackFinished)
  #expect(m.state == .idle)
}

@Test func doneWithNoSoundEndsTheTurnAtOnce() {
  var m = thinking()
  #expect(m.handle(.helper(.turnDone(turnId: "t1"))).isEmpty)
  #expect(m.state == .idle)
}

@Test func micAudioIsForwardedOnlyWhileListening() {
  var m = listening()
  #expect(m.handle(.micAudio(pcm)) == [.send(.turnAudio(turnId: "t1", pcm: pcm))])
  _ = m.handle(.hotkey(.commit))
  #expect(m.handle(.micAudio(pcm)).isEmpty)
  var idle = makeMachine()
  #expect(idle.handle(.micAudio(pcm)).isEmpty)
}

// ---- interrupting ---------------------------------------------------------------------------------

@Test func startingWhileSpeakingCancelsThenStartsANewTurn() {
  var m = speaking()
  _ = m.handle(.linePlayed(0))
  #expect(
    m.handle(.hotkey(.start)) == [
      .clearHighlights, .stopPlayback, .send(.turnCancel(turnId: "t1", linesPlayed: 1)),
      .discardMarks, .startMic, .startMarks, .send(.turnStart(turnId: "t2")),
    ])
  #expect(m.state == .listening)
}

@Test func startingWhileThinkingCancelsWithZeroLines() {
  var m = thinking()
  #expect(
    m.handle(.hotkey(.start)) == [
      .clearHighlights, .stopPlayback, .send(.turnCancel(turnId: "t1", linesPlayed: 0)),
      .discardMarks, .startMic, .startMarks, .send(.turnStart(turnId: "t2")),
    ])
}

@Test func startingWhileStillListeningAlsoStopsTheMic() {
  var m = listening()
  #expect(
    m.handle(.hotkey(.start)) == [
      .clearHighlights, .stopMic, .stopPlayback, .send(.turnCancel(turnId: "t1", linesPlayed: 0)),
      .discardMarks, .startMic, .startMarks, .send(.turnStart(turnId: "t2")),
    ])
}

@Test func lateSoundFromTheOldTurnNeverPlays() {
  var m = speaking()
  _ = m.handle(.hotkey(.start))  // new turn t2
  #expect(m.handle(.helper(.turnSpeech(turnId: "t1", line: 1, pcm: pcm))).isEmpty)
  #expect(m.handle(.helper(.turnSpeechEnd(turnId: "t1", line: 1))).isEmpty)
  #expect(m.handle(.helper(.turnDone(turnId: "t1"))).isEmpty)
  #expect(m.handle(.helper(.turnFailed(turnId: "t1", message: "x"))).isEmpty)
  #expect(m.handle(.helper(.turnEmpty(turnId: "t1"))).isEmpty)
  #expect(m.state == .listening)
}

@Test func lineCountOnlyCountsDifferentLines() {
  var m = speaking()
  _ = m.handle(.linePlayed(0))
  _ = m.handle(.linePlayed(0))
  _ = m.handle(.linePlayed(1))
  #expect(m.handle(.escape) == [.clearHighlights, .stopPlayback, .send(.turnCancel(turnId: "t1", linesPlayed: 2))])
}

@Test func theNewTurnStartsItsLineCountAtZero() {
  var m = speaking()
  _ = m.handle(.linePlayed(0))
  _ = m.handle(.hotkey(.start))
  _ = m.handle(.hotkey(.commit))
  #expect(m.handle(.escape) == [.clearHighlights, .stopPlayback, .discardMarks, .send(.turnCancel(turnId: "t2", linesPlayed: 0))])
}

// ---- Esc and cancel -------------------------------------------------------------------------------------

@Test func escapeWhileThinkingOrSpeakingCancelsQuietly() {
  var a = thinking()
  #expect(a.handle(.escape) == [.clearHighlights, .stopPlayback, .discardMarks, .send(.turnCancel(turnId: "t1", linesPlayed: 0))])
  #expect(a.state == .idle)
  var b = speaking()
  _ = b.handle(.linePlayed(0))
  #expect(b.handle(.escape) == [.clearHighlights, .stopPlayback, .send(.turnCancel(turnId: "t1", linesPlayed: 1))])
  #expect(b.state == .idle)
}

@Test func escapeWhileIdleClearsHighlightsOnly() {
  var m = makeMachine()
  #expect(m.handle(.escape) == [.clearHighlights])
  #expect(m.state == .idle)
}

@Test func escapeWhileListeningActsLikeHotkeyCancel() {
  var m = listening()
  #expect(m.handle(.escape) == [.clearHighlights, .stopMic, .discardMarks, .send(.turnCancel(turnId: "t1", linesPlayed: 0))])
  #expect(m.state == .idle)
}

@Test func hotkeyCancelSendsCancelAndShowsNoMessage() {
  var m = listening()
  #expect(m.handle(.hotkey(.cancel)) == [.stopMic, .discardMarks, .send(.turnCancel(turnId: "t1", linesPlayed: 0))])
  #expect(m.state == .idle)
}

@Test func hotkeyCommitAndCancelOutsideListeningDoNothing() {
  var m = thinking()
  #expect(m.handle(.hotkey(.commit)).isEmpty)
  #expect(m.handle(.hotkey(.cancel)).isEmpty)
  #expect(m.state == .thinking)
  var idle = makeMachine()
  #expect(idle.handle(.hotkey(.commit)).isEmpty)
  #expect(idle.handle(.hotkey(.cancel)).isEmpty)
}

// ---- failures ------------------------------------------------------------------------------------------------

@Test func emptyTurnGoesIdleSilently() {
  var m = thinking()
  #expect(m.handle(.helper(.turnEmpty(turnId: "t1"))) == [.discardMarks])
  #expect(m.state == .idle)
}

@Test func failedTurnShowsItsMessage() {
  var m = thinking()
  #expect(m.handle(.helper(.turnFailed(turnId: "t1", message: "Sarvam key is missing"))) == [.discardMarks, .showMessage("Sarvam key is missing")])
  #expect(m.state == .idle)
}

@Test func failedTurnStopsSoundThatWasPlaying() {
  var m = speaking()
  #expect(
    m.handle(.helper(.turnFailed(turnId: "t1", message: "Connection lost"))) == [
      .stopPlayback, .send(.turnCancel(turnId: "t1", linesPlayed: 0)), .showMessage("Connection lost"),
    ])
  #expect(m.state == .idle)
}

@Test func failureMidAnswerTellsTheHelperHowMuchWasHeard() {
  var m = speaking()
  _ = m.handle(.linePlayed(0))
  let effects = m.handle(.helper(.turnFailed(turnId: "t1", message: "x")))
  #expect(effects.contains(.send(.turnCancel(turnId: "t1", linesPlayed: 1))))
}

@Test func brokenSpeakerEndsTheTurnWithAMessage() {
  var m = thinking()
  _ = m.handle(.helper(.turnSpeech(turnId: "t1", line: 0, pcm: pcm)))
  #expect(
    m.handle(.playbackFailed("No sound")) == [
      .stopPlayback, .discardMarks, .send(.turnCancel(turnId: "t1", linesPlayed: 0)), .showMessage("No sound"),
    ])
  #expect(m.state == .idle)
  #expect(m.handle(.playbackFailed("No sound")).isEmpty)
}

@Test func failedTurnAfterPlaybackFinishedDoesNotStopPlayback() {
  var m = speaking()
  _ = m.handle(.playbackFinished)
  #expect(m.handle(.helper(.turnFailed(turnId: "t1", message: "Late"))) == [.showMessage("Late")])
}

@Test func failedWhileStillListeningAlsoStopsTheMic() {
  var m = listening()
  #expect(m.handle(.helper(.turnFailed(turnId: "t1", message: "Key rejected"))) == [.stopMic, .discardMarks, .showMessage("Key rejected")])
  #expect(m.state == .idle)
}

@Test func micFailureCancelsAndShowsTheText() {
  var m = listening()
  #expect(
    m.handle(.micFailed("No microphone")) == [
      .stopMic, .discardMarks, .send(.turnCancel(turnId: "t1", linesPlayed: 0)), .showMessage("No microphone"),
    ])
  #expect(m.state == .idle)
}

@Test func micFailureOutsideListeningDoesNothing() {
  var m = thinking()
  #expect(m.handle(.micFailed("No microphone")).isEmpty)
  #expect(m.state == .thinking)
}

@Test func helperStoppingDuringATurnGoesIdleWithAMessage() {
  var thinkingMachine = thinking()
  #expect(thinkingMachine.handle(.helperStopped) == [.stopPlayback, .discardMarks, .showMessage("Something went wrong. Try again.")])
  #expect(thinkingMachine.state == .idle)
  var listeningMachine = listening()
  #expect(
    listeningMachine.handle(.helperStopped) == [
      .stopMic, .stopPlayback, .discardMarks, .showMessage("Something went wrong. Try again."),
    ])
  #expect(listeningMachine.state == .idle)
}

@Test func helperStoppingWhileIdleDoesNothing() {
  var m = makeMachine()
  #expect(m.handle(.helperStopped).isEmpty)
}

@Test func readyAndStrayEventsDoNothing() {
  var m = makeMachine()
  #expect(m.handle(.helper(.ready)).isEmpty)
  #expect(m.handle(.helper(.turnSpeech(turnId: "nope", line: 0, pcm: pcm))).isEmpty)
  #expect(m.handle(.playbackStarted).isEmpty)
  #expect(m.state == .idle)
  // A ready message in the middle of a turn changes nothing either.
  var t = thinking()
  #expect(t.handle(.helper(.ready)).isEmpty)
  #expect(t.state == .thinking)
}

// ---- marks and screen (Task 3) ------------------------------------------------------------------------

// Order matters: discardMarks sits right after the hardware stops and before any message goes out.

@Test func anInterruptedTurnDiscardsItsMarksBeforeTheNewTurnStarts() {
  var m = speaking()
  let effects = m.handle(.hotkey(.start))
  let discard = effects.firstIndex(of: .discardMarks)
  #expect(discard != nil)
  #expect(effects.firstIndex(of: .startMic) == discard.map { $0 + 1 })
  #expect(effects.suffix(3) == [.startMic, .startMarks, .send(.turnStart(turnId: "t2"))])
}

@Test func theFirstStartHasNothingToDiscard() {
  var m = makeMachine()
  #expect(!m.handle(.hotkey(.start)).contains(.discardMarks))
}

@Test func escapeAndHelperStopWhileSpeakingHaveNoMarksLeftToDiscard() {
  var a = speaking()
  #expect(a.handle(.escape) == [.clearHighlights, .stopPlayback, .send(.turnCancel(turnId: "t1", linesPlayed: 0))])
  var b = speaking()
  #expect(b.handle(.helperStopped) == [.stopPlayback, .showMessage("Something went wrong. Try again.")])
}

@Test func aFailedTurnWithUnheardSoundStopsItThenDiscardsMarksThenReports() {
  var m = thinking()  // sound arrived but has not started playing, so the state is still thinking
  _ = m.handle(.helper(.turnSpeech(turnId: "t1", line: 0, pcm: pcm)))
  #expect(
    m.handle(.helper(.turnFailed(turnId: "t1", message: "Lost"))) == [
      .stopPlayback, .discardMarks, .send(.turnCancel(turnId: "t1", linesPlayed: 0)), .showMessage("Lost"),
    ])
}

@Test func aFailedTurnWhileListeningStopsTheMicFirstThenDiscardsMarks() {
  var m = listening()
  _ = m.handle(.micAudio(pcm))
  let effects = m.handle(.helper(.turnFailed(turnId: "t1", message: "Nope")))
  #expect(effects == [.stopMic, .discardMarks, .showMessage("Nope")])
}

@Test func emptyAndFailedWhileSpeakingDiscardNothing() {
  var a = speaking()
  #expect(a.handle(.helper(.turnEmpty(turnId: "t1"))).isEmpty)
  var b = speaking()
  _ = b.handle(.playbackFinished)
  #expect(b.handle(.helper(.turnFailed(turnId: "t1", message: "x"))) == [.showMessage("x")])
}

@Test func emptyWhileListeningStopsTheMicAndDiscardsMarks() {
  var m = listening()
  #expect(m.handle(.helper(.turnEmpty(turnId: "t1"))) == [.stopMic, .discardMarks])
}

@Test func aBrokenSpeakerWhileSpeakingDiscardsNothing() {
  var m = speaking()
  #expect(
    m.handle(.playbackFailed("No sound")) == [
      .stopPlayback, .send(.turnCancel(turnId: "t1", linesPlayed: 0)), .showMessage("No sound"),
    ])
}

@Test func finishingATurnNormallyEmitsNoMarkEffects() {
  var m = speaking()
  #expect(m.handle(.helper(.turnDone(turnId: "t1"))).isEmpty)
  #expect(m.handle(.playbackFinished).isEmpty)
  #expect(m.state == .idle)
}

@Test func theScreenIsSentWhileThinkingForTheSameTurn() {
  var m = thinking()
  let screen = Screen(status: .shown, app: "Xcode", images: [Snapshot(jpeg: pcm, markedAt: 1.5)])
  #expect(m.handle(.screenReady(turnId: "t1", screen)) == [.send(.turnScreen(turnId: "t1", screen: screen))])
  #expect(m.state == .thinking)
}

@Test func aScreenForAnotherTurnOrStateIsIgnored() {
  let screen = Screen(status: .failed)
  var thinkingMachine = thinking()
  #expect(thinkingMachine.handle(.screenReady(turnId: "t0", screen)).isEmpty)
  var listeningMachine = listening()
  #expect(listeningMachine.handle(.screenReady(turnId: "t1", screen)).isEmpty)
  var speakingMachine = speaking()
  #expect(speakingMachine.handle(.screenReady(turnId: "t1", screen)).isEmpty)
  var idle = makeMachine()
  #expect(idle.handle(.screenReady(turnId: "t1", screen)).isEmpty)
}

@Test func theScreenOfAnInterruptedTurnNeverReachesTheNewOne() {
  var m = thinking()
  _ = m.handle(.hotkey(.start))  // t2 begins while t1's capture is still running
  _ = m.handle(.hotkey(.commit))
  #expect(m.handle(.screenReady(turnId: "t1", Screen(status: .shown))).isEmpty)
  #expect(m.handle(.screenReady(turnId: "t2", Screen(status: .shown))) == [.send(.turnScreen(turnId: "t2", screen: Screen(status: .shown)))])
}

// ---- drawings ------------------------------------------------------------------------------------

private func drawing(_ code: String, line: Int = 0, turn: String = "t1") -> TurnEvent {
  .helper(.turnDrawing(turnId: turn, line: line, code: code))
}

/// Speaking line 0, with one part drawn.
private func drawingTurn() -> TurnMachine {
  var m = speaking()
  _ = m.handle(drawing("a = Box()"))
  return m
}

@Test func theFirstDrawingOpensThePanelAndLaterOnesOnlyAdd() {
  var m = thinking()
  #expect(m.handle(drawing("a = Box()")) == [.startDrawing, .draw(line: 0, code: "a = Box()")])
  #expect(m.handle(drawing("b = Box()", line: 1)) == [.draw(line: 1, code: "b = Box()")])
}

@Test func aLineIsRevealedWhenItStartsPlaying() {
  var m = drawingTurn()
  #expect(m.handle(.lineStarted(1, seconds: 3)) == [.revealLine(1, seconds: 3)])
}

@Test func anAnswerWithoutDrawingsLeavesThePanelAlone() {
  var m = speaking()
  #expect(m.handle(.lineStarted(0, seconds: 3)).isEmpty)
  _ = m.handle(.helper(.turnDone(turnId: "t1")))
  #expect(m.handle(.playbackFinished).isEmpty)
  #expect(m.state == .idle)
}

@Test func aFirstDrawingThatComesLateIsRevealedAtOnce() {
  var m = speaking()
  _ = m.handle(.lineStarted(0, seconds: 3))
  #expect(
    m.handle(drawing("a = Box()"))
      == [.startDrawing, .draw(line: 0, code: "a = Box()"), .revealLine(0, seconds: 3)])
}

@Test func everyWayATurnCanEndFinishesTheDrawingOnce() {
  let endings: [(String, [TurnEvent])] = [
    ("normal end", [.helper(.turnDone(turnId: "t1")), .playbackFinished]),
    ("Esc", [.escape]),
    ("interrupted", [.hotkey(.start)]),
    ("turn failed", [.helper(.turnFailed(turnId: "t1", message: "x"))]),
    ("speaker failed", [.playbackFailed("x")]),
    ("helper stopped", [.helperStopped]),
  ]
  for (name, events) in endings {
    var m = drawingTurn()
    var effects = events.flatMap { m.handle($0) }
    effects += m.handle(.escape)  // whatever comes later must not finish it a second time
    #expect(effects.count { $0 == .finishDrawing } == 1, "\(name)")
  }
}

@Test func anOldTurnsDrawingNeverReachesTheNewOne() {
  var m = drawingTurn()
  _ = m.handle(.hotkey(.start))
  _ = m.handle(.hotkey(.commit))
  #expect(m.handle(drawing("late = Box()", turn: "t1")).isEmpty)
  #expect(
    m.handle(drawing("new = Box()", turn: "t2")) == [.startDrawing, .draw(line: 0, code: "new = Box()")])
}

@Test func aNewTurnForgetsWhichLineWasPlaying() {
  var m = speaking()
  _ = m.handle(.lineStarted(4, seconds: 3))
  _ = m.handle(.hotkey(.start))
  _ = m.handle(.hotkey(.commit))
  #expect(m.handle(drawing("a = Box()", turn: "t2")) == [.startDrawing, .draw(line: 0, code: "a = Box()")])
}

@Test func closingThePanelStopsThisDrawingButNotTheVoice() {
  var m = drawingTurn()
  #expect(m.handle(.drawingClosed) == [.finishDrawing])
  #expect(m.state == .speaking)
  #expect(m.handle(drawing("b = Box()")).isEmpty)
  #expect(m.handle(.lineStarted(1, seconds: 3)).isEmpty)
  #expect(m.handle(.escape).contains(.finishDrawing) == false)
  // The next question can draw again.
  _ = m.handle(.hotkey(.start))
  _ = m.handle(.hotkey(.commit))
  #expect(m.handle(drawing("c = Box()", turn: "t2")).first == .startDrawing)
}

@Test func closingThePanelAfterTheAnswerDoesNothing() {
  var m = makeMachine()
  #expect(m.handle(.drawingClosed).isEmpty)
}

// ---- cards: sources, photos and links ---------------------------------------------------------------

private let jpeg = Data([0xFF, 0xD8, 0xFF])

private func source(_ number: Int = 1, turn: String = "t1") -> TurnEvent {
  .helper(.turnSource(turnId: turn, number: number, url: "https://example.com/a"))
}

private func photo(_ number: Int = 1, turn: String = "t1") -> TurnEvent {
  .helper(.turnPhoto(turnId: turn, number: number, mime: "image/jpeg", data: jpeg))
}

/// The answer t1 is over: the voice finished and the helper is done.
private func answered() -> TurnMachine {
  var m = speaking()
  _ = m.handle(.helper(.turnDone(turnId: "t1")))
  _ = m.handle(.playbackFinished)
  return m
}

@Test func aSourceAndAPhotoOfTheLiveTurnGiveEffects() {
  var m = thinking()  // they may even come before the first drawing
  #expect(m.handle(source(2)) == [.addSource(number: 2, url: "https://example.com/a")])
  #expect(m.handle(photo(2)) == [.showPhoto(number: 2, mime: "image/jpeg", data: jpeg)])
  #expect(m.state == .thinking)  // and they never change what the agent is doing
}

@Test func aSourceOrPhotoOfAnOldTurnIsIgnored() {
  var m = speaking()
  _ = m.handle(.hotkey(.start))  // t2 starts
  _ = m.handle(.hotkey(.commit))
  #expect(m.handle(source(turn: "t1")).isEmpty)
  #expect(m.handle(photo(turn: "t1")).isEmpty)
}

@Test func aLatePhotoAfterTheAnswerEndedIsAccepted() {
  var m = answered()
  #expect(m.state == .idle)
  #expect(m.handle(photo(3)) == [.showPhoto(number: 3, mime: "image/jpeg", data: jpeg)])
  #expect(m.state == .idle)  // a photo never wakes anything up
  #expect(m.handle(source(3)).isEmpty)  // sources are only for the live turn
}

@Test func aPhotoOfAnInterruptedAnswerIsAcceptedUntilTheNextTurnStarts() {
  var m = speaking()
  _ = m.handle(.escape)
  #expect(m.handle(photo()) == [.showPhoto(number: 1, mime: "image/jpeg", data: jpeg)])
  _ = m.handle(.hotkey(.start))
  #expect(m.handle(photo()).isEmpty)
}

@Test func aPhotoIsRefusedOnceTheNextTurnHasStarted() {
  var m = answered()
  _ = m.handle(.hotkey(.start))
  #expect(m.handle(photo()).isEmpty)
  _ = m.handle(.hotkey(.cancel))
  #expect(m.handle(photo()).isEmpty)
}

@Test func afterTheUserClosedThePanelNeitherSourcesNorPhotosCount() {
  var m = drawingTurn()
  #expect(m.handle(source()) == [.addSource(number: 1, url: "https://example.com/a")])
  _ = m.handle(.drawingClosed)
  #expect(m.handle(source(2)).isEmpty)
  #expect(m.handle(photo(2)).isEmpty)
  _ = m.handle(.helper(.turnDone(turnId: "t1")))
  _ = m.handle(.linePlayed(0))
  _ = m.handle(.playbackFinished)
  #expect(m.state == .idle)
  #expect(m.handle(photo(2)).isEmpty)  // still closed after the answer
  // The next question starts afresh.
  _ = m.handle(.hotkey(.start))
  _ = m.handle(.hotkey(.commit))
  #expect(m.handle(source(1, turn: "t2")) == [.addSource(number: 1, url: "https://example.com/a")])
}

@Test func closingThePanelAfterTheAnswerAlsoStopsLatePhotos() {
  var m = answered()
  _ = m.handle(.drawingClosed)
  #expect(m.handle(photo()).isEmpty)
}

@Test func onlyHttpAndHttpsLinksWithAHostMayBeOpened() {
  #expect(openableLink("https://example.com/a?b=c")?.absoluteString == "https://example.com/a?b=c")
  #expect(openableLink("http://example.com") != nil)
  #expect(openableLink("javascript:alert(1)") == nil)
  #expect(openableLink("file:///etc/passwd") == nil)
  #expect(openableLink("") == nil)
  #expect(openableLink("https://") == nil)
  #expect(openableLink("ftp://example.com") == nil)
  #expect(openableLink("example.com") == nil)
  #expect(openableLink(" https://example.com") == nil)
}

// ---- screen highlights ------------------------------------------------------------------------------

@Test func penLinesComeOnlyForTheLiveTurn() {
  let spot = CanvasItem.spot("btn", ScreenAnchor(x: 100, y: 200, width: 80, height: 40))

  var idle = makeMachine()
  #expect(idle.handle(.helper(.canvasDraw(turnId: "t1", line: 0, item: spot))).isEmpty)

  var m = thinking()
  #expect(m.handle(.helper(.canvasDraw(turnId: "t1", line: 0, item: spot))) == [.drawCanvas(spot)])
  #expect(m.handle(.helper(.canvasDraw(turnId: "other", line: 0, item: spot))).isEmpty)
  #expect(m.state == .thinking)
}

@Test func newTurnAndEscapeEmitClearHighlights() {
  var m = speaking()
  #expect(m.handle(.hotkey(.start)).contains(.clearHighlights))

  var idle = makeMachine()
  #expect(idle.handle(.escape) == [.clearHighlights])
}

@Test func widgetPlaceEmitsForLiveTurnOnly() {
  let anchor = ScreenAnchor(x: 600, y: 200, width: 200, height: 300)

  var idle = makeMachine()
  #expect(idle.handle(.helper(.widgetPlace(turnId: "t1", anchor: anchor, size: .large))).isEmpty)

  var m = thinking()
  #expect(m.handle(.helper(.widgetPlace(turnId: "t1", anchor: anchor, size: .large))) == [.placeWidgets(anchor, .large)])
  #expect(m.handle(.helper(.widgetPlace(turnId: "t1", anchor: nil, size: .small))) == [.placeWidgets(nil, .small)])
  #expect(m.handle(.helper(.widgetPlace(turnId: "other", anchor: nil, size: .small))).isEmpty)
  #expect(
    m.handle(.helper(.widgetPlace(turnId: "t1", anchor: nil, besideVideo: true, size: .small)))
      == [.placeWidgets(nil, besideVideo: true, .small)])
}

// ---- answering a robot by voice ----------------------------------------------------------------

private let nova = RobotAnswer(id: "j1", robot: "Nova")

@Test func answeringARobotSkipsTheScreenAndSaysWhoWasTold() {
  var m = makeMachine()
  #expect(m.handle(.hotkey(.start, answering: nova)) == [.clearHighlights, .startMic, .send(.turnStart(turnId: "t1", jobId: "j1"))])
  #expect(m.handle(.hotkey(.commit)) == [.stopMic, .send(.turnEnd(turnId: "t1"))])
  #expect(m.state == .thinking)
  #expect(m.handle(.helper(.turnDone(turnId: "t1"))) == [.showMessage("Told Nova")])
  #expect(m.state == .idle)
}

@Test func anAnswerThatCouldNotBeGivenSaysWhy() {
  var m = makeMachine()
  _ = m.handle(.hotkey(.start, answering: nova))
  _ = m.handle(.hotkey(.commit))
  let effects = m.handle(.helper(.turnFailed(turnId: "t1", message: "Nova isn't waiting for an answer any more.")))
  #expect(effects.last == .showMessage("Nova isn't waiting for an answer any more."))
  #expect(!effects.contains(.showMessage("Told Nova")))
  #expect(m.state == .idle)
}

@Test func theNextTurnAsksTheMainAgentAgain() {
  var m = makeMachine()
  _ = m.handle(.hotkey(.start, answering: nova))
  _ = m.handle(.hotkey(.commit))
  _ = m.handle(.helper(.turnDone(turnId: "t1")))
  #expect(m.handle(.hotkey(.start)) == [.clearHighlights, .startMic, .startMarks, .send(.turnStart(turnId: "t2"))])
  #expect(m.handle(.hotkey(.commit)) == [.stopMic, .send(.turnEnd(turnId: "t2")), .finishMarks(turnId: "t2")])
  _ = m.handle(.helper(.turnSpeech(turnId: "t2", line: 0, pcm: pcm)))
  _ = m.handle(.playbackStarted)
  #expect(m.handle(.helper(.turnDone(turnId: "t2"))).isEmpty)
}

@Test func aStuckTurnEndsWithAMessage() {
  var m = thinking()
  #expect(m.liveTurnId == "t1")
  #expect(m.handle(.stalled(turnId: "t0")) == [])  // an older turn's clock: nothing
  #expect(
    m.handle(.stalled(turnId: "t1"))
      == [.clearHighlights, .stopPlayback, .discardMarks, .send(.turnCancel(turnId: "t1", linesPlayed: 0)),
        .showMessage("That took too long, so I stopped. Try again.")])
  #expect(m.state == .idle)
  var idle = makeMachine()
  #expect(idle.handle(.stalled(turnId: "")) == [])
  var l = listening()
  #expect(l.handle(.stalled(turnId: "t1")) == [])  // holding the keys is never "stuck"
}

// ---- questions that stay -----------------------------------------------------------------------

@Test func aQuestionIsAskedOnceTheAnswerIsOver() {
  var m = speaking()
  #expect(m.handle(.helper(.turnQuestion(turnId: "t1", text: "Which size?", options: ["27"]))).isEmpty)
  #expect(m.handle(.helper(.turnDone(turnId: "t1"))).isEmpty)  // still being spoken
  #expect(m.handle(.playbackFinished) == [.askQuestion(OpenQuestion(text: "Which size?", options: ["27"]))])
}

@Test func anInterruptedAnswerAsksNothing() {
  var m = speaking()
  _ = m.handle(.helper(.turnQuestion(turnId: "t1", text: "Which size?", options: [])))
  #expect(!m.handle(.escape).contains { if case .askQuestion = $0 { true } else { false } })
  _ = m.handle(.hotkey(.start))
  _ = m.handle(.hotkey(.commit))
  #expect(m.handle(.helper(.turnDone(turnId: "t2"))).isEmpty)  // and the old question never comes back
}

@Test func onlyHeardWordsEndTheQuestion() {
  var m = makeMachine()
  #expect(!m.handle(.hotkey(.start)).contains(.endQuestion))
  #expect(!m.handle(.hotkey(.commit)).contains(.endQuestion))
  #expect(m.handle(.helper(.turnEmpty(turnId: "t1"))) == [.discardMarks])  // nothing was said: it stays
  _ = m.handle(.hotkey(.start))
  _ = m.handle(.hotkey(.commit))
  #expect(m.handle(.helper(.turnTranscribed(turnId: "t2"))) == [.endQuestion])
}

@Test func aClickedAnswerIsATurnWithoutTheMicrophone() {
  var m = makeMachine()
  #expect(m.handle(.reply("27 inch")) == [.clearHighlights, .endQuestion, .send(.turnText(turnId: "t1", text: "27 inch"))])
  #expect(m.state == .thinking)
  #expect(m.handle(.helper(.turnSpeech(turnId: "t1", line: 0, pcm: pcm))) == [.play(line: 0, pcm: pcm)])
}

// ---- the pen (canvas) ----------------------------------------------------------------------------

private func pen(_ item: CanvasItem, line: Int, turn: String = "t1") -> TurnEvent {
  .helper(.canvasDraw(turnId: turn, line: line, item: item))
}

@Test func aPenLineWaitsForItsSentenceAndSpotsAndKeepsComeAtOnce() {
  var m = thinking()
  let spot = CanvasItem.spot("btn", ScreenAnchor(x: 1, y: 2, width: 3, height: 4))
  let keep = CanvasItem.keep("k", around: ["btn"])
  let circle = CanvasItem.circle("c", around: ["btn"])
  let note = CanvasItem.callout("n", at: "btn", text: "Here")
  #expect(m.handle(pen(spot, line: 1)) == [.drawCanvas(spot)])
  #expect(m.handle(pen(keep, line: 1)) == [.drawCanvas(keep)])
  #expect(m.handle(pen(circle, line: 0)).isEmpty)
  #expect(m.handle(pen(note, line: 1)).isEmpty)
  _ = m.handle(.helper(.turnSpeech(turnId: "t1", line: 0, pcm: pcm)))
  _ = m.handle(.playbackStarted)
  #expect(m.handle(.lineStarted(0, seconds: 2)) == [.drawCanvas(circle)])
  #expect(m.handle(.lineStarted(1, seconds: 2)) == [.drawCanvas(note)])
  // Its sentence is already playing: at once.
  let late = CanvasItem.spotlight("f", at: "btn")
  #expect(m.handle(pen(late, line: 1)) == [.drawCanvas(late)])
}

@Test func penLinesOfAnOldTurnAreDroppedAndANewTurnForgetsWaitingOnes() {
  var m = thinking()
  #expect(m.handle(pen(.callout("n", at: "x", text: "Hi"), line: 0, turn: "t0")).isEmpty)
  _ = m.handle(pen(.callout("n", at: "x", text: "Hi"), line: 3))
  _ = m.handle(.hotkey(.start))
  _ = m.handle(.hotkey(.commit))
  _ = m.handle(.helper(.turnSpeech(turnId: "t2", line: 0, pcm: pcm)))
  _ = m.handle(.playbackStarted)
  #expect(m.handle(.lineStarted(3, seconds: 1)).isEmpty)
}

@Test func anOrderShowsOneMoreNumberWithEachSentence() {
  var m = speaking()
  _ = m.handle(.lineStarted(0, seconds: 2))
  let steps = CanvasItem.order("o1", ["a", "b", "c"])
  #expect(m.handle(pen(steps, line: 1)).isEmpty)  // waits for its sentence
  #expect(m.handle(.lineStarted(1, seconds: 2)) == [.drawCanvas(steps)])
  #expect(m.handle(.lineStarted(2, seconds: 2)) == [.revealOrder(id: "o1", count: 2)])
  #expect(m.handle(.lineStarted(3, seconds: 2)) == [.revealOrder(id: "o1", count: 3)])
  // A new question forgets it.
  _ = m.handle(.hotkey(.start))
  _ = m.handle(.hotkey(.commit))
  _ = m.handle(.helper(.turnSpeech(turnId: "t2", line: 0, pcm: pcm)))
  _ = m.handle(.playbackStarted)
  #expect(m.handle(.lineStarted(4, seconds: 2)).isEmpty)
}

@Test func anOrderThatComesLateCatchesUpWithTheVoice() {
  var m = speaking()
  _ = m.handle(.lineStarted(2, seconds: 2))
  let steps = CanvasItem.order("o1", ["a", "b", "c"])
  #expect(m.handle(pen(steps, line: 1)) == [.drawCanvas(steps), .revealOrder(id: "o1", count: 2)])
}

@Test func aWalkthroughStepForgetsPenLinesOfTheAnswerItInterrupts() {
  var m = thinking()
  _ = m.handle(pen(.callout("n", at: "x", text: "Old"), line: 2))  // waits for a sentence that never comes
  _ = m.handle(.walk(WalkReport(walkId: "w", step: 1, happened: [.clickedTarget])))
  _ = m.handle(.playbackStarted)
  #expect(m.handle(.lineStarted(2, seconds: 1)).isEmpty)
}

// ---- a clicked card: Mitra says what came of it by itself ----

@Test func aFinishedCardStartsAnAnswerWithoutBeingAsked() {
  var m = makeMachine()
  #expect(m.handle(.cardFinished) == [.send(.turnCard(turnId: "t1"))])
  #expect(m.state == .thinking)
  #expect(m.handle(.helper(.turnSpeech(turnId: "t1", line: 0, pcm: pcm))) == [.play(line: 0, pcm: pcm)])
}

@Test func aFinishedCardWaitsUntilTheAnswerGoingOnIsOver() {
  var m = makeMachine()
  _ = m.handle(.reply("run the tests"))
  #expect(m.handle(.cardFinished).isEmpty)
  #expect(m.handle(.helper(.turnDone(turnId: "t1"))) == [.send(.turnCard(turnId: "t2"))])
}

@Test func aFinishedCardNeverCutsOffTheUserAndEscKeepsItQuiet() {
  var m = makeMachine()
  _ = m.handle(.hotkey(.start))
  #expect(m.handle(.cardFinished).isEmpty)
  #expect(m.state == .listening)
  #expect(!m.handle(.escape).contains(.send(.turnCard(turnId: "t2"))))
  #expect(m.state == .idle)
}
