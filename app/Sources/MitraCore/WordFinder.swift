// Finds where some words are written on the screen, so a walkthrough circles the button itself.
//
//   AI: "circle the thing that says Merge pull request, about here" (it only estimates from a picture)
//     ──▶ findWords   reads a fresh picture with Apple's text reader and returns every place it says that
//     ──▶ WalkStep.placed(on:)   moves the circle to the best of those places
//
// Where it fits: AppController calls this just before it draws a step's circle. The reading happens on
// this Mac. The picture and the words are never saved, logged or sent anywhere by this file.

import CoreGraphics
import Foundation
import Vision

/// One place on the display where the words were found.
public struct FoundWords: Equatable, Sendable {
  /// 0..1000 from the top left, like a ScreenMark.
  public var box: CGRect
  /// The line says only these words, as a button does. False when they are part of a sentence.
  public var alone: Bool

  public init(box: CGRect, alone: Bool) {
    self.box = box
    self.alone = alone
  }
}

/// Every place in `image` that says `words`. Upper and lower case don't matter. Empty if there is none.
public func findWords(_ words: String, in image: CGImage) -> [FoundWords] {
  let wanted = words.trimmingCharacters(in: .whitespacesAndNewlines)
  guard !wanted.isEmpty else { return [] }
  let request = VNRecognizeTextRequest()
  request.recognitionLevel = .accurate
  request.usesLanguageCorrection = false  // button names and file names aren't sentences
  guard (try? VNImageRequestHandler(cgImage: image).perform([request])) != nil else { return [] }
  return (request.results ?? []).compactMap { line in
    guard let text = line.topCandidates(1).first,
      let range = text.string.range(of: wanted, options: [.caseInsensitive, .diacriticInsensitive]),
      let found = try? text.boundingBox(for: range)
    else { return nil }
    let box = found.boundingBox  // 0..1 from the bottom left
    // A button's icon can be read as a stray character or two, so a little extra still counts as alone.
    return FoundWords(
      box: CGRect(x: box.minX * 1000, y: (1 - box.maxY) * 1000, width: box.width * 1000, height: box.height * 1000),
      alone: text.string.count <= wanted.count + 3)
  }
}

extension WalkStep {
  /// This step with its circle moved onto the words it names. Of several places, the one nearest to
  /// the AI's estimate wins, and a button wins over the same words inside a sentence. With no place
  /// found (an icon, say) the AI's own circle stays.
  public func placed(on found: [FoundWords], display: CGSize) -> WalkStep {
    guard waitFor == .click, let guess = marks.first, display.width > 0, display.height > 0 else { return self }
    let sentencePenalty = 150.0
    func distance(_ each: FoundWords) -> Double {
      hypot(each.box.midX - (guess.x + guess.width / 2), each.box.midY - (guess.y + guess.height / 2))
        + (each.alone ? 0 : sentencePenalty)
    }
    guard let best = found.min(by: { distance($0) < distance($1) }) else { return self }
    // Room around the words for the button's own edge: 14 points at the sides, 9 above and below.
    let box = best.box.insetBy(dx: -14 / display.width * 1000, dy: -9 / display.height * 1000)
    var step = self
    step.marks = [ScreenMark(x: box.minX, y: box.minY, width: box.width, height: box.height, style: .ring, label: guess.label)]
    return step
  }
}
