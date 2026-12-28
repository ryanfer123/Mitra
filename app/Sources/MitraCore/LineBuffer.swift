// Turns a stream of bytes into whole lines.
//
// The helper's output arrives in chunks of any size: half a message, or three at once. This keeps
// the unfinished end until the rest arrives. It splits on the newline byte before turning bytes
// into text, so a Hindi letter (three bytes) cut in half by a chunk is never damaged.

import Foundation

public struct LineBuffer: Sendable {
  private var pending = Data()
  private static let newline = Data([UInt8(ascii: "\n")])

  public init() {}

  /// Add bytes and get back every line that is now complete, without its newline.
  public mutating func append(_ data: Data) -> [Data] {
    // Scan only new bytes. A photo can span hundreds of reads, and a single
    // read can also contain many short messages.
    var lines: [Data] = []
    var start = data.startIndex
    while let end = data.range(of: Self.newline, in: start..<data.endIndex) {
      let part = data[start..<end.lowerBound]
      if !pending.isEmpty {
        pending.append(part)
        lines.append(pending)
        pending = Data()
      } else if !part.isEmpty {
        lines.append(Data(part))
      }
      start = end.upperBound
    }
    if start < data.endIndex { pending.append(data[start...]) }
    return lines
  }
}
