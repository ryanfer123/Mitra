// Which answers become a take, what is in it, and how takes are kept.
import Foundation
import Testing

@testable import MitraCore

private let second = Data(count: 48_000)
private let figure = #"engine = Figure("Rocket engine", [shell])"#

/// An answer of two sentences that draws a rocket engine.
private func answer(_ id: String = "t1") -> [HelperMessage] {
  [
    .turnDrawing(turnId: id, line: 0, code: "root = Stack([engine])"),
    .turnDrawing(turnId: id, line: 0, code: figure),
    .turnSpeech(turnId: id, line: 0, pcm: second), .turnSpeech(turnId: id, line: 0, pcm: second),
    .turnSpeechEnd(turnId: id, line: 0, text: "This is a rocket engine."),
    .turnDrawing(turnId: id, line: 1, code: "shell = Box([1,1,1])"),
    .turnSpeech(turnId: id, line: 1, pcm: second), .turnSpeechEnd(turnId: id, line: 1, text: "It has a shell."),
  ]
}

private func recorder(_ messages: [HelperMessage], started: Int) -> TakeRecorder {
  var recorder = TakeRecorder()
  for message in messages { recorder.hear(message) }
  if started >= 0 { for line in 0...started { recorder.lineStarted(line) } }
  return recorder
}

@Test func aWhole3DAnswerBecomesATake() throws {
  var r = recorder(answer(), started: 1)
  let kept = r.finish(dark: true)
  let (take, voice) = try #require(kept)
  #expect(take.id == "t1" && take.dark)
  #expect(take.lines == [.init(line: 0, text: "This is a rocket engine.", seconds: 2), .init(line: 1, text: "It has a shell.", seconds: 1)])
  #expect(take.draws.count == 3)
  #expect(voice.count == 3 * 48_000)
  let rKept = r.finish(dark: true)  // only once
  #expect(rKept == nil)
}

@Test func whatWasNeverSpokenIsLeftOut() throws {
  var r = recorder(answer(), started: 0)
  let kept = r.finish(dark: false)
  let (take, voice) = try #require(kept)
  #expect(take.lines.map(\.line) == [0])
  #expect(take.draws.count == 2)
  #expect(voice.count == 2 * 48_000)
}

@Test func anAnswerStoppedBeforeItsFirstWordIsNoTake() {
  var r = recorder(answer(), started: -1)
  let rKept = r.finish(dark: false)
  #expect(rKept == nil)
}

@Test func aSentenceCutOffInTheMiddleIsLeftOut() throws {
  var r = recorder(Array(answer().dropLast()), started: 1)
  let kept = r.finish(dark: false)
  let (take, _) = try #require(kept)
  #expect(take.lines.map(\.line) == [0])
}

@Test func cardsAndPlainTalkAreNoTake() {
  var talk = recorder([.turnSpeech(turnId: "a", line: 0, pcm: second), .turnSpeechEnd(turnId: "a", line: 0, text: "Hi.")], started: 0)
  let talkKept = talk.finish(dark: false)
  #expect(talkKept == nil)
  var cards = recorder(
    [
      .turnDrawing(turnId: "b", line: 0, code: "root = Stack([n])"), .turnDrawing(turnId: "b", line: 0, code: #"n = News(1, "Figure(", "x")"#),
      .turnSpeech(turnId: "b", line: 0, pcm: second), .turnSpeechEnd(turnId: "b", line: 0, text: "News."),
    ], started: 0)
  let cardsKept = cards.finish(dark: false)
  #expect(cardsKept == nil)
}

@Test func aChangeCarriesTheDrawingItChanged() throws {
  var r = recorder(answer(), started: 1)
  _ = r.finish(dark: false)
  // A plain answer in between leaves the drawing where it is.
  r.hear(.turnSpeech(turnId: "t2", line: 0, pcm: second))
  r.hear(.turnSpeechEnd(turnId: "t2", line: 0, text: "Sure."))
  r.lineStarted(0)
  let rKept = r.finish(dark: false)
  #expect(rKept == nil)

  r.hear(.turnDrawing(turnId: "t3", line: 0, code: "shell = Box([2,2,2])"))
  r.hear(.turnSpeech(turnId: "t3", line: 0, pcm: second))
  r.hear(.turnSpeechEnd(turnId: "t3", line: 0, text: "Bigger now."))
  r.lineStarted(0)
  let kept = r.finish(dark: false)
  let (take, _) = try #require(kept)
  #expect(take.before == ["root = Stack([engine])", figure, "shell = Box([1,1,1])"])
  #expect(take.draws.map(\.code) == ["shell = Box([2,2,2])"])
}

@Test func theVoiceOfAnInterruptedAnswerDoesNotLeakIntoTheNext() throws {
  var r = recorder(answer("old"), started: 0)
  for message in answer("new") { r.hear(message) }
  r.lineStarted(0)
  r.lineStarted(1)
  let kept = r.finish(dark: false)
  let (take, voice) = try #require(kept)
  #expect(take.id == "new" && voice.count == 3 * 48_000)
}

@Test func whatStillComesOfAnOldAnswerIsIgnored() {
  var r = TakeRecorder()
  for message in answer("new") { r.hear(message, during: "new") }
  r.hear(.turnSpeech(turnId: "old", line: 5, pcm: second), during: "new")
  r.lineStarted(1)
  #expect(r.listeningTo == "new")
  let kept = r.finish(dark: false)
  #expect(kept?.take.lines.count == 2)
}

@Test func takesAreKeptPrunedAndCleared() throws {
  let folder = FileManager.default.temporaryDirectory.appending(path: "takes-\(UUID().uuidString)")
  defer { try? FileManager.default.removeItem(at: folder) }
  let store = TakeStore(folder: folder)
  #expect(store.ids().isEmpty)
  for i in 0..<3 {
    let take = Take(id: "turn-\(i)", dark: false, before: [], draws: [], lines: [])
    try store.save(take)
    #expect(store.take(take.id) == take)
    try Data([1]).write(to: store.voice(of: take.id))
    Thread.sleep(forTimeInterval: 0.02)
  }
  try store.save(Take(id: "half", dark: false, before: [], draws: [], lines: []))  // its voice never came
  #expect(store.ids() == ["turn-2", "turn-1", "turn-0"])
  #expect(store.prune(keeping: 2) == ["turn-0"])
  #expect(store.ids() == ["turn-2", "turn-1"])
  #expect(throws: (any Error).self) { try store.save(Take(id: "../out", dark: false, before: [], draws: [], lines: [])) }
  store.clear()
  #expect(store.ids().isEmpty)
}

@Test func clipsGetAPlainFileName() throws {
  #expect(clipFileName("Rocket engine") == "Rocket engine.mp4")
  #expect(clipFileName("AC/DC: how it  works") == "AC DC how it works.mp4")
  #expect(clipFileName("...") == "Mitra clip.mp4")
  #expect(clipFileName("") == "Mitra clip.mp4")
  let folder = FileManager.default.temporaryDirectory.appending(path: "names-\(UUID().uuidString)")
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  defer { try? FileManager.default.removeItem(at: folder) }
  #expect(freeURL("A.mp4", in: folder).lastPathComponent == "A.mp4")
  try Data().write(to: folder.appending(path: "A.mp4"))
  #expect(freeURL("A.mp4", in: folder).lastPathComponent == "A 2.mp4")
}
