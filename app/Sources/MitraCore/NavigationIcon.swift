import AppKit

/// Match shapes only inside eligible, unlabeled Accessibility targets.
/// Keep both the reference library and captured pixels local to this process.
public struct NavigationIcon: Sendable {
  private static let symbols = NavigationVocabulary.symbols
  private let references: [(String, Mask)]
  private let darkSearch: [Mask]
  @MainActor public static let shared = NavigationIcon()

  @MainActor private init() {
    let system:[(String, Mask)] = Self.symbols.flatMap { name, variants in
      // Symbol strokes change with point size, especially in small toolbars.
      let sizes: [CGFloat] = [18, 26, 32, 36]
      return variants.flatMap { symbol in sizes.map { (symbol,$0) } }.compactMap { symbol, size -> (String,Mask)? in
        guard let icon = NSImage(systemSymbolName:symbol,accessibilityDescription:nil)?
            .withSymbolConfiguration(.init(pointSize:size,weight:.regular)) else { return nil }
        let canvas = NSImage(size:NSSize(width:80,height:80),flipped:false) { rect in
          NSColor.white.setFill()
          rect.fill()
          icon.draw(at:NSPoint(x:(80-icon.size.width)/2,y:(80-icon.size.height)/2),
                    from:.zero,operation:.sourceOver,fraction:1)
          return true
        }
        guard let image = canvas.cgImage(forProposedRect:nil,context:nil,hints:nil),
              let mask = Mask(image) else { return nil }
        return (name,mask)
      }
    }
    // Some toolbars use the two mirrored Unicode magnifiers instead of SF Symbols.
    // Render the Mac's actual font so matching still uses the same mask and
    // ambiguity thresholds as the rest of the vocabulary.
    var magnifiers:[(String,Mask)] = []
    var dark:[Mask] = []
    for glyph in ["🔎","🔍"] {
      for size:CGFloat in [13,14,15,16,17,18,20,26,32] {
        for shade:CGFloat in [1,0.12,0.19,0.25,0.34] {
          let canvas = NSImage(size:NSSize(width:64,height:64))
          canvas.lockFocus()
          NSColor(white:shade,alpha:1).setFill()
          CGRect(origin:.zero,size:canvas.size).fill()
          (glyph as NSString).draw(at:NSPoint(x:10,y:10),withAttributes:[.font:NSFont.systemFont(ofSize:size)])
          canvas.unlockFocus()
          if let image = canvas.cgImage(forProposedRect:nil,context:nil,hints:nil), let mask = Mask(image,twoTone:shade < 1) {
            if shade < 1 { dark.append(mask) } else { magnifiers.append(("Search",mask)) }
          }
        }
      }
    }
    darkSearch = dark
    references = system + magnifiers
  }

  /// Convert global, top-left AX points to a single-window image in pixels.
  public func locate(_ request:NamedControl, image:CGImage, window:CGRect, candidates:[CGRect]) -> CGRect? {
    let hits = matches(request,image:image,window:window,candidates:candidates)
    return hits.count == 1 ? hits.first : nil
  }

  // Keep "no icon" distinct from "two icons" when combining with text.
  func matches(_ request:NamedControl, image:CGImage, window:CGRect, candidates:[CGRect], detailed:Bool = false) -> [CGRect] {
    let name = request.label == "Favourites" ? "Favorites" : request.label
    guard Self.symbols[name] != nil, !window.isEmpty, (1...20).contains(candidates.count) else { return [] }
    let sx = CGFloat(image.width)/window.width, sy = CGFloat(image.height)/window.height
    var found: [CGRect] = []
    for rect in candidates {
      guard !Task.isCancelled, window.contains(rect), rect.width >= 12, rect.height >= 12 else { continue }
      let crop = CGRect(x:(rect.minX-window.minX)*sx,y:(rect.minY-window.minY)*sy,
                        width:rect.width*sx,height:rect.height*sy).integral
      guard let region = image.cropping(to:crop) else { continue }
      if detailed, name == "Search", rect.width <= 96, rect.height <= 64,
         ToolbarMagnifier.matches(region) {
        found.append(rect)
        if found.count > 1 { break }
        continue
      }
      // AppKit surrounds toolbar buttons with a high-contrast rounded rim.
      // Examine only the interior for a centered search glyph. Keep the full
      // control as the OCR conflict boundary and the Accessibility target.
      let inset = floor(min(crop.width,crop.height) * 0.235)
      let center = name == "Search" && crop.width <= crop.height * 1.6
        ? image.cropping(to:crop.insetBy(dx:inset,dy:inset)) : nil
      // Compare every candidate label against the same foreground. Mixing
      // masks makes a dark handle disappear only for the competing labels.
      let contrast = name == "Search" ? Mask(center ?? region,twoTone:true) : nil
      guard let glyph = contrast ?? Mask(region) else { continue }
      var score = 0.0, other = 0.0
      for (label, reference) in references {
        let similarity = glyph.similarity(reference)
        if label == name { score = max(score, similarity) }
        else { other = max(other, similarity) }
      }
      // A dark toolbar can hide the black handle of a magnifying glass at
      // the standard threshold. On near-black surfaces only the handle rim is visible.
      if let contrast {
        for reference in darkSearch {
          score = max(score,contrast.similarity(reference))
        }
      }
      guard score >= 0.74, score - other >= 0.12 else { continue }
      found.append(rect)
      if found.count > 1 { break }
    }
    return found
  }

