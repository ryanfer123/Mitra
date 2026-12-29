import CoreGraphics
import Foundation

/// The glass toolbar changes the background and shadows of emoji independently.
/// Look for a bright, nearly circular lens joined to a dark diagonal handle.
/// This is a second pass over one eligible Accessibility button, never a
/// whole-window search or a source of click coordinates.
enum ToolbarMagnifier {
  static func matches(_ image:CGImage) -> Bool {
    let w = image.width, h = image.height
    guard (16...256).contains(w), (16...192).contains(h),
          w * 2 >= h, w * 2 <= h * 3 else { return false }
    var pixels = [UInt8](repeating:0,count:w*h*4)
    guard pixels.withUnsafeMutableBytes({ bytes in
      guard let ctx = CGContext(data:bytes.baseAddress,width:w,height:h,bitsPerComponent:8,
          bytesPerRow:w*4,space:CGColorSpace(name:CGColorSpace.sRGB)!,
          bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else { return false }
      ctx.draw(image,in:CGRect(x:0,y:0,width:w,height:h))
      return true
    }) else { return false }
    func light(_ i:Int) -> Int {
      (Int(pixels[i*4])+2*Int(pixels[i*4+1])+Int(pixels[i*4+2]))/4
    }
    let x0 = w/6, y0 = h/6
    var sample = [Int]()
    for y in y0..<(h-y0) {
      for x in x0..<(w-x0) { sample.append(light(y*w+x)) }
    }
    let base = sample.sorted()[sample.count/2]
    guard (18...140).contains(base) else { return false }
    var l = w, r = 0, t = h, b = 0, count = 0
    for y in y0..<(h-y0) {
      for x in x0..<(w-x0) {
        let i = y*w+x
        guard light(i) > max(170,base+65) else { continue }
        guard abs(Int(pixels[i*4])-Int(pixels[i*4+2])) < 65 else { continue }
        count += 1
        l = min(l,x); r = max(r,x); t = min(t,y); b = max(b,y)
      }
    }
    let diameter = r-l+1
    guard diameter >= 7, diameter*6 >= h, diameter*2 <= h,
          abs(diameter-(b-t+1)) <= max(1,diameter/6),
          count*100 >= 53*diameter*diameter, count*100 <= 90*diameter*diameter else { return false }
    let cx = Double(l+r)/2, cy = Double(t+b)/2, d = Double(diameter)
    guard abs(cx-Double(w-1)/2) < d*0.52, abs(cy-Double(h-1)/2) < d*0.52 else { return false }
    // A white dot, microphone or round badge lacks the offset grip.
    func grip(_ sign:Double) -> Bool {
      var segments = Set<Int>(), ink = 0, stray = 0
      for y in y0..<(h-y0) {
        for x in x0..<(w-x0) {
          let dx = (Double(x)-cx)*sign/d, dy = (Double(y)-cy)/d
          let distance = hypot(dx,dy)
          guard distance > 0.50, distance < 1.03, light(y*w+x) <= min(50,base-9) else { continue }
          if dx > 0, dy > 0, abs(dx-dy) < 0.24 {
            segments.insert(Int(distance*8))
            ink += 1
          } else { stray += 1 }
        }
      }
      return ink >= max(4,diameter*diameter/33) && segments.count >= 3 && stray <= max(3,ink/3)
    }
    return grip(1) || grip(-1)
  }
}
