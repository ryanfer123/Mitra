// Compile against the release MitraCore module. See benchmarks/README.md.
import AppKit
import MitraCore

@main struct NativePerformance {
  static func measure(_ name: String, iterations: Int = 15, run: () -> Void) {
    run()
    let times = (0..<iterations).map { _ in
      let elapsed = ContinuousClock().measure { run() }.components
      return Double(elapsed.seconds) * 1000 + Double(elapsed.attoseconds) / 1e15
    }.sorted()
    print(name, String(format: "%.3f ms median (%d trials)", times[iterations / 2], iterations))
  }

  @MainActor static func main() {
    let bounds = CGRect(x: 0, y: 0, width: 800, height: 160)
    let candidates = (0..<20).map { index in
      CGRect(x: (index % 10) * 80, y: (index / 10) * 80, width: 80, height: 80)
    }
    let canvas = NSImage(size: bounds.size)
    canvas.lockFocus()
    NSColor.white.setFill()
    bounds.fill()
    let symbols = ["trash", "gearshape", "heart", "bell", "clock", "xmark.circle", "plus"]
    for (index, rect) in candidates.enumerated() {
      let name = index == 0 ? "house" : symbols[index % symbols.count]
      let icon = NSImage(systemSymbolName: name, accessibilityDescription: nil)!
        .withSymbolConfiguration(.init(pointSize: 32, weight: .regular))!
      icon.draw(at: CGPoint(x: rect.midX - icon.size.width / 2, y: bounds.height - rect.midY - icon.size.height / 2),
                from: .zero, operation: .sourceOver, fraction: 1)
    }
    canvas.unlockFocus()
    let image = canvas.cgImage(forProposedRect: nil, context: nil, hints: nil)!
    let home = NamedControl("Open Sample Reader and select Home")!
    let matcher = NavigationIcon.shared
    for count in [2, 20] {
      let controls = Array(candidates.prefix(count))
      measure("Match \(count) controls") {
        precondition(matcher.locate(home, image: image, window: bounds, candidates: controls) == controls[0])
      }
    }

    let chunk = Data(repeating: 65, count: 4096)
    let newline = Data([10])
    measure("Read one 256 KiB line in 4 KiB chunks") {
      var buffer = LineBuffer()
      for _ in 0..<64 { precondition(buffer.append(chunk).isEmpty) }
      precondition(buffer.append(newline).first?.count == 262144)
    }
    let batch = Data(String(repeating: "{\"type\":\"ready\"}\n", count: 512).utf8)
    measure("Split 512 helper events") {
      var buffer = LineBuffer()
      precondition(buffer.append(batch).count == 512)
    }
  }
}
