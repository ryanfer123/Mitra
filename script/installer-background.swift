// Finder backdrop for a 620 × 390 pt window. Package both 1x and 2x representations.
import AppKit

for scale in [1, 2] {
  let size = NSSize(width: 620, height: 390)
  let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width)*scale,
    pixelsHigh: Int(size.height)*scale, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true,
    isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
  bitmap.size = size
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
  let ink = NSColor(srgbRed: 0.17, green: 0.13, blue: 0.12, alpha: 1)
  let orange = NSColor(srgbRed: 0.78, green: 0.32, blue: 0.10, alpha: 1)
  let cream = NSColor(srgbRed: 1, green: 0.985, blue: 0.95, alpha: 1)
  let blush = NSColor(srgbRed: 1, green: 0.87, blue: 0.76, alpha: 1)
  NSGradient(starting: cream, ending: blush)!.draw(in: NSRect(origin:.zero,size:size),angle: -68)
  func label(_ text:String, y:CGFloat, size:CGFloat, weight:NSFont.Weight, color:NSColor) {
    let string = NSAttributedString(string:text, attributes:[.font:NSFont.systemFont(ofSize:size, weight:weight), .foregroundColor:color])
    string.draw(at: NSPoint(x: (620-string.size().width)/2, y:y))
  }
  label("Install Mitra", y: 319, size: 30, weight: .semibold, color: ink)
  label("Drag Mitra to Applications, then open it from there.", y: 287, size: 15, weight: .regular, color: ink)
  orange.setStroke()
  let arrow = NSBezierPath()
  arrow.lineWidth = 3.5
  arrow.lineCapStyle = .round
  arrow.lineJoinStyle = .round
  arrow.move(to:.init(x:280,y:201)); arrow.line(to:.init(x:340,y:201))
  arrow.move(to:.init(x:327,y:214)); arrow.line(to:.init(x:340,y:201)); arrow.line(to:.init(x:327,y:188))
  arrow.stroke()
  for i in 0...89 {
    let x = CGFloat(i)*7
    let h = (1.5 + 16*pow(sin(x*0.052),2) + 7*pow(cos(x*0.109),2)) * pow(abs(x-310)/310, 2.5)
    orange.withAlphaComponent(0.35).setFill()
    NSBezierPath(roundedRect: .init(x:x,y:51-h,width:3,height:h*2), xRadius:1.5,yRadius:1.5).fill()
  }
  label("⌥ Space  to ask      ·      Hold  ⌃ ⌥  to talk", y: 42, size: 14, weight: .medium, color: ink)
  NSGraphicsContext.restoreGraphicsState()
  try bitmap.representation(using: .tiff, properties: [:])!.write(to: URL(fileURLWithPath:"build/installer-\(scale).tiff"))
}
