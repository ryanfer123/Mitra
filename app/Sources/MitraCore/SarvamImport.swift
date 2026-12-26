import Foundation

/// Parse a single assignment only. Never run the file or expand shell variables.
public func sarvamValue(in source: String) -> String? {
  var result: String?
  for line in source.split(whereSeparator: \.isNewline) {
    let parts = line.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
    guard parts.count == 2 else { continue }
    let name = parts[0].trimmingCharacters(in: .whitespaces)
    guard name == "SARVAM_API_KEY" || name == "export SARVAM_API_KEY" else { continue }
    guard result == nil else { return nil }
    var raw = parts[1].trimmingCharacters(in: .whitespaces)
    if let quote = raw.first, quote == "\"" || quote == "'" {
      guard let end = raw.dropFirst().firstIndex(of: quote) else { return nil }
      let rest = raw[raw.index(after: end)...].trimmingCharacters(in: .whitespaces)
      guard rest.isEmpty || rest.hasPrefix("#") else { return nil }
      raw = String(raw[raw.index(after: raw.startIndex)..<end])
    } else if let comment = raw.range(of: #"\s+#"#, options: .regularExpression) {
      raw = String(raw[..<comment.lowerBound])
    }
    guard !raw.isEmpty, raw.count <= 512, !raw.hasPrefix("#"),
      raw.utf8.allSatisfy({ (33...126).contains($0) && ![34,36,39,96].contains($0) }) else { return nil }
    result = raw
  }
  return result
}
