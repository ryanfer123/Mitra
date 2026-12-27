import Foundation

/// Never split a composed character or let a page select a different origin.
public enum VisibleInput {
  public static let home = URL(string:"https://duckduckgo.com/")!
  public static func trusted(_ url:URL?, result:String? = nil) -> Bool {
    guard let url, url.scheme == "https", url.host()?.lowercased() == home.host(),
          url.user() == nil, url.password() == nil, url.port == nil,
          url.path == "/" || url.path.isEmpty else { return false }
    if let result {
      let parts = URLComponents(string:url.absoluteString.replacingOccurrences(of:"+",with:"%20"))
      let values = parts?.queryItems?.filter { $0.name == "q" }
      return values?.count == 1 && values?.first?.value == result
    }
    // A blank landing page can carry browser attribution parameters.
    guard let parts = URLComponents(url:url,resolvingAgainstBaseURL:false) else { return false }
    return url.fragment == nil && !(parts.queryItems ?? []).contains { ["q","query","url","redirect","next"].contains($0.name.lowercased()) }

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
