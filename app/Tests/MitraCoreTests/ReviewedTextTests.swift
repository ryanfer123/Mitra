import Foundation
import MitraCore
import Testing

@Suite struct ReviewedTextTests {
    @Test func emptyText() {
        let text = ReviewedText("")
        #expect(text.count == 0)
        #expect(text.matches("a").ranges.isEmpty)
    }
    @Test func whitespaceAndBreaksSurviveCopy() {
        let input = " Title \n\twhere?\r\n  "
        #expect(ReviewedText(input).original == input)
    }
    @Test func exactLimit() {
        let input = String(repeating: "👩🏽‍💻", count: 3600)
        let text = ReviewedText(input)
        #expect(!text.shortened)
        #expect(text.explanation == input)
    }
    @Test func localExplanationEndsAtCharacterBoundary() {
        let start = String(repeating: "a", count: 3599) + "👩🏽‍💻"
        let text = ReviewedText(start + "后")
        #expect(text.shortened)
        #expect(text.explanation == start)
        #expect(text.original.hasSuffix("后"))
    }
    @Test func noFindOnWhitespace() {
        #expect(ReviewedText("a b\nc").matches("  \n ").ranges.isEmpty)
    }
    @Test func searchUsesCaseInsensitiveLiteralText() {
        let hits = ReviewedText("Aa aA aa").matches(" aa ").ranges
        #expect(hits.map(\.location) == [0, 3, 6])
    }
    @Test func punctuationIsNotARegularExpression() {
        #expect(ReviewedText("ABC .* ?").matches(".*").ranges == [NSRange(location: 4, length: 2)])
    }
    @Test func nativeSelectionAfterEmoji() {
        let input = "🌍 दिल्ली की दिल्ली"
        let hits = ReviewedText(input).matches("दिल्ली").ranges
        #expect(hits.count == 2)
        #expect(hits.first?.location == 3)
        #expect(hits.map { (input as NSString).substring(with: $0) } == ["दिल्ली", "दिल्ली"])
    }
    @Test func nonOverlappingHits() {
        #expect(ReviewedText("aaaaa").matches("aa").ranges.map(\.location) == [0, 2])
    }
    @Test func wrapInBothDirections() {
        let hits = ReviewedText("blue blue blue").matches("blue")
        #expect(hits.step(from: 2) == 0)
        #expect(hits.step(from: 0, backward: true) == 2)
    }
    @Test func steppingNoMatches() {
        #expect(ReviewedText("one").matches("two").step(from: 0, backward: true) == 0)
    }
    @Test func limitIsHonest() {
        let exact = ReviewedText(String(repeating: "z", count: 200)).matches("z")
        #expect(!exact.more)
        let large = ReviewedText(String(repeating: "z", count: 5000)).matches("z")
        #expect(large.more)
        #expect(large.ranges.count == 200)
    }
}
