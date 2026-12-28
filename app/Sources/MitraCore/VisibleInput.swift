import Foundation

/// Never split a composed character or let a page select a different origin.
public enum VisibleInput {
  /// A browser address bar also accepts URLs, scripts and local paths. Only
  /// submit ordinary search terms. Never follow an address supplied as a query.
  public static func webQuery(_ input:String) -> Bool {
    guard !prefixes(input).isEmpty, input.count <= 320, input == input.trimmingCharacters(in:.whitespacesAndNewlines),
          !input.contains(where:{ ":/\\@!%".contains($0) }),
          !input.hasPrefix("~"), !input.hasPrefix("?"), !input.hasPrefix(">"),
          !input.contains(/(?i)^[^\s]+[.。．｡][^\s]+$/) else { return false }
    return input.contains { $0.isLetter || $0.isNumber }
  }

  /// Verify the resulting HTTPS search, including a literal plus in C++.
  public static func searchResult(_ url:URL?, query:String) -> Bool {
    guard let url, url.scheme == "https", url.user() == nil, url.password() == nil, url.port == nil,
          let host = url.host(), !host.isEmpty,
          let parts = URLComponents(string:url.absoluteString.replacingOccurrences(of:"+",with:"%20")) else { return false }
    let values = (parts.queryItems ?? []).filter { ["q","query","p","text","search"].contains($0.name.lowercased()) }
    return values.count == 1 && values[0].value?.utf16.elementsEqual(query.utf16) == true
  }

  // Foundation groups zero-width joiners with controls, but they also
  // join emoji and Indic letters. Keep them within visible graphemes.
  static func plain(_ input:String) -> Bool {
    let visible = input.unicodeScalars.filter { $0.value != 0x200d && $0.value != 0x200c }
    return MacPlan.plain(String(String.UnicodeScalarView(visible)))
  }

  public static func prefixes(_ input:String) -> [String] {
    guard plain(input), input.count <= 500, input.utf8.count <= 4096 else { return [] }
    let letters = Array(input)
    let step = max(1,(letters.count+79)/80)
    return stride(from:0,to:letters.count,by:step).map { String(letters.prefix($0+step)) }
  }

  /// AXSelectedTextRange uses UTF-16 offsets. Only insert the next chunk at
  /// the end of Mitra's own text, with no active selection to overwrite.
  public static func insertion(previous:String, next:String, caret:CFRange) -> String? {
    guard caret.length == 0, caret.location == previous.utf16.count,
          next.utf16.starts(with:previous.utf16), next.count > previous.count,
          next.starts(with:previous), plain(next) else { return nil }
    return String(next.dropFirst(previous.count))
  }
}

extension VisibleInput {
  public enum SearchField: Sendable, Equatable { case empty, alreadyRequested, replaceNative, unavailable }

  /// A repeated native search can reuse an exact match. Ignore neither
  /// accents nor spacing. A web field always needs a fresh submission.
  public static func searchField(_ value: String?, query: String, web: Bool) -> SearchField {
    guard let value, !prefixes(query).isEmpty else { return .unavailable }
    if value.isEmpty { return .empty }
    guard !web else { return .unavailable }
    return value.utf16.elementsEqual(query.utf16) ? .alreadyRequested : .replaceNative
  }

  public enum Stop: String, Sendable {
    case target, text, selection, timeout, rejected
  }

  /// Read back each edit before issuing the next. Some web views publish the
  /// value and the UTF-16 cursor in separate Accessibility updates.
  @MainActor public static func write(
    _ text: String, inserting: Bool, delay: Duration, replacingNativeSearch original: String = "",
    valid: () -> Bool, value: () -> String?, caret: () -> CFRange?,
    edit: (String) -> Bool
  ) async -> Stop? {
    // Avoid transient trailing spaces in WebKit fields. Send whitespace
    // with the next visible grapheme, then verify the full prefix as usual.
    let prefixesToType = prefixes(text).filter { prefix in
      !inserting || prefix.utf16.count == text.utf16.count || prefix.last?.isWhitespace != true
    }
    guard !prefixesToType.isEmpty, !inserting || original.isEmpty else { return .text }
    // Changing a populated native search can rebuild the results and invalidate
    // its AX element. Commit the full replacement once, then only read it back.
    let chunks = original.isEmpty ? prefixesToType : [text]
    var previous: String?
    var expected = original
    // The last iteration is a read-only confirmation of the complete text.
    for index in 0...chunks.count {
      for attempt in 0...9 {
        guard !Task.isCancelled, valid() else { return .target }
        if let actual = value() {
          if actual.utf16.elementsEqual(expected.utf16) {
            if index == chunks.count { return nil }
            if !inserting { break }
            if let range = caret() {
              guard range.length == 0 else { return .selection }
              if range.location == expected.utf16.count { break }
              guard range.location == previous?.utf16.count else { return .selection }
            }
          } else if previous?.utf16.elementsEqual(actual.utf16) != true {
            return .text
          }
        }
        guard attempt < 9 else { return .timeout }
        try? await Task.sleep(for:.milliseconds(40))
      }
      guard !Task.isCancelled, valid(), index < chunks.count else { return .target }
      guard value()?.utf16.elementsEqual(expected.utf16) == true else { return .text }
      let next = chunks[index]
      let payload: String
      if inserting {
        guard let range = caret(), let suffix = insertion(previous:expected,next:next,caret:range)
          else { return .selection }
        payload = suffix
      } else { payload = next }
      guard edit(payload) else { return .rejected }
      previous = expected
      expected = next
      try? await Task.sleep(for:delay)
    }
    return .timeout
  }
}
