// Turns a screen capture (plus the user's red mark, if any) into a small JPEG for the AI, and picks
// which snapshots go with a question.
//
// Where it fits: the app captures the screen as a CGImage; makeSnapshot draws the mark on it, shrinks
// it and compresses it. snapshotsToSend then chooses which of the finished pictures to send. Only
// CoreGraphics and ImageIO are used (no AppKit), so this is safe on any thread and easy to test.
// Pictures stay in memory; nothing here writes to disk or logs image contents.

import CoreGraphics
import CoreText
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// The longer side of a snapshot never exceeds this many pixels (and a small image is never enlarged).
private let maxSide = 2048.0
/// The mark: #FF3B30, 5 display points wide.
private let markWidthInPoints = 5.0
private let markColorComponents: [CGFloat] = [1.0, 59.0 / 255.0, 48.0 / 255.0, 1.0]

/// Draws `points` (in a display of `displaySize`) onto `image`, shrinks it, and returns a JPEG.
///
/// `points` use the display's space: top left is 0,0 and y grows downward. `image` may have more or
/// fewer pixels than the display has points (Retina screens have 2x), so every point is scaled to
/// the output size before drawing. Returns nil only if the picture cannot be made.
/// `grid`: faint numbered lines every 100 of the 0..1000 scale the AI reads coordinates in. A
/// walkthrough's pictures carry it, because the AI places its circles more exactly with it.
public func makeSnapshot(_ image: CGImage, mark points: [CGPoint]?, displaySize: CGSize, grid: Bool = false) -> Data? {
  guard image.width > 0, image.height > 0 else { return nil }

  // 1. Output size: shrink so the longer side fits, keep the aspect ratio, never enlarge.
  let longest = Double(max(image.width, image.height))
  let shrink = min(1.0, maxSide / longest)
  let outWidth = max(1, Int((Double(image.width) * shrink).rounded()))
  let outHeight = max(1, Int((Double(image.height) * shrink).rounded()))

  // 2. A fresh opaque sRGB canvas (no alpha: JPEG has none). Drawing the image into it also
  //    converts the screen's own colour space to sRGB.
  guard let srgb = CGColorSpace(name: CGColorSpace.sRGB),
    let context = CGContext(
      data: nil, width: outWidth, height: outHeight, bitsPerComponent: 8, bytesPerRow: 0,
      space: srgb, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)
  else { return nil }
  context.interpolationQuality = .high
  context.draw(image, in: CGRect(x: 0, y: 0, width: outWidth, height: outHeight))

  // 3. The mark, only if there is a line to draw and a display size to scale from.
  if let points, points.count >= 2, displaySize.width > 0, displaySize.height > 0 {
    // Output pixels per display point, in each direction.
    let scaleX = Double(outWidth) / displaySize.width
    let scaleY = Double(outHeight) / displaySize.height
    let scale = (scaleX + scaleY) / 2

    // Points have y downward from the top; CGContext has y upward from the bottom. Flip y.
    func place(_ p: CGPoint) -> CGPoint {
      CGPoint(x: p.x * scaleX, y: Double(outHeight) - p.y * scaleY)
    }

    let red = CGColor(colorSpace: srgb, components: markColorComponents) ?? CGColor(red: 1, green: 0.23, blue: 0.19, alpha: 1)
    context.saveGState()
    // The glow is a soft red shadow with no offset, cast around the line by the stroke itself.
    context.setShadow(offset: .zero, blur: 6 * scale, color: red.copy(alpha: 0.8))
    context.setStrokeColor(red)
    context.setLineWidth(markWidthInPoints * scale)
    context.setLineCap(.round)
    context.setLineJoin(.round)
    context.beginPath()
    context.move(to: place(points[0]))
    for point in points.dropFirst() { context.addLine(to: place(point)) }
    context.strokePath()
    context.restoreGState()
  }

  if grid { drawGrid(in: context, width: outWidth, height: outHeight, space: srgb) }

  // 4. Compress to JPEG at quality 0.8.
  guard let finished = context.makeImage() else { return nil }
  let data = NSMutableData()
  guard let destination = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else {
    return nil
  }
  CGImageDestinationAddImage(
    destination, finished, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
  guard CGImageDestinationFinalize(destination) else { return nil }
  return data as Data
}

/// Thin blue lines at 100, 200 ... 900 across and down, each with its number at the edge. Blue, so
/// they can't be taken for the user's red marks.
private func drawGrid(in context: CGContext, width: Int, height: Int, space: CGColorSpace) {
  let w = Double(width)
  let h = Double(height)
  let line = CGColor(colorSpace: space, components: [0, 0.55, 1, 0.28]) ?? CGColor(gray: 0.5, alpha: 0.3)
  let ink = CGColor(colorSpace: space, components: [0, 0.43, 0.9, 0.85]) ?? CGColor(gray: 0.3, alpha: 0.8)
  let size = max(9, (w / 1389) * 11)
  let font = CTFontCreateWithName("Helvetica" as CFString, size, nil)
  context.saveGState()
  context.setStrokeColor(line)
  context.setLineWidth(max(1, w / 1400))
  for step in 1...9 {
    let x = w * Double(step) / 10
    let y = h * Double(step) / 10
    context.move(to: CGPoint(x: x, y: 0))
    context.addLine(to: CGPoint(x: x, y: h))
    context.move(to: CGPoint(x: 0, y: y))
    context.addLine(to: CGPoint(x: w, y: y))
  }
  context.strokePath()
  func label(_ text: String, at point: CGPoint) {
    let string = NSAttributedString(
      string: text,
      attributes: [
        NSAttributedString.Key(kCTFontAttributeName as String): font,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): ink,
      ])
    context.textPosition = point
    CTLineDraw(CTLineCreateWithAttributedString(string as CFAttributedString), context)
  }
  for step in 1...9 {
    let number = String(step * 100)
    // CoreGraphics counts y from the bottom; the scale counts it from the top.
    label(number, at: CGPoint(x: w * Double(step) / 10 + 2, y: h - size - 2))
    label(number, at: CGPoint(x: 2, y: h - h * Double(step) / 10 - size - 2))
  }
  context.restoreGState()
}

/// The latest 4 marks, oldest first, then the final one. At most 5 snapshots go with a question.
public func snapshotsToSend(marks: [Snapshot], final: Snapshot?) -> [Snapshot] {
  Array(marks.suffix(4)) + (final.map { [$0] } ?? [])
}
