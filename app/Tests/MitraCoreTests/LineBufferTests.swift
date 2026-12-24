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
