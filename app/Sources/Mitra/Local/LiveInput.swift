import AppKit
import Carbon.HIToolbox
import MitraCore

/// Each edit is addressed to the original AX object. No shared clipboard or
/// untargeted keyboard events, even on apps with incomplete Accessibility.
@MainActor enum LiveInput {
  static func element(_ parent:AXUIElement, _ key:String) -> AXUIElement? {
    guard let value = MacControls.attr(parent,key), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
    return (value as! AXUIElement)
  }

  static func type(_ text:String, into field:AXUIElement, root:AXUIElement, preferInsertion:Bool = false,
                   valid:()->Bool) async -> Bool {
    let prefixes = VisibleInput.prefixes(text)
    guard !prefixes.isEmpty, let start = MacControls.frame(field) else { return false }
    func ready() -> Bool {
      guard !Task.isCancelled, !IsSecureEventInputEnabled(), valid(),
            let frame = MacControls.frame(field), frame.intersects(start),
            MacControls.attr(field,"AXSubrole") as? String != "AXSecureTextField",
            MacControls.attr(field,"AXProtectedContent") as? Bool != true,
            MacControls.attr(field,"AXEnabled") as? Bool != false,
            MacControls.attr(field,"AXHidden") as? Bool != true else { return false }
      return true
    }
    func focused() -> Bool {
      if let item = element(root,"AXFocusedUIElement") { return CFEqual(item,field) }
      return MacControls.attr(field,"AXFocused") as? Bool == true
    }
    func value() -> String? { MacControls.attr(field,"AXValue") as? String }
    guard ready(), value() == "" else { return false }
    if !focused() {
      AXUIElementSetAttributeValue(field,"AXFocused" as CFString,kCFBooleanTrue)
      for _ in 0..<8 where !focused() {
        guard ready() else { return false }
        try? await Task.sleep(for:.milliseconds(35))
      }
    }
    func settled(_ expected:String, previous:String? = nil) async -> Bool {
      // During a redraw an AX read may time out. Wait for the same object
      // and exact prefix. Never replay a failed edit or overwrite other text.
      for _ in 0..<9 {
        guard !Task.isCancelled, !IsSecureEventInputEnabled() else { return false }
        if ready(), focused(), let actual = value() {
          if actual == expected { return true }
          // Some web views acknowledge the edit before updating AXValue.
          // Only wait on our previous prefix. Never repeat the edit.
          guard actual == previous else { return false }
        }
        try? await Task.sleep(for:.milliseconds(48))
      }
      return false
    }
    guard await settled("") else { return false }
    func caret() -> CFRange? {
      guard let raw = MacControls.attr(field,kAXSelectedTextRangeAttribute),
            CFGetTypeID(raw) == AXValueGetTypeID() else { return nil }
      var range = CFRange()
      guard AXValueGetValue(raw as! AXValue,.cfRange,&range) else { return nil }
      return range
    }
    var editable = DarwinBoolean(false)
    let insert = preferInsertion && caret() != nil &&
      AXUIElementIsAttributeSettable(field,kAXSelectedTextAttribute as CFString,&editable) == .success && editable.boolValue
    MitraPointer.shared.didPress()
    var previous: String?
    var expected = ""
    for prefix in prefixes {
      guard await settled(expected,previous:previous) else { return false }
      let outcome: AXError
      if insert {
        guard let range = caret(), let chunk = VisibleInput.insertion(previous:expected,next:prefix,caret:range),
              ready(), focused(), value() == expected else { return false }
        outcome = AXUIElementSetAttributeValue(field,kAXSelectedTextAttribute as CFString,chunk as CFString)
      } else {
        outcome = AXUIElementSetAttributeValue(field,kAXValueAttribute as CFString,prefix as CFString)
      }
      guard outcome == .success || outcome == .cannotComplete else { return false }
      let delay = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 5 : 60
      try? await Task.sleep(for:.milliseconds(delay))
      previous = expected
      expected = prefix
    }
    return await settled(text,previous:previous)
  }
}
