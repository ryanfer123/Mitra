import CoreGraphics
import Foundation
import ImageIO
import Testing

@testable import MitraCore

// ---- helpers ---------------------------------------------------------------------------------

/// A plain white picture, like a screenshot of an empty screen.
private func whiteImage(width: Int, height: Int) -> CGImage {
  let context = CGContext(
    data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
    space: CGColorSpace(name: CGColorSpace.sRGB)!,
    bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
  context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 1))
  context.fill(CGRect(x: 0, y: 0, width: width, height: height))
  return context.makeImage()!
}

/// Decoded JPEG pixels, readable by position. (0, 0) is the TOP left, like the mark points.
private struct Pixels: CustomStringConvertible {
  var description: String { "Pixels(\(width)x\(height))" }
  let width: Int
  let height: Int
  private let bytes: [UInt8]  // RGBA, rows stored top to bottom

  init(jpeg: Data) {
    let image = CGImageSourceCreateWithData(jpeg as CFData, nil)
      .flatMap { CGImageSourceCreateImageAtIndex($0, 0, nil) }!
    let w = image.width
    let h = image.height
    var buffer = [UInt8](repeating: 0, count: w * h * 4)
    buffer.withUnsafeMutableBytes { raw in
      let context = CGContext(
        data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8,
        bytesPerRow: w * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
      context.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
    }
    width = w
    height = h
    bytes = buffer
  }

  func rgb(_ x: Int, _ y: Int) -> (r: Int, g: Int, b: Int) {
    let i = (y * width + x) * 4
    return (Int(bytes[i]), Int(bytes[i + 1]), Int(bytes[i + 2]))
  }
  /// Strong red, allowing for JPEG blur.
  func isRed(_ x: Int, _ y: Int) -> Bool {
    let c = rgb(x, y)
    return c.r > 200 && c.g < 120 && c.b < 120
  }
  func isWhite(_ x: Int, _ y: Int) -> Bool {
    let c = rgb(x, y)
    return c.r > 235 && c.g > 235 && c.b > 235
  }
}

private let line = [CGPoint(x: 100, y: 100), CGPoint(x: 300, y: 100)]

// ---- makeSnapshot: size -------------------------------------------------------------------------

@Test func aBigImageIsShrunkSoItsLongerSideIs2048() throws {
  let jpeg = try #require(makeSnapshot(whiteImage(width: 4000, height: 2000), mark: nil, displaySize: CGSize(width: 2000, height: 1000)))
  let p = Pixels(jpeg: jpeg)
  #expect(p.width == 2048)
  #expect(p.height == 1024)
}

@Test func aTallImageIsShrunkByItsHeight() throws {
  let jpeg = try #require(makeSnapshot(whiteImage(width: 1000, height: 4096), mark: nil, displaySize: CGSize(width: 500, height: 2048)))
  let p = Pixels(jpeg: jpeg)
  #expect(p.height == 2048)
  #expect(p.width == 500)
}

@Test func aSmallImageIsNeverEnlarged() throws {
  let jpeg = try #require(makeSnapshot(whiteImage(width: 1000, height: 500), mark: nil, displaySize: CGSize(width: 1000, height: 500)))
  let p = Pixels(jpeg: jpeg)
  #expect(p.width == 1000)
  #expect(p.height == 500)
}

@Test func theOutputIsAJpeg() throws {
  let jpeg = try #require(makeSnapshot(whiteImage(width: 100, height: 100), mark: nil, displaySize: CGSize(width: 100, height: 100)))
  #expect(Array(jpeg.prefix(3)) == [0xFF, 0xD8, 0xFF])  // every JPEG starts with these bytes
}

// ---- makeSnapshot: the mark ------------------------------------------------------------------------

@Test func theMarkIsRedWhereItWasDrawnAndTheRightWayUp() throws {
  let jpeg = try #require(makeSnapshot(whiteImage(width: 1000, height: 500), mark: line, displaySize: CGSize(width: 1000, height: 500)))
  let p = Pixels(jpeg: jpeg)
  #expect(p.isRed(200, 100))
  // If the picture were upside down, the mark would be at y = 400 and this spot would be red.
  #expect(p.isWhite(200, 400))
  #expect(p.isWhite(200, 100 + 40))  // well below the line (and its glow) is untouched
}

@Test func theMarkIsFiveDisplayPointsWide() throws {
  let jpeg = try #require(makeSnapshot(whiteImage(width: 1000, height: 500), mark: line, displaySize: CGSize(width: 1000, height: 500)))
  let p = Pixels(jpeg: jpeg)
  // The line is centred on y = 100, so it covers pixel rows 98 to 101 completely.
  #expect(p.isRed(200, 98))
  #expect(p.isRed(200, 101))
  #expect(!p.isRed(200, 110))
}

@Test func theMarkLandsInTheRightPlaceWhenTheImageHasTwiceAsManyPixelsAsThePoints() throws {
  let jpeg = try #require(makeSnapshot(whiteImage(width: 2000, height: 1000), mark: line, displaySize: CGSize(width: 1000, height: 500)))
  let p = Pixels(jpeg: jpeg)
  #expect(p.width == 2000)
  #expect(p.isRed(400, 200))
  #expect(p.isWhite(400, 800))
  // Twice the pixels means the 5-point line is 10 pixels thick.
  #expect(p.isRed(400, 196))
  #expect(p.isRed(400, 203))
}

@Test func theMarkLandsInTheRightPlaceWhenTheImageHasFewerPixelsThanThePoints() throws {
  let jpeg = try #require(makeSnapshot(whiteImage(width: 500, height: 250), mark: line, displaySize: CGSize(width: 1000, height: 500)))
  let p = Pixels(jpeg: jpeg)
  #expect(p.width == 500)
  #expect(p.isRed(100, 50))
  #expect(p.isWhite(100, 200))
}

@Test func theMarkSurvivesShrinkingABigImage() throws {
  // 4000 x 2000 pixels on a 2000 x 1000 point display: point (200, 100) is pixel (400, 200),
  // then the 2048 limit scales that by 0.512 to (204.8, 102.4).
  let jpeg = try #require(makeSnapshot(whiteImage(width: 4000, height: 2000), mark: line, displaySize: CGSize(width: 2000, height: 1000)))
  let p = Pixels(jpeg: jpeg)
  #expect(p.width == 2048)
  #expect(p.isRed(205, 102))
  #expect(p.isWhite(205, 900))
}

// ---- makeSnapshot: odd input -------------------------------------------------------------------------

@Test func anEmptyMarkListGivesAPlainPicture() throws {
  let jpeg = try #require(makeSnapshot(whiteImage(width: 200, height: 100), mark: [], displaySize: CGSize(width: 200, height: 100)))
  let p = Pixels(jpeg: jpeg)
  #expect(p.isWhite(100, 50))
}

@Test func aZeroDisplaySizeSkipsTheMarkInsteadOfCrashing() throws {
  let jpeg = try #require(makeSnapshot(whiteImage(width: 200, height: 100), mark: line, displaySize: .zero))
  let p = Pixels(jpeg: jpeg)
  #expect(p.width == 200)
  #expect(p.isWhite(100, 50))
}

@Test func aSinglePointMakesNoMark() throws {
  let jpeg = try #require(makeSnapshot(whiteImage(width: 200, height: 100), mark: [CGPoint(x: 100, y: 50)], displaySize: CGSize(width: 200, height: 100)))
  let p = Pixels(jpeg: jpeg)
  #expect(p.isWhite(100, 50))
}

@Test func snapshotsCanBeMadeOffTheMainThread() async throws {
  let image = whiteImage(width: 400, height: 200)
  let data = await Task.detached { makeSnapshot(image, mark: line, displaySize: CGSize(width: 400, height: 200)) }.value
  #expect(data != nil)
}

// ---- snapshotsToSend ---------------------------------------------------------------------------------------

private func snap(_ n: UInt8) -> Snapshot { Snapshot(jpeg: Data([n]), markedAt: Double(n)) }

@Test func sixMarksAndAFinalGiveFiveItemsLatestMarksFirst() {
  let marks = (1...6).map { snap(UInt8($0)) }
  let final = snap(99)
  #expect(snapshotsToSend(marks: marks, final: final) == [snap(3), snap(4), snap(5), snap(6), final])
}

@Test func noFinalGivesOnlyTheLatestFourMarks() {
  let marks = (1...6).map { snap(UInt8($0)) }
  #expect(snapshotsToSend(marks: marks, final: nil) == [snap(3), snap(4), snap(5), snap(6)])
}

@Test func fewMarksAreAllKept() {
  #expect(snapshotsToSend(marks: [snap(1)], final: snap(9)) == [snap(1), snap(9)])
  #expect(snapshotsToSend(marks: [], final: nil).isEmpty)
  #expect(snapshotsToSend(marks: [], final: snap(9)) == [snap(9)])
}

// ---- makeSnapshot: the walkthrough grid ---------------------------------------------------------

@Test func aWalkthroughPictureHasFaintBlueLinesEveryTenthAndIsOtherwiseUntouched() throws {
  let jpeg = try #require(
    makeSnapshot(whiteImage(width: 1000, height: 500), mark: nil, displaySize: CGSize(width: 1000, height: 500), grid: true))
  let p = Pixels(jpeg: jpeg)
  // On the line at 500 of 1000 across: blue, faint.
  let onLine = p.rgb(500, 250)
  #expect(onLine.b > onLine.r + 20)
  // Between lines: still white.
  #expect(p.isWhite(550, 275))
  // Without the grid, the same spot stays white.
  let plain = Pixels(jpeg: try #require(makeSnapshot(whiteImage(width: 1000, height: 500), mark: nil, displaySize: CGSize(width: 1000, height: 500))))
  #expect(plain.isWhite(500, 250))
}
