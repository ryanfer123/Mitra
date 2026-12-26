import Foundation
import Testing
@testable import MitraCore

@Suite struct WorkspacePairTests {
  @Test(arguments: [
    "Put VS Code and Clock side-by-side and start a 25-minute focus timer",
    "Open VS Code and Clock side by side and start a 25-minute focus timer",
    "Open VS Code and Clock side by side, then focus for 25 minutes.",
    "Can you open VS Code and Clock side by side and start a focus timer for 25 minutes?",
    "Cowork, launch VS Code and Clock side by side and then start a 25 minute focus session",
  ])
  func combined(_ line: String) {
    #expect(DesktopRequest(line) == .workSession(["vs code", "Clock"], 25))
  }

  @Test(arguments: [
    "Put PDFgear and VS Code side by side", "Place PDFgear and VS Code side-by-side.",
    "Could you arrange PDFgear and VS Code side by side?", "Show PDFgear and VS Code side by side",
    "Tile PDFgear and VS Code side by side"
  ])
  func namedLayout(_ line: String) {
    #expect(DesktopRequest(line) == .tile(["pdfgear", "vs code"]))
  }

  @Test func editsAndExpiry() throws {
    let now = Date()
    let pair = try #require(WorkspacePair(names: ["Visual Studio Code", "Clock"], thread: "t", date: now))
    #expect(DesktopRequest("Now swap sides.") == .editPair(.swap))
    #expect(DesktopRequest("Put them side by side") == .editPair(.tile))
    #expect(DesktopRequest("Please replace the right app with Calculator.") == .editPair(.replace("right", "calculator")))
    #expect(pair.applying(.swap) == ["Clock", "Visual Studio Code"])
    #expect(pair.applying(.replace("left","IINA")) == ["IINA","Clock"])
    #expect(pair.applying(.replace("right","VS Code")) == nil)
    #expect(pair.applying(.replace("Safari","Notes")) == nil)
    #expect(pair.applying(.tile, now: now.addingTimeInterval(300)) == nil)
    #expect(WorkspacePair(names: ["Chrome","Google Chrome"],thread:"t") == nil)
    #expect(WorkspacePair(names: ["Clock"],thread:"t") == nil)
  }

  @Test(arguments: [
    "Do not put Code and Clock side by side", "Put Code and Clock in a list",
    "Show Calendar and Mail", "Put Notes and delete files side by side",
    "Do not swap sides", "Swap sides and then send an email",
    "Replace the left app with Mail and send this", "Replace red with blue",
    "Replace the right app with ../Notes", "Why should I swap sides?"
  ])
  func rejectsUnrelatedEdits(_ line: String) {
    #expect(DesktopRequest(line) == nil)
  }

  @Test func adjustsForMinimumWidths() throws {
    let screen = CGRect(x: -1441, y: 32, width: 1441, height: 800)
    let wide = CGSize(width: 900, height: 800)
    let half = CGSize(width: 720, height: 800)
    for (sizes, split) in [([], 720), ([wide, half], 900), ([half, wide], 541)] {
      let pair = try #require(workspaceFrames(in: screen, measured: sizes))
      #expect(pair[0].width == CGFloat(split))
      #expect(pair[0].maxX == pair[1].minX)
      #expect(pair[0].union(pair[1]) == screen)
    }
    #expect(workspaceFrames(in: screen, measured: [wide]) == nil)
    #expect(workspaceFrames(in: screen, measured: [screen.size, half]) == nil)
    #expect(workspaceFrames(in: .zero) == nil)
  }

  @Test func evaluatesActualWindowPosition() {
    let left = CGRect(x: 0, y: 30, width: 720, height: 810)
    #expect(windowFits(left, target: left))
    #expect(windowFits(CGRect(x: 1, y: 30, width: 312, height: 420), target: left))
    #expect(!windowFits(left.offsetBy(dx: 720, dy: 0), target: left))
    #expect(!windowFits(CGRect(x: 0, y: 30, width: 830, height: 810), target: left))
    #expect(!windowFits(.zero, target: left))
  }
}
