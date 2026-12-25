import Foundation

/// A remote example must be readable as a single line before it reaches the composer.
public struct SharedExample: Decodable, Identifiable, Sendable {
  public let id: Int
  public let title: String
  public let prompt: String

  public static func library(_ data: Data) throws -> [Self] {
    let items = try JSONDecoder().decode([Self].self, from: data)
    var seen = Set<Int>()
    func readable(_ text: String, limit: Int) -> Bool {
      guard text.utf16.count <= limit, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return false }
      return !text.unicodeScalars.contains { scalar in
        scalar.properties.isBidiControl || scalar.properties.generalCategory == .control ||
        [0x2028,0x2029,0x200b,0x2060,0xfeff].contains(scalar.value)
      }
    }
    return Array(items.filter {
      readable($0.title, limit: 70) && readable($0.prompt, limit: 500) && seen.insert($0.id).inserted
    }.prefix(20))
  }
}
