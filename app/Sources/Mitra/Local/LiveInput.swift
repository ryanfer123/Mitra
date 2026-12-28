import AppKit
import Carbon.HIToolbox
import MitraCore

/// AX writes stay on the original object. Only a verified Safari search
/// can use process-targeted typing. Never replay a possibly accepted edit.
@MainActor enum LiveInput {
  static func element(_ parent:AXUIElement, _ key:String) -> AXUIElement? {
    guard let value = MacControls.attr(parent,key), CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
    return (value as! AXUIElement)
  }

  static func type(_ text:String, into field:AXUIElement, root:AXUIElement, safariPID:pid_t? = nil,
                   replacingNativeSearch original:String = "",
                   onStop: (VisibleInput.Stop) -> Void = { _ in }, valid:()->Bool) async -> Bool {
    let prefixes = VisibleInput.prefixes(text)
    guard !prefixes.isEmpty, let start = MacControls.frame(field) else { return false }
    func ready() -> Bool {
      guard !Task.isCancelled, !IsSecureEventInputEnabled(), valid(),
            let frame = MacControls.frame(field), frame.intersects(start),
            MacControls.attr(field,"AXSubrole") as? String != "AXSecureTextField",
            MacControls.attr(field,"AXProtectedContent") as? Bool != true,
            MacControls.attr(field,"AXEnabled") as? Bool != false,
            MacControls.attr(field,"AXHidden") as? Bool != true else { return false }
      if !original.isEmpty {
        guard safariPID == nil, MacControls.attr(field,"AXRole") as? String == "AXTextField",
              MacControls.attr(field,"AXSubrole") as? String == "AXSearchField",
              MacControls.attr(field,"AXEnabled") as? Bool == true else { return false }
      }
      return true
    }
    func focused() -> Bool {
      if let item = element(root,"AXFocusedUIElement") { return CFEqual(item,field) }
      return MacControls.attr(field,"AXFocused") as? Bool == true
    }
    func value() -> String? { MacControls.attr(field,"AXValue") as? String }
    func unchanged() -> Bool { value()?.utf16.elementsEqual(original.utf16) == true }
    guard ready(), unchanged() else { return false }
    if !focused() {
      AXUIElementSetAttributeValue(field,"AXFocused" as CFString,kCFBooleanTrue)
      for _ in 0..<8 where !focused() {
        guard ready() else { return false }
        try? await Task.sleep(for:.milliseconds(35))
      }
    }
    guard ready(), focused(), unchanged() else { onStop(.target); return false }
    func caret() -> CFRange? {
      guard let raw = MacControls.attr(field,kAXSelectedTextRangeAttribute),
            CFGetTypeID(raw) == AXValueGetTypeID() else { return nil }
      var range = CFRange()
      guard AXValueGetValue(raw as! AXValue,.cfRange,&range) else { return nil }
      return range
    }
    MitraPointer.shared.didPress()
    let delay = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 5 : 60
    var replacementSent = false
    let failure = await VisibleInput.write(text,inserting:safariPID != nil,delay:.milliseconds(delay),
      replacingNativeSearch:original, valid:{ ready() && focused() },value:value,caret:caret) { payload in
        if let pid = safariPID {
          // WebKit can accept an AX write without changing the HTML input.
          // Send only printable text to this Safari process. Recheck focus on
          // every chunk, and require exact readback before continuing.
          let units = Array(payload.utf16)
          guard !units.isEmpty, units.count <= 20,
                let down = CGEvent(keyboardEventSource:nil,virtualKey:0,keyDown:true),
                let up = CGEvent(keyboardEventSource:nil,virtualKey:0,keyDown:false) else { return false }
          for event in [down,up] {
            event.flags = []
            event.keyboardSetUnicodeString(stringLength:units.count,unicodeString:units)
          }
          guard ready(), let current = element(root,"AXFocusedUIElement"), CFEqual(current,field),
                NSEvent.modifierFlags.intersection([.control,.option,.shift,.command]).isEmpty,
                let active = NSWorkspace.shared.frontmostApplication, active.processIdentifier == pid,
                active.bundleIdentifier == "com.apple.Safari" else { return false }
          down.postToPid(pid)
          up.postToPid(pid)
          return true
        }
        let outcome = AXUIElementSetAttributeValue(field,kAXValueAttribute as CFString,payload as CFString)
        replacementSent = !original.isEmpty && (outcome == .success || outcome == .cannotComplete)
        // A timeout can still mean the edit landed. Read it back, never replay it.
        return outcome == .success || outcome == .cannotComplete
      }
    // Dictionary may move focus to its results after replacing a populated
    // field. Only read the original AX object. Never focus or write again.
    if failure == .target, replacementSent {
      for _ in 0..<5 {
        guard !Task.isCancelled, valid() else { break }
        if ready(), value()?.utf16.elementsEqual(text.utf16) == true, ready() { return true }
        try? await Task.sleep(for:.milliseconds(40))
      }
    }
    if let failure { onStop(failure); return false }
    return true
  }
}
