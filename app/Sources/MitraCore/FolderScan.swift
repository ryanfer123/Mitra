import Foundation
import UniformTypeIdentifiers

public struct ScannedFile: Identifiable, Sendable {
  public var id: URL { url }
  public let url: URL
  public let bytes: Int64

  public init(url: URL, bytes: Int64) {
    self.url = url
    self.bytes = bytes
  }

  public static func byName(_ a: Self, _ b: Self) -> Bool {
    a.url.lastPathComponent.localizedStandardCompare(b.url.lastPathComponent) == .orderedAscending
  }
}

public struct FileGroup: Identifiable, Sendable {
  public let id: String
  public let entries: [ScannedFile]
  public let bytes: Int64
  public var files: [URL] { entries.map(\.url) }

  public init(id: String, entries: [ScannedFile]) {
    self.id = id
    self.entries = entries.sorted {
      $0.bytes == $1.bytes ? ScannedFile.byName($0, $1) : $0.bytes > $1.bytes
    }
    self.bytes = entries.reduce(0) { $0 + $1.bytes }
  }
}

public enum FolderScan {
  static func category(_ type: UTType?) -> String {
    if type?.conforms(to: .image) == true { return "Images" }
    if type?.conforms(to: .movie) == true { return "Videos" }
    if type?.conforms(to: .audio) == true { return "Audio" }
    if type?.conforms(to: .archive) == true { return "Archives" }
    if type?.conforms(to: .pdf) == true { return "PDFs" }
    if type?.conforms(to: .text) == true { return "Text" }
    return "Other"
  }

  /// Read metadata only. Top-level files, no aliases or symlinks to other locations.
  @concurrent
  public static func scan(_ folder: URL) async throws -> [FileGroup] {
    try Task.checkCancellation()
    let keys: Set<URLResourceKey> = [
      .isRegularFileKey, .isSymbolicLinkKey, .isAliasFileKey, .fileSizeKey, .contentTypeKey,
    ]
    let urls = try FileManager.default.contentsOfDirectory(
      at: folder, includingPropertiesForKeys: Array(keys), options: [.skipsHiddenFiles])
    var groups: [String: [ScannedFile]] = [:]
    for url in urls {
      try Task.checkCancellation()
      let info: URLResourceValues
      do {
        info = try url.resourceValues(forKeys: keys)
      } catch CocoaError.fileReadNoSuchFile {
        // Downloads can be renamed or removed before the enumeration finishes.
        continue
      }
      guard info.isRegularFile == true, info.isSymbolicLink != true, info.isAliasFile != true else { continue }
      let entry = ScannedFile(url: url, bytes: Int64(info.fileSize ?? 0))
      groups[category(info.contentType), default: []].append(entry)
    }
    return try groups.map { name, entries in
      try Task.checkCancellation()
      return FileGroup(id: name, entries: entries)
    }.sorted { $0.bytes == $1.bytes ? $0.id < $1.id : $0.bytes > $1.bytes }
  }
}
