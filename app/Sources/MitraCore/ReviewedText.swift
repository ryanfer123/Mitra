import Foundation

/// Keep the original text intact for selection, speech and copying. Only the
/// local model's input has a character limit.
public struct ReviewedText: Sendable {
    public static let explanationLimit = 3_600
    public let original: String
    public let count: Int

    public init(_ text: String) {
        original = text
        count = text.count
    }

    public var shortened: Bool { count > Self.explanationLimit }
    public var explanation: String { String(original.prefix(Self.explanationLimit)) }

    /// NSTextView uses UTF-16 offsets. Limit temporary highlight attributes
    /// when searching a large clipboard for a common letter.
    public func matches(_ query: String) -> TextMatches {
        let needle = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !needle.isEmpty else { return TextMatches() }
        let source = original as NSString
        var result = TextMatches()
        var start = 0
        while start < source.length {
            let range = source.range(of: needle, options: .caseInsensitive,
                                     range: NSRange(location: start, length: source.length - start))
            guard range.location != NSNotFound, range.length > 0 else { break }
            if result.ranges.count == 200 {
                result.more = true
                break
            }
            result.ranges.append(range)
            start = NSMaxRange(range)
        }
        return result
    }
}

public struct TextMatches: Equatable, Sendable {
    public fileprivate(set) var ranges: [NSRange] = []
    public fileprivate(set) var more = false

    public func step(from index: Int, backward: Bool = false) -> Int {
        guard !ranges.isEmpty else { return 0 }
        return (index + ranges.count + (backward ? -1 : 1)) % ranges.count
    }
}
