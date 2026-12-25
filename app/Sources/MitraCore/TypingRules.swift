// Where Mitra may type, and how: paste into the text box the user was in, or show the text on a card
// with Copy, or refuse.
//
// Where it fits: TextTyper remembers the text box when the keys go down and tells the helper about it
// (turn.screen's textBox). When the AI asks to type, typingPlan decides, with no windows involved, so
// every rule is tested here.
//
//   the same text box, still active       paste (line breaks at the end removed)
//   another app, another box, or no box    a card with Copy
//   a password field                       refuse
//   a terminal                            always a Copy card, so shell input is deliberate

import Foundation

public enum TextBoxState: String, Codable, Equatable, Sendable {
  /// No text box is active. Called `noBox` because `.none` would be confused with Optional's.
  case noBox = "none"
  case password, ready
}

/// The text box the cursor was in when the keys went down, as the helper is told about it.
public struct TextBox: Codable, Equatable, Sendable {
  public var state: TextBoxState
  /// The selected text, only when screen sharing is on and the app isn't hidden. At most 4000 characters.
  public var selected: String?

  public init(state: TextBoxState, selected: String? = nil) {
    self.state = state
    self.selected = selected.flatMap { $0.isEmpty ? nil : cutText($0) }
  }
}

public enum TypingPlan: Equatable, Sendable {
  case paste(String)
  case card(String)
  case refuse
}

public func typingPlan(_ text: String, box: TextBox?, sameBox: Bool, isTerminal: Bool) -> TypingPlan {
  switch box?.state {
  case .password: return .refuse
  case nil, .noBox: return .card(text)
  case .ready:
    guard sameBox else { return .card(text) }
    var trimmed = text
    while let last = trimmed.last, last.isNewline { trimmed.removeLast() }
    if trimmed.isEmpty { return .card(text) }
    guard !isTerminal, !trimmed.unicodeScalars.contains(where: {
      ($0.value < 32 && ![9, 10, 13].contains($0.value)) || $0.value == 127
    }) else { return .card(text) }
    return .paste(trimmed)
  }
}

/// Apps where pressing Return runs a command. Mitra only offers Copy there.
public func isTerminal(bundleID: String?) -> Bool {
  let terminals: Set<String> = [
    "com.apple.terminal", "com.googlecode.iterm2", "dev.warp.warp-stable", "com.mitchellh.ghostty",
    "net.kovidgoyal.kitty", "io.alacritty", "co.zeit.hyper", "com.github.wez.wezterm",
  ]
  return bundleID.map { terminals.contains($0.lowercased()) } ?? false
}

/// At most `limit` characters as JavaScript counts them (UTF-16), never splitting a letter or an emoji.
public func cutText(_ text: String, limit: Int = 4000) -> String {
  guard text.utf16.count > limit else { return text }
  var count = 0
  var kept = ""
  for character in text {
    let size = character.utf16.count
    if count + size > limit { break }
    count += size
    kept.append(character)
  }
  return kept
}
