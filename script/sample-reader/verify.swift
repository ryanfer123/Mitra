import AppKit
import MitraCore

/// Use the same painted controls as the manual fixture without showing a
/// window, reading the desktop, launching Mitra or requesting permissions.
@MainActor func verifyReader() async throws {
  let fixture = Fixture()
  fixture.applicationDidFinishLaunching(Notification(name:NSApplication.didFinishLaunchingNotification))
  let view = fixture.window.contentView!
  let bounds = view.bounds
  let candidates = fixture.buttons.map { button in
    let frame = button.convert(button.bounds,to:view)
    return CGRect(x:frame.minX,y:bounds.height-frame.maxY,width:frame.width,height:frame.height)
  }
  // Model the delayed reader deterministically, independent of launch timing.
  // The control exists in both frames. Its artwork becomes available later.
  let files = NamedControl("Open Delayed Reader and select Files")!
  let folder = fixture.buttons[2]
  for ready in [false,true,true] {
    folder.ink = ready ? "Files" : "Loading"
    folder.needsDisplay = true
    let bitmap = view.bitmapImageRepForCachingDisplay(in:bounds)!
    view.cacheDisplay(in:bounds,to:bitmap)
    let hit = try await CoworkWindowText.find(files,image:bitmap.cgImage!,window:bounds,
      candidates:candidates,icons:.shared,detailed:ready)
    guard hit == (ready ? candidates[2] : nil), fixture.buttons[0].state == .on else {
      fatalError("Unexpected match during redraw")
    }
  }
  print("PASS delayed Files icon, initial miss and two fresh confirmations")
  let cases:[(String,Int?)] = [
    ("Library",1), ("Files",2), ("the Reading Queue tab on the right",3),
    ("the Reading Queue tab on the left",nil), ("the house icon",0), ("Downloads",nil)
  ]
  for (label,expected) in cases {
    let command = NamedControl("Open Sample Reader and select " + label)!
    let start = ContinuousClock.now
    for _ in 0..<2 {
      let bitmap = view.bitmapImageRepForCachingDisplay(in:bounds)!
      view.cacheDisplay(in:bounds,to:bitmap)
      let hit = try await CoworkWindowText.find(command,image:bitmap.cgImage!,window:bounds,
        candidates:candidates,icons:command.customTab ? nil : .shared)
      let matches = candidates.indices.filter { index in hit.map { candidates[index].contains($0) } ?? false }
      guard matches == (expected.map { [$0] } ?? []), (hit == nil) == (expected == nil) else {
        print("Unexpected match for",label,matches)
        exit(1)
      }
    }
    if let expected {
      let button = fixture.buttons[expected]
      guard button.accessibilityPerformPress(), button.state == .on,
            fixture.buttons.filter({ $0.state == .on }).count == 1 else {
        print("Selection failed for",label)
        exit(1)
      }
    }
    print("PASS",label,fixture.result.stringValue,ContinuousClock.now - start)
  }
}
