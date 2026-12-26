// Finds the text box the user is in, and types into it by pasting.
//
// Where it fits: AppController calls remember() when the keys go down, so the box is the one the user
// was looking at while they spoke, not wherever focus went since. The helper hears about it through
// turn.screen's textBox. When the AI asks to type, ActionRunner asks typingPlan (MitraCore) and then
// calls paste().
//
// Pasting, not typing key by key: it works in almost every app and the app's own ⌘Z undoes it, and a
// typed line break would press Return, which sends a message in many chat apps. The user's clipboard is
// put back 1.5 seconds later, unless they copied something new in the meantime.

import AppKit
import ApplicationServices
import Carbon.HIToolbox
import MitraCore

@MainActor
final class TextTyper {
  /// What the helper is told about the box. Nil until remember() has looked.
  private(set) var box: TextBox?
  private var app: NSRunningApplication?
  private var element: AXUIElement?
  private var looking: Task<Void, Never>?

  /// The keys went down. Looks at the app in front now, and once more a moment later for apps such as
  /// Chrome that describe their text boxes only after being asked to.
  func remember(readSelection: Bool, hidden: Bool) {
    looking?.cancel()
    box = nil
    app = nil
    element = nil
    guard AXIsProcessTrusted(), let front = NSWorkspace.shared.frontmostApplication,
      front.processIdentifier != ProcessInfo.processInfo.processIdentifier
    else { return }
    // A hidden app (Settings) is never typed into or read.
    if hidden {
      box = TextBox(state: .noBox)
      return
    }
    app = front
    let target = AXUIElementCreateApplication(front.processIdentifier)
    if look(in: target, readSelection: readSelection) { return }
    // Chrome, Brave, Slack and other Electron apps only describe their text boxes once asked.
    AXUIElementSetAttributeValue(target, "AXManualAccessibility" as CFString, kCFBooleanTrue)
    let pid = front.processIdentifier
    looking = Task { [weak self] in
      try? await Task.sleep(for: .milliseconds(150))
      guard let self, !Task.isCancelled else { return }
      if !self.look(in: AXUIElementCreateApplication(pid), readSelection: readSelection) { self.box = TextBox(state: .noBox) }
    }
  }

  /// True if it found a text box (or a password field) and remembered it.
  private func look(in target: AXUIElement, readSelection: Bool) -> Bool {
    guard let focused: AXUIElement = attribute(target, kAXFocusedUIElementAttribute), isEditable(focused) else { return false }
    element = focused
    if isPassword(focused) {
      box = TextBox(state: .password)
      return true
    }
    var selected: String?
    if readSelection { selected = attribute(focused, kAXSelectedTextAttribute) }
    box = TextBox(state: .ready, selected: selected)
    return true
  }

  /// The same text box as when the keys went down, still focused, in the same app, still in front.
  var isSameBoxActive: Bool {
    guard let app, let element, NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier else {
      return false
    }
    let target = AXUIElementCreateApplication(app.processIdentifier)
    guard let now: AXUIElement = attribute(target, kAXFocusedUIElementAttribute) else { return false }
    return CFEqual(now, element) && !isPassword(now)
  }

  var bundleID: String? { app?.bundleIdentifier }

