// Tests for telling whether a page has changed, before a walkthrough takes its next picture.
import CoreGraphics
import MitraCore
import Testing

/// A white page with one dark box on it.
private func page(_ box: CGRect) throws -> ScreenLook {
  let context = try #require(
    CGContext(
      data: nil, width: 1470, height: 956, bitsPerComponent: 8, bytesPerRow: 0, space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
  context.setFillColor(CGColor(gray: 1, alpha: 1))
  context.fill(CGRect(x: 0, y: 0, width: 1470, height: 956))
  context.setFillColor(CGColor(gray: 0.1, alpha: 1))
  context.fill(box)
  let image = try #require(context.makeImage())
  return try #require(ScreenLook(image))
}

@Test func anotherPageLooksDifferentAndTheSamePageDoesNot() throws {
  let list = try page(CGRect(x: 100, y: 600, width: 900, height: 80))
  #expect(try page(CGRect(x: 100, y: 200, width: 900, height: 300)).differs(from: list))
  #expect(try !page(CGRect(x: 100, y: 600, width: 900, height: 80)).differs(from: list))
}

@Test func aBlinkingCursorIsNotAChange() throws {
  #expect(try !page(CGRect(x: 100, y: 600, width: 2, height: 20)).differs(from: page(.zero)))
}
