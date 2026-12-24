// Where Mitra's memory lives, and how much it holds. The helper writes these files
// (helper/src/memory/book.ts); the app only shows them in Finder and counts their lines for Settings.

import Foundation

public enum MemoryFiles {
  /// ~/Library/Application Support/Mitra/memory, the same folder the helper uses.
  public static var folder: URL {
    let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    return support.appending(path: "Mitra/memory", directoryHint: .isDirectory)
  }

  /// The two files Mitra reads before every answer.
  public static let names = ["USER.md", "MEMORY.md"]

  /// How many facts a memory file holds: "- " lines under a "## " heading, as the helper reads them.
  public static func factCount(in text: String) -> Int {
    var underHeading = false
    var count = 0
    for line in text.split(separator: "\n", omittingEmptySubsequences: false) {
      let trimmed = line.trimmingCharacters(in: .whitespaces)
      if trimmed.hasPrefix("## ") {
        underHeading = true
      } else if underHeading, trimmed.hasPrefix("- ") || trimmed.hasPrefix("* "), trimmed.count > 2 {
        count += 1
      }
    }
    return count
  }

  /// All facts in both files. A missing file counts as empty.
  public static func factCount(in folder: URL = folder) -> Int {
    names.reduce(0) { total, name in
      let text = (try? String(contentsOf: folder.appending(path: name), encoding: .utf8)) ?? ""
      return total + factCount(in: text)
    }
  }
}