  /// Paste `text` into the remembered app. Gives false if Accessibility isn't allowed.
  func paste(_ text: String) async -> Bool {
    guard AXIsProcessTrusted(), let app else { return false }
    let board = NSPasteboard.general
    // A paste a moment ago may still hold the board, waiting to put the user's clipboard back. Then
    // that clipboard is still the user's, not the text pasted before.
    let saved: [NSPasteboardItem]
    if let pending = restoring, board.changeCount == pending.ours {
      saved = pending.saved
      pending.task.cancel()
      restoring = nil
    } else {
      saved = copyItems(of: board)
    }
    board.clearContents()
    let item = NSPasteboardItem()
    item.setString(text, forType: .string)
    // Clipboard managers skip items marked like this, so the text doesn't end up in their history.
    item.setData(Data(), forType: NSPasteboard.PasteboardType("org.nspasteboard.TransientType"))
    item.setData(Data(), forType: NSPasteboard.PasteboardType("org.nspasteboard.ConcealedType"))
    guard board.writeObjects([item]) else {
      if !saved.isEmpty { board.writeObjects(saved) }
      return false
    }
    let ours = board.changeCount

    // If Control or Option were still down, the app would receive ⌃⌥⌘V. Wait for them, 2 seconds at most.
    for _ in 0..<40 {
      if NSEvent.modifierFlags.intersection([.control, .option]).isEmpty { break }
      try? await Task.sleep(for: .milliseconds(50))
    }
    // Focus may have moved during that wait, even into a password field: then nothing is pasted.
    guard !Task.isCancelled, board.changeCount == ours,
      NSEvent.modifierFlags.intersection([.control, .option, .shift, .command]).isEmpty,
      isSameBoxActive, let now = element, isEditable(now), !isPassword(now) else {
      if board.changeCount == ours {
        board.clearContents()
        if !saved.isEmpty { board.writeObjects(saved) }
      }
      return false
    }
    pressCommandV(for: app.processIdentifier)

    // A busy app (Electron, say) reads the clipboard late. Restoring too soon would paste the user's
    // own clipboard instead, so it is put back 1.5 seconds later, without making the answer wait.
    let task = Task { @MainActor [weak self] in
      try? await Task.sleep(for: .milliseconds(1500))
      guard !Task.isCancelled else { return }
      // Put the user's clipboard back, unless they copied something new in the meantime.
      if board.changeCount == ours {
        board.clearContents()
        if !saved.isEmpty { board.writeObjects(saved) }
      }
      self?.restoring = nil
    }
    restoring = (ours: ours, saved: saved, task: task)
    return true
  }

  /// The clipboard waiting to be put back after a paste.
  private var restoring: (ours: Int, saved: [NSPasteboardItem], task: Task<Void, Never>)?

  private func pressCommandV(for pid: pid_t) {
    let source = CGEventSource(stateID: .combinedSessionState)
    let key = CGKeyCode(kVK_ANSI_V)
    for down in [true, false] {
      guard let event = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: down) else { continue }
      event.flags = .maskCommand
      event.postToPid(pid)
    }
  }

  private func copyItems(of board: NSPasteboard) -> [NSPasteboardItem] {
    (board.pasteboardItems ?? []).map { old in
      let copy = NSPasteboardItem()
      for type in old.types {
        if let data = old.data(forType: type) { copy.setData(data, forType: type) }
      }
      return copy
    }
  }

  // ---- reading the accessibility tree ----

  private func isEditable(_ element: AXUIElement) -> Bool {
    let role: String? = attribute(element, kAXRoleAttribute)
    let editableRoles: Set<String> = [kAXTextFieldRole, kAXTextAreaRole, kAXComboBoxRole, "AXSearchField"]
    if let role, editableRoles.contains(role) { return true }
    // Web pages and editors such as Notion: a box whose text or cursor can be set.
    var settable = DarwinBoolean(false)
    if AXUIElementIsAttributeSettable(element, kAXValueAttribute as CFString, &settable) == .success, settable.boolValue {
      return true
    }
    return AXUIElementIsAttributeSettable(element, kAXSelectedTextRangeAttribute as CFString, &settable) == .success
      && settable.boolValue
  }

  private func isPassword(_ element: AXUIElement) -> Bool {
    let subrole: String? = attribute(element, kAXSubroleAttribute)
    if subrole == kAXSecureTextFieldSubrole { return true }
    // Some apps draw their own password boxes; macOS still turns on secure typing for them.
    let role: String? = attribute(element, kAXRoleAttribute)
    return IsSecureEventInputEnabled() && role == kAXTextFieldRole
  }

  private func attribute<T>(_ element: AXUIElement, _ name: String) -> T? {
    var value: CFTypeRef?
    guard AXUIElementCopyAttributeValue(element, name as CFString, &value) == .success, let value else { return nil }
    if T.self == AXUIElement.self {
      guard CFGetTypeID(value) == AXUIElementGetTypeID() else { return nil }
      return (value as! T)
    }
    return value as? T
  }
}
