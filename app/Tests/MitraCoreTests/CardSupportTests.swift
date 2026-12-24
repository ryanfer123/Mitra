import Foundation
import Testing

@testable import MitraCore

@Test func theLinkBookKnowsOnlyWhatItWasTold() {
  var book = LinkBook()
  book.add(number: 4, url: "https://example.com/four")
  #expect(book.link(for: 4)?.host == "example.com")
  #expect(book.link(for: 5) == nil)
  book.add(number: 6, url: "javascript:alert(1)")
  #expect(book.link(for: 6) == nil)  // stored, but never openable
}

@Test func theLinkBookKeepsTheNewest200() {
  var book = LinkBook()
  for number in 1...250 { book.add(number: number, url: "https://example.com/\(number)") }
  #expect(book.count == 200)
  #expect(book.link(for: 50) == nil)
  #expect(book.link(for: 51) != nil)
  #expect(book.link(for: 250) != nil)
}

@Test func theRegionMustBeTwoCapitalLetters() {
  #expect(cleanRegion("IN") == "IN")
  #expect(cleanRegion("in") == nil)
  #expect(cleanRegion("419") == nil)
  #expect(cleanRegion("USA") == nil)
  #expect(cleanRegion("É1") == nil)
  #expect(cleanRegion(nil) == nil)
}

@Test func theCityIsTrimmedAndShortened() {
  #expect(cleanCity("  Pune \n") == "Pune")
  #expect(cleanCity("   ") == "")
  #expect(cleanCity(String(repeating: "a", count: 150)).count == 100)
}

@Test func keysSavedBeforeBraveExistedStillLoad() throws {
  let old = Data(#"{"sarvam":"a","fish":"b","openai":"c"}"#.utf8)
  let keys = try JSONDecoder().decode(ApiKeys.self, from: old)
  #expect(keys.openai == "c")
  #expect(keys.brave == nil)
  // And a new value survives a round trip.
  var withBrave = keys
  withBrave.brave = "d"
  let back = try JSONDecoder().decode(ApiKeys.self, from: JSONEncoder().encode(withBrave))
  #expect(back.brave == "d")
}
