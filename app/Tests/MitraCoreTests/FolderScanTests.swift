import Foundation
import Testing
import UniformTypeIdentifiers

@testable import MitraCore

struct FolderScanTests {
  private func withFolder(_ files: [String: Int] = [:], _ run: (URL) async throws -> Void) async throws {
    let fm = FileManager.default
    let root = fm.temporaryDirectory.appending(path: UUID().uuidString, directoryHint: .isDirectory)
    try fm.createDirectory(at: root, withIntermediateDirectories: false)
    defer { try? fm.removeItem(at: root) }
    for (name, count) in files {
      try Data(repeating: 65, count: count).write(to: root.appending(path: name))
    }
    try await run(root)
  }

  @Test func emptyFolderHasNoGroups() async throws {
    try await withFolder { root in
      let groups = try await FolderScan.scan(root)
      #expect(groups.isEmpty)
    }
  }

  @Test func skipsHiddenItems() async throws {
    try await withFolder([".hidden.txt": 80, "visible.txt": 32]) { root in
      let groups = try await FolderScan.scan(root)
      #expect(groups.flatMap(\.files).map(\.lastPathComponent) == ["visible.txt"])
      #expect(groups.first?.bytes == 32)
    }
  }

  @Test func neverDescendsIntoSubfolders() async throws {
    try await withFolder { root in
      let child = root.appending(path: "child")
      try FileManager.default.createDirectory(at: child, withIntermediateDirectories: false)
      try Data([65]).write(to: child.appending(path: "private.txt"))
      let groups = try await FolderScan.scan(root)
      #expect(groups.isEmpty)
    }
  }

  @Test func ignoresSymlinksAndBrokenLinks() async throws {
    try await withFolder(["real.txt": 5]) { root in
      for name in ["real", "missing"] {
        try FileManager.default.createSymbolicLink(
          at: root.appending(path: "\(name)-link.txt"), withDestinationURL: root.appending(path: "\(name).txt"))
      }
      let groups = try await FolderScan.scan(root)
      #expect(groups.flatMap(\.files).map(\.lastPathComponent) == ["real.txt"])
    }
  }

  @Test func sumsLogicalBytesAndPreservesFileSizes() async throws {
    try await withFolder(["first.txt": 3, "second.txt": 101, "third.txt": 12]) { root in
      let groups = try await FolderScan.scan(root)
      #expect(groups.count == 1)
      #expect(groups.first?.bytes == 116)
      #expect(groups.first?.entries.map(\.bytes) == [101, 12, 3])
      #expect(groups.first?.files.map(\.lastPathComponent) == ["second.txt", "third.txt", "first.txt"])
    }
  }

  @Test func zeroLengthFilesStayVisible() async throws {
    try await withFolder(["empty.txt": 0]) { root in
      let groups = try await FolderScan.scan(root)
      #expect(groups.first?.entries.count == 1)
      #expect(groups.first?.bytes == 0)
    }
  }

  @Test func categorySortIsDeterministic() async throws {
    try await withFolder(["portrait.jpg": 5, "scene.png": 6, "cover.pdf": 11, "notes.txt": 24]) { root in
      let groups = try await FolderScan.scan(root)
      #expect(groups.map(\.id) == ["Text", "Images", "PDFs"])
      #expect(groups.map(\.bytes) == [24, 11, 11])
    }
  }

  @Test func equalSizesUseNaturalFinderOrder() async throws {
    try await withFolder(["page 10.txt": 2, "page 2.txt": 2, "page 1.txt": 2]) { root in
      let groups = try await FolderScan.scan(root)
      #expect(groups.first?.files.map(\.lastPathComponent) == ["page 1.txt", "page 2.txt", "page 10.txt"])
    }
  }

  @Test func scannerPreservesUnicodeAndPercentInNames() async throws {
    let name = "दिल्ली 50% #1.txt"
    try await withFolder([name: 30]) { root in
      let groups = try await FolderScan.scan(root)
      #expect(groups.first?.files.first?.lastPathComponent == name)
    }
  }

  @Test func rescanReflectsOnlyCurrentItems() async throws {
    try await withFolder(["notes.txt": 19]) { root in
      let first = try await FolderScan.scan(root)
      #expect(first.first?.bytes == 19)
      try Data([66]).write(to: root.appending(path: "notes.txt"))
      let second = try await FolderScan.scan(root)
      #expect(second.first?.bytes == 1)
    }
  }

  @Test func missingFolderThrowsInsteadOfMasqueradingAsEmpty() async throws {
    try await withFolder { root in
      await #expect(throws: CocoaError.self) {
        _ = try await FolderScan.scan(root.appending(path: "missing"))
      }
    }
  }

  @Test func cancelledScanDoesNotReturnPartialTotals() async throws {
    try await withFolder(["notes.txt": 3]) { root in
      let task = Task {
        withUnsafeCurrentTask { $0?.cancel() }
        return try await FolderScan.scan(root)
      }
      await #expect(throws: CancellationError.self) { _ = try await task.value }
    }
  }

  @Test func commonTypesUseReadableGroups() {
    #expect(FolderScan.category(.png) == "Images")
    #expect(FolderScan.category(.quickTimeMovie) == "Videos")
    #expect(FolderScan.category(.mp3) == "Audio")
    #expect(FolderScan.category(.zip) == "Archives")
    #expect(FolderScan.category(.pdf) == "PDFs")
    #expect(FolderScan.category(.plainText) == "Text")
    #expect(FolderScan.category(nil) == "Other")
  }
}
