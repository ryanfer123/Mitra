import Foundation
import Vision

/// The only information returned to the executor is the position of an
/// already requested navigation label. No transcript, new action or query.
public enum CoworkWindowText {
  public static func permitted(enabled:Bool, accessibility:Bool, recording:Bool,
                               secureInput:Bool, bundle:String, excluded:Set<String>) -> Bool {
    guard enabled, accessibility, recording, !secureInput, NamedControl.permits(bundleID:bundle) else { return false }
    let id = bundle.lowercased()
    return !excluded.union(["com.apple.Passwords","com.apple.SecurityAgent","com.apple.notificationcenterui",
                            "com.apple.dock","app.mitra.mac"]).contains {
      id == $0.lowercased() || id.hasPrefix($0.lowercased() + ".")
    }
  }

  /// A visual match cannot override an accessible name or turn an arbitrary
  /// button into a tab. The caller must still validate pid, role and action.
  public static func identifies(_ label:CGRect, control:CGRect, window:CGRect,
                                title:String?, description:String?, role:String, subrole:String?) -> Bool {
    guard [title,description].allSatisfy({ ($0 ?? "").trimmingCharacters(in:.whitespacesAndNewlines).isEmpty }),
          role == "AXTab" || role == "AXRadioButton" ||
            (role == "AXButton" && (subrole == "AXTabButton" || subrole == "AXSearchButton")),
          !label.isEmpty, !control.isEmpty, window.contains(control), control.contains(label),
          control.height <= 100, control.width <= 440 else { return false }
    return true
  }

  @concurrent public static func find(_ request:NamedControl, image:CGImage, window:CGRect,
                                      candidates:[CGRect] = [], icons:NavigationIcon? = nil) async throws -> CGRect? {
    try Task.checkCancellation()
    guard !window.isEmpty else { return nil }
    let ocr = VNRecognizeTextRequest()
    ocr.recognitionLevel = .accurate
    ocr.usesLanguageCorrection = false
    try VNImageRequestHandler(cgImage:image).perform([ocr])
    try Task.checkCancellation()
    var match: CGRect?
    for line in ocr.results ?? [] {
      guard let text = line.topCandidates(1).first, request.matches(title:text.string,description:nil) else { continue }
      guard match == nil, text.confidence >= 0.85 else { return nil }
      let box = line.boundingBox
      match = CGRect(x:window.minX + window.width * box.minX, y:window.minY + window.height * (1 - box.maxY),
                     width:window.width * box.width, height:window.height * box.height)
    }
    guard let icons else { return match }
    let glyph = icons.locate(request,image:image,window:window,candidates:candidates)
    try Task.checkCancellation()
    if let match {
      let enclosing = candidates.filter { $0.contains(match) }
      guard enclosing.count == 1, glyph == nil || glyph == enclosing.first else { return nil }
      return match
    }
    return glyph
  }
}