  /// Normalize the foreground of an icon, preserving aspect ratio. Flat
  /// surfaces, excessive detail and weak contrast provide no evidence.
  private struct Mask: Sendable {
    // One bit per normalized pixel. Each row fits in one word, so comparing
    // every reference needs no temporary sets.
    private typealias Rows = InlineArray<32, UInt32>
    private let pixels: Rows
    private let count: Int
    private let centerCount: Int

    // Downloads and Recents share an outer ring. Score the interior separately.
    private static let center: Rows = {
      var rows = Rows(repeating: 0)
      for y in 0..<32 {
        for x in 0..<32 {
          let dx = 2*x-31, dy = 2*y-31
          if dx*dx + dy*dy < 22*22 { rows[y] |= 1 << x }
        }
      }
      return rows
    }()

    private static let centerArea = (0..<32).reduce(0) { $0 + center[$1].nonzeroBitCount }

    init?(_ image:CGImage,twoTone:Bool = false) {
      let w = image.width, h = image.height
      guard (10...1024).contains(w), (10...512).contains(h) else { return nil }
      var gray = [UInt8](repeating:0,count:w*h)
      let ok = gray.withUnsafeMutableBytes { data in
        guard let ctx = CGContext(data:data.baseAddress,width:w,height:h,bitsPerComponent:8,bytesPerRow:w,
                                  space:CGColorSpaceCreateDeviceGray(),bitmapInfo:0) else { return false }
        ctx.draw(image,in:CGRect(x:0,y:0,width:w,height:h))
        return true
      }
      guard ok else { return nil }
      var histogram = [Int](repeating:0,count:256)
      for value in gray { histogram[Int(value)] += 1 }
      var baseline = 0, remaining = gray.count/2
      while remaining >= histogram[baseline] {
        remaining -= histogram[baseline]
        baseline += 1
      }
      let threshold:Int
      if twoTone {
        guard (24...112).contains(baseline) else { return nil }
        threshold = 28
        let shadow = gray.filter { Int($0) <= baseline - threshold }.count
        let light = gray.filter { Int($0) >= baseline + 65 }.count
        guard light >= 30, shadow <= light, baseline <= 40 || (shadow >= 6 && shadow * 24 >= light) else { return nil }
      } else {
        threshold = max(45,gray.reduce(0) { max($0,abs(Int($1)-baseline)) } / 2)
      }
      var minX = w, minY = h, maxX = 0, maxY = 0
      for i in gray.indices where abs(Int(gray[i])-baseline) >= threshold {
        let x = i % w, y = i / w
        minX = min(x,minX); maxX = max(x,maxX)
        minY = min(y,minY); maxY = max(y,maxY)
      }
      let width = maxX-minX+1, height = maxY-minY+1
      guard width >= 8, height >= 8, width <= height*2, height <= width*2 else { return nil }
      let side = max(width,height)
      var ink = Rows(repeating: 0)
      var total = 0, interior = 0
      for y in 0..<32 {
        for x in 0..<32 {
          let px = minX + ((2*x+1)*side)/64 - (side-width)/2
          let py = minY + ((2*y+1)*side)/64 - (side-height)/2
          if px >= minX, py >= minY, px <= maxX, py <= maxY, abs(Int(gray[py*w+px])-baseline) >= threshold {
            ink[y] |= 1 << x
          }
        }
        total += ink[y].nonzeroBitCount
        interior += (ink[y] & Self.center[y]).nonzeroBitCount
      }
      guard (70...925).contains(total) else { return nil }
      pixels = ink
      count = total
      centerCount = interior
    }

    func similarity(_ other:Self) -> Double {
      var overlap = 0, interior = 0
      for y in 0..<32 {
        let common = pixels[y] & other.pixels[y]
        overlap += common.nonzeroBitCount
        interior += (common & Self.center[y]).nonzeroBitCount
      }
      let full = 2 * Double(overlap) / Double(count + other.count)
      let n = centerCount + other.centerCount
      guard n >= 30 else { return full }
      // Filled circular icons share almost all their ink. Compare the
      // negative space (e.g. hands vs arrow) when the center is mostly solid.
      let gaps = 2 * Self.centerArea - n
      if n > Self.centerArea, gaps >= 30 {
        let commonGaps = Self.centerArea - n + interior
        let cutout = 2 * Double(commonGaps) / Double(gaps)
        return 0.55 * full + 0.45 * cutout
      }
      let detail = 2 * Double(interior) / Double(n)
      return 0.65 * full + 0.35 * detail
    }
  }
}
