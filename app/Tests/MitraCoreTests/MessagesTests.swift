// Checks Swift's message format against protocol/examples.json, the same file the helper's tests use.
import Foundation
import Testing

@testable import MitraCore

private func examples(_ side: String) throws -> [Data] {
  let repo = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../../..")
  let data = try Data(contentsOf: repo.appending(path: "protocol/examples.json"))
  let all = try #require(try JSONSerialization.jsonObject(with: data) as? [String: [[String: Any]]])
  return try #require(all[side]).map { try JSONSerialization.data(withJSONObject: $0) }
}

private func sameJSON(_ a: Data, _ b: Data) throws -> Bool {
  let left = try JSONSerialization.jsonObject(with: a) as? NSDictionary
  let right = try JSONSerialization.jsonObject(with: b) as? NSDictionary
  return left != nil && left == right
}

@Test func appMessagesMatchTheSharedExamples() throws {
  let all = try examples("app")
  #expect(all.count == 35)
  for example in all {
    let message = try JSONDecoder().decode(AppMessage.self, from: example)
    #expect(try sameJSON(try JSONEncoder().encode(message), example))
  }
}

@Test func helperMessagesMatchTheSharedExamples() throws {
  let all = try examples("helper")
  #expect(all.count == 66)
  for example in all {
    let message = try JSONDecoder().decode(HelperMessage.self, from: example)
    #expect(try sameJSON(try JSONEncoder().encode(message), example))
  }
}

@Test func anUnknownMessageIsAnErrorNotACrash() {
  let unknown = Data(#"{"type":"turn.dance","turnId":"t1"}"#.utf8)
  #expect(throws: (any Error).self) { try JSONDecoder().decode(HelperMessage.self, from: unknown) }
}
