import Foundation
import Testing
@testable import MitraCore

@Test func libraryAllowsIndicTextButExcludesHiddenAndDuplicateInstructions() throws {
  let examples = ["पृथ्वी और चाँद दिखाओ", "Show\nAnother line", "A\u{202E}B", " ", "A\u{200B}B", String(repeating:"a", count:501), "Second"]
    .enumerated().map { index,text -> [String:Any] in
      ["id":index == 6 ? 0 : index, "title":"Lesson", "prompt":text]
    }
  let list = try SharedExample.library(JSONSerialization.data(withJSONObject:examples))
  #expect(list.map(\.prompt) == ["पृथ्वी और चाँद दिखाओ"])
}
