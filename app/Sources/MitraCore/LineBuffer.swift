// Turns a stream of bytes into whole lines.
//
// The helper's output arrives in chunks of any size: half a message, or three at once. This keeps
// the unfinished end until the rest arrives. It splits on the newline byte before turning bytes
// into text, so a Hindi letter (three bytes) cut in half by a chunk is never damaged.

import Foundation

public struct LineBuffer: Sendable {
  private var pending = Data()
  private static let newline = UInt8(ascii: "\n")

  public init() {}

  /// Add bytes and get back every line that is now complete, without its newline.
  public mutating func append(_ data: Data) -> [Data] {
    pending.append(data)
    var lines: [Data] = []
    while let end = pending.firstIndex(of: Self.newline) {
      // Data(...) makes a fresh copy whose indexes start at 0, which is easier to use safely.
      let line = Data(pending[pending.startIndex..<end])
      if !line.isEmpty { lines.append(line) }
      pending = Data(pending[pending.index(after: end)...])
    }
    return lines
  }
}
