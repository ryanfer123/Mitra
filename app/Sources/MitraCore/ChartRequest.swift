import Foundation

/// Parse only explicit chart requests. Labels and numbers come directly from the user.
public struct ChartRequest: Equatable, Sendable {
  public struct Bar: Equatable, Sendable {
    public let label: String
    public let value: Double
  }
  public let title: String
  public let bars: [Bar]

  public init?(_ input: String) {
    let parts = input.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ":", maxSplits: 1)
    guard parts.count == 2, let verb = parts[0].split(separator: " ").first,
          ["chart", "plot", "graph"].contains(verb.lowercased()) else { return nil }
    let heading = parts[0].dropFirst(verb.count).trimmingCharacters(in: .whitespaces)
    title = heading.isEmpty ? "Comparison" : heading
    let items = parts[1].split(whereSeparator: { ",;\n".contains($0) })
    guard (2...12).contains(items.count) else { return nil }
    var rows: [Bar] = []
    for item in items {
      let words = item.split(whereSeparator: { $0.isWhitespace || $0 == "=" })
      guard words.count >= 2, let number = Double(words.last!), number.isFinite, abs(number) <= 1e15 else { return nil }
      rows.append(Bar(label: words.dropLast().joined(separator: " "), value: number))
    }
    bars = rows
  }
}
