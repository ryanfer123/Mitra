// Tests for finding a button's words on the screen and moving a walkthrough's circle onto them.
import AppKit
import MitraCore
import Testing

private let display = CGSize(width: 1000, height: 1000)

private func step(_ x: Double, _ y: Double, _ waitFor: WalkWait = .click) -> WalkStep {
  WalkStep(
    walkId: "w", step: 1, goal: "Merge it", marks: [ScreenMark(x: x, y: y, width: 100, height: 40)], waitFor: waitFor,
    words: "Merge pull request")
}

@Test func theCircleMovesFromTheGuessOntoTheWords() {
  let placed = step(230, 480).placed(on: [FoundWords(box: CGRect(x: 180, y: 500, width: 90, height: 14), alone: true)], display: display)
  #expect(placed.marks == [ScreenMark(x: 166, y: 491, width: 118, height: 32)])
}

@Test func aButtonWinsOverTheSameWordsInASentence() {
  let sentence = FoundWords(box: CGRect(x: 230, y: 400, width: 90, height: 14), alone: false)
  let button = FoundWords(box: CGRect(x: 180, y: 600, width: 90, height: 14), alone: true)
  #expect(step(230, 480).placed(on: [sentence, button], display: display).marks[0].y == 591)
}

@Test func withoutTheWordsTheGuessStaysAndAScrollStepIsLeftAlone() {
  #expect(step(230, 480).placed(on: [], display: display) == step(230, 480))
  let found = [FoundWords(box: CGRect(x: 1, y: 1, width: 1, height: 1), alone: true)]
  #expect(step(230, 480, .scrollDown).placed(on: found, display: display) == step(230, 480, .scrollDown))
}

@Test func wordsAreReadFromARealPicture() throws {
  let context = try #require(
    CGContext(
      data: nil, width: 1000, height: 600, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
  context.setFillColor(CGColor(gray: 1, alpha: 1))
  context.fill(CGRect(x: 0, y: 0, width: 1000, height: 600))
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(cgContext: context, flipped: false)
  // 100 from the left and 500 from the top: 0.1 across and about 0.85 down.
  ("Merge pull request" as NSString).draw(at: CGPoint(x: 100, y: 80), withAttributes: [.font: NSFont.systemFont(ofSize: 24)])
  NSGraphicsContext.restoreGraphicsState()
  let found = findWords("merge pull request", in: try #require(context.makeImage()))
  #expect(found.count == 1)
  let spot = try #require(found.first)
  #expect(spot.alone && abs(spot.box.minX - 100) < 10 && abs(spot.box.midY - 842) < 20)
  #expect(findWords("Confirm merge", in: try #require(context.makeImage())).isEmpty)
}
