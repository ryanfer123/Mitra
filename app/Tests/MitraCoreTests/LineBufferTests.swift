import Foundation
import Testing

@testable import MitraCore

@Test func linesSplitAcrossChunksAreJoined() {
  var buffer = LineBuffer()
  #expect(buffer.append(Data("{\"a\":1}\n{\"b\"".utf8)) == [Data("{\"a\":1}".utf8)])
  #expect(buffer.append(Data(":2}\n".utf8)) == [Data("{\"b\":2}".utf8)])
}

@Test func aHindiCharacterCutInHalfSurvives() {
  let line = Data("नमस्ते\n".utf8)
  var buffer = LineBuffer()
  #expect(buffer.append(line.prefix(4)).isEmpty)
  let lines = buffer.append(line.dropFirst(4))
  #expect(lines.map { String(decoding: $0, as: UTF8.self) } == ["नमस्ते"])
}

@Test func blankLinesAreSkipped() {
  var buffer = LineBuffer()
  #expect(buffer.append(Data("\n\nx\n".utf8)) == [Data("x".utf8)])
}

@Test func slicedChunksPreserveMessageBoundariesAndZeroBasedIndexes() {
  let input = Data("\nfirst\n\nनमस्ते\nthird line is longer than inline data\n\ntail".utf8)
  let expected = ["first", "नमस्ते", "third line is longer than inline data", "tail"].map { Data($0.utf8) }
  for size in 1...input.count {
    var buffer = LineBuffer()
    var lines: [Data] = []
    for start in stride(from: 0, to: input.count, by: size) {
      lines += buffer.append(input[start..<min(start + size, input.count)])
      #expect(buffer.append(Data()).isEmpty)
    }
    lines += buffer.append(Data("\n".utf8))
    #expect(lines == expected)
    #expect(lines.allSatisfy { $0.startIndex == 0 })
  }
}

@Test func largeMessageFollowedByCompleteAndPartialLines() {
  var buffer = LineBuffer()
  let payload = Data(repeating: 65, count: 512 * 1024)
  for start in stride(from: 0, to: payload.count, by: 4096) {
    #expect(buffer.append(payload[start..<(start + 4096)]).isEmpty)
  }
  #expect(buffer.append(Data("\nnext\npar".utf8)) == [payload, Data("next".utf8)])
  #expect(buffer.append(Data("tial\n".utf8)) == [Data("partial".utf8)])
}
