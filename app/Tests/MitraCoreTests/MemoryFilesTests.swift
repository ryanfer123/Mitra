import Foundation
import Testing

@testable import MitraCore

@Test func countsOnlyFactLinesUnderHeadings() {
  let text = """
    # About you

    Mitra keeps this file. One fact per line, starting with "- ".
    - not a fact: above the first heading

    ## Who you are

    - Name: Jai
    - Lives in Pune

    ## How you like things done
    -
    * Short answers
    """
  #expect(MemoryFiles.factCount(in: text) == 3)
}

@Test func countsBothFilesAndTreatsAMissingOneAsEmpty() throws {
  let folder = FileManager.default.temporaryDirectory.appending(path: "mitra-memory-\(UUID().uuidString)")
  try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
  try "## Projects\n\n- mitra\n- Readflow\n".write(to: folder.appending(path: "MEMORY.md"), atomically: true, encoding: .utf8)
  #expect(MemoryFiles.factCount(in: folder) == 2)
}
