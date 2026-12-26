import Foundation

/// Audio and sentence text can arrive in either order. Only reveal sentences
/// the player has actually reached, in playback order, even in the copy action.
public struct CaptionTranscript: Sendable {
    private var sentences: [Int: String] = [:]
    private var played: [Int] = []

    public init() {}

    public var current: String? { played.last.flatMap { sentences[$0] } }

    public var transcript: String {
        played.compactMap { sentences[$0] }.joined(separator: "\n")
    }

    public mutating func receive(_ line: Int, _ text: String) {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        sentences[line] = text
    }

    public mutating func start(_ line: Int) {
        guard played.last != line else { return }
        played.append(line)
    }
}
