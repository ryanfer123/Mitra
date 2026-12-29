import Foundation
import Vision

/// The only information returned to the executor is the position of an
/// already requested navigation label. No transcript, new action or query.
public enum CoworkWindowText {
  public static func permitted(enabled:Bool, accessibility:Bool, recording:Bool,
                               secureInput:Bool, bundle:String, excluded:Set<String>) -> Bool {
    recording && eligible(enabled:enabled, accessibility:accessibility, secureInput:secureInput, bundle:bundle, excluded:excluded)
  }

  /// Window and privacy checks before requesting shareable content.
  public static func eligible(enabled:Bool, accessibility:Bool, secureInput:Bool, bundle:String, excluded:Set<String>) -> Bool {
    guard enabled, accessibility, !secureInput, NamedControl.permits(bundleID:bundle) else { return false }
    let id = bundle.lowercased()
    return !excluded.union(["com.apple.Passwords","com.apple.SecurityAgent","com.apple.notificationcenterui",
                            "com.apple.dock","app.mitra.mac"]).contains {
      id == $0.lowercased() || id.hasPrefix($0.lowercased() + ".")
    }
  }

  /// A visual match cannot override an accessible name or turn an arbitrary
  /// button into a tab. The caller must still validate pid, role and action.
  public static func identifies(_ label:CGRect, control:CGRect, window:CGRect,
                                title:String?, description:String?, role:String, subrole:String?, toolbarSearch:Bool = false) -> Bool {
    guard [title,description].allSatisfy({ ($0 ?? "").trimmingCharacters(in:.whitespacesAndNewlines).isEmpty }),
          role == "AXTab" || role == "AXRadioButton" ||
            (role == "AXButton" && (subrole == "AXTabButton" || subrole == "AXSearchButton" ||
              (toolbarSearch && control.width <= 96 && control.height <= 64 && control.minY < window.minY + 140))),
          !label.isEmpty, !control.isEmpty, window.contains(control), control.contains(label),
          control.height <= 100, control.width <= 440 else { return false }
    return true
  }

  // Vision's fast recognizer reports 0.5 even on clean labels. Rather than
  // trusting one read, check the original window and a separate tight crop.
  // The executor repeats this on a fresh frame before pressing the AX item.
  private static func read(_ image:CGImage, fast:Bool) throws -> [VNRecognizedTextObservation] {
    try Task.checkCancellation()
    let ocr = VNRecognizeTextRequest()
    ocr.recognitionLevel = fast ? .fast : .accurate
    ocr.usesLanguageCorrection = false
    try VNImageRequestHandler(cgImage:image).perform([ocr])
    try Task.checkCancellation()
    return ocr.results ?? []
  }

  private static func confirm(_ request:NamedControl, image:CGImage, window:CGRect,
                              control:CGRect, label:CGRect) throws -> Bool {
    let sx = CGFloat(image.width)/window.width, sy = CGFloat(image.height)/window.height
    let pixels = CGRect(x:(control.minX-window.minX)*sx,y:(control.minY-window.minY)*sy,
                        width:control.width*sx,height:control.height*sy).integral
    guard window.contains(control), let crop = image.cropping(to:pixels) else { return false }
    let lines = try read(crop,fast:true)
    guard lines.count == 1, let line = lines.first,
          let text = line.topCandidates(1).first, text.confidence >= 0.5,
          request.matches(title:text.string,description:nil) else { return false }
    let box = line.boundingBox
    let second = CGRect(x:window.minX + (pixels.minX + box.minX*pixels.width)/sx,
                        y:window.minY + (pixels.minY + (1-box.maxY)*pixels.height)/sy,
                        width:box.width*pixels.width/sx,height:box.height*pixels.height/sy)
    let overlap = label.intersection(second)
    return !overlap.isEmpty && overlap.width * overlap.height >=
      0.75 * max(label.width * label.height, second.width * second.height)
  }

  @concurrent public static func find(_ request:NamedControl, image:CGImage, window:CGRect,
                                      candidates:[CGRect] = [], icons:NavigationIcon? = nil, detailed:Bool = false) async throws -> CGRect? {
    try Task.checkCancellation()
    guard !window.isEmpty, candidates.count <= 20,
          candidates.allSatisfy({ !$0.isEmpty && window.contains($0) }) else { return nil }
    let candidates = candidates.filter { request.includes($0,in:window) }
    if request.side != nil && candidates.isEmpty { return nil }
    // The accurate recognizer can take nearly a minute to initialize on
    // a cold Mac. Keep conflict detection fast for both icon passes. The
    // detailed pass inspects the glyph itself at native resolution.
    let fast = !candidates.isEmpty && request.label.utf8.allSatisfy { $0 < 128 }
    let lines = try read(image,fast:fast)
    // A document heading repeating a tab name is not another navigation
    // target. Only consider words inside eligible controls. Never use part of
    // a multi-line command, such as "Delete" above "Library", as its label.
    var match: CGRect?
    var matchedControl: CGRect?
    var occupied = Set<Int>()
    for line in lines {
      guard let text = line.topCandidates(1).first else { continue }
      let box = line.boundingBox
      let rect = CGRect(x:window.minX + window.width * box.minX, y:window.minY + window.height * (1 - box.maxY),
                        width:window.width * box.width, height:window.height * box.height)
      let hits = candidates.indices.filter { candidates[$0].intersects(rect) }
      if !candidates.isEmpty && hits.isEmpty { continue }
      if !request.matches(title:text.string,description:nil) {
        occupied.formUnion(hits)
        continue
      }
      guard match == nil, text.confidence >= (fast ? 0.5 : 0.85) else { return nil }
      if !candidates.isEmpty {
        guard hits.count == 1, let index = hits.first, candidates[index].contains(rect) else { return nil }
        matchedControl = candidates[index]
      }
      match = rect
    }
    let hits = icons?.matches(request,image:image,window:window,candidates:candidates,detailed:detailed) ?? []
    try Task.checkCancellation()
    guard hits.count <= 1 else { return nil }
    let glyph = hits.first
    if let glyph, let matchedControl, glyph != matchedControl { return nil }
    if let control = matchedControl ?? glyph, occupied.contains(where:{ candidates[$0] == control }) { return nil }
    // Vision's fast recognizer supports few languages. Only recheck a label
    // it could read. The accurate path already requires higher confidence.
    if fast, let match, let matchedControl {
      guard try confirm(request,image:image,window:window,control:matchedControl,label:match) else { return nil }
    }
    return match ?? glyph
  }
}
