import AppKit

/// Match shapes only inside eligible, unlabeled Accessibility targets.
/// Keep both the reference library and captured pixels local to this process.
public struct NavigationIcon: Sendable {
  private static let symbols = [
    "Home":["house","house.fill"], "Search":["magnifyingglass"],
    "Favorites":["heart","heart.fill","star","star.fill"],
    "Library":["books.vertical","books.vertical.fill"],
    "Bookmarks":["bookmark","bookmark.fill"], "Recents":["clock","clock.fill"],
    "History":["clock.arrow.circlepath"], "Inbox":["tray","tray.fill"],
    "Downloads":["arrow.down.circle","arrow.down.circle.fill"],
    "Photos":["photo","photo.fill"], "Songs":["music.note"],
    // Competing shapes can reject a candidate but never authorize actions.
    "":["trash","trash.fill","square.and.arrow.up","gearshape","plus","xmark","checkmark",
        "minus.circle","plus.circle","ellipsis.circle","magnifyingglass.circle","person","bell",
        "power","power.circle","stop.circle","xmark.circle","lock","pause.circle","record.circle"]
  ]
  private let references: [(String, Mask)]
  @MainActor public static let shared = NavigationIcon()

  @MainActor private init() {
    references = Self.symbols.flatMap { name, variants in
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
  }

  /// Convert global, top-left AX points to a single-window image in pixels.
  public func locate(_ request:NamedControl, image:CGImage, window:CGRect, candidates:[CGRect]) -> CGRect? {
    let name = request.label == "Favourites" ? "Favorites" : request.label
    guard Self.symbols[name] != nil, !window.isEmpty, (1...20).contains(candidates.count) else { return nil }
    let sx = CGFloat(image.width)/window.width, sy = CGFloat(image.height)/window.height
    var found: CGRect?
    for rect in candidates {
      guard !Task.isCancelled, window.contains(rect), rect.width >= 12, rect.height >= 12 else { continue }
      let crop = CGRect(x:(rect.minX-window.minX)*sx,y:(rect.minY-window.minY)*sy,
                        width:rect.width*sx,height:rect.height*sy).integral
      guard let region = image.cropping(to:crop), let glyph = Mask(region) else { continue }
      var score = 0.0, other = 0.0
      for (label, reference) in references {
        let similarity = glyph.similarity(reference)
        if label == name { score = max(score, similarity) }
        else { other = max(other, similarity) }
      }
      guard score >= 0.74, score - other >= 0.12 else { continue }
      guard found == nil else { return nil }
      found = rect
    }
    return found
  }

  /// Normalize the foreground of an icon, preserving aspect ratio. Flat
  /// surfaces, excessive detail and weak contrast provide no evidence.
  private struct Mask: Sendable {
    let pixels: Set<Int>
    let center: Set<Int>
    init?(_ image:CGImage) {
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
      let threshold = max(45,gray.reduce(0) { max($0,abs(Int($1)-baseline)) } / 2)
      var minX = w, minY = h, maxX = 0, maxY = 0
      for i in gray.indices where abs(Int(gray[i])-baseline) >= threshold {
        let x = i % w, y = i / w
        minX = min(x,minX); maxX = max(x,maxX)
        minY = min(y,minY); maxY = max(y,maxY)
      }
      let width = maxX-minX+1, height = maxY-minY+1
      guard width >= 8, height >= 8, width <= height*2, height <= width*2 else { return nil }
      let side = max(width,height)
      var ink = Set<Int>()
      for y in 0..<32 {
        for x in 0..<32 {
          let px = minX + ((2*x+1)*side)/64 - (side-width)/2
          let py = minY + ((2*y+1)*side)/64 - (side-height)/2
          if px >= minX, py >= minY, px <= maxX, py <= maxY, abs(Int(gray[py*w+px])-baseline) >= threshold {
            ink.insert(y*32+x)
          }
        }
      }
      guard (70...925).contains(ink.count) else { return nil }
      pixels = ink
      // Buttons like download and recents share an outer ring. Give the
      // interior mark a separate vote so the ring alone cannot win.
      center = ink.filter { i in
        let x = 2*(i%32)-31, y = 2*(i/32)-31
        return x*x + y*y < 22*22
      }
    }

    func similarity(_ other:Self) -> Double {
      let full = 2 * Double(pixels.intersection(other.pixels).count) / Double(pixels.count+other.pixels.count)
      let n = center.count + other.center.count
      guard n >= 30 else { return full }
      let detail = 2 * Double(center.intersection(other.center).count) / Double(n)
      return 0.65 * full + 0.35 * detail
    }
  }
}
