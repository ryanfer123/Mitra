// Tests for TypingRules.swift: where Mitra may type, and when it offers a Copy card instead.
import Foundation
import Testing

@testable import MitraCore

private let ready = TextBox(state: .ready)

@Test func typesIntoTheSameBoxWithoutTrailingLineBreaks() {
  #expect(typingPlan("Hi there\n\n", box: ready, sameBox: true, isTerminal: false) == .paste("Hi there"))
  #expect(typingPlan("Line one\nLine two", box: ready, sameBox: true, isTerminal: false) == .paste("Line one\nLine two"))
}

@Test func offersACardWhenTheBoxIsGoneOrWasNeverThere() {
  #expect(typingPlan("Hi", box: ready, sameBox: false, isTerminal: false) == .card("Hi"))
  #expect(typingPlan("Hi", box: TextBox(state: .noBox), sameBox: true, isTerminal: false) == .card("Hi"))
  #expect(typingPlan("Hi", box: nil, sameBox: true, isTerminal: false) == .card("Hi"))
  #expect(typingPlan("\n", box: ready, sameBox: true, isTerminal: false) == .card("\n"))
}

@Test func neverTypesIntoAPasswordField() {
  #expect(typingPlan("hunter2", box: TextBox(state: .password), sameBox: true, isTerminal: false) == .refuse)
  #expect(typingPlan("hunter2", box: TextBox(state: .password), sameBox: false, isTerminal: false) == .refuse)
}

@Test func alwaysReviewsTerminalInput() {
  #expect(typingPlan("git status\n", box: ready, sameBox: true, isTerminal: true) == .card("git status\n"))
  #expect(typingPlan("a\u{1b}b", box: ready, sameBox: true, isTerminal: false) == .card("a\u{1b}b"))
  #expect(typingPlan("cd x\nrm -rf y", box: ready, sameBox: true, isTerminal: true) == .card("cd x\nrm -rf y"))
  #expect(isTerminal(bundleID: "com.apple.Terminal"))
  #expect(isTerminal(bundleID: "com.googlecode.iterm2"))
  #expect(!isTerminal(bundleID: "com.apple.Notes"))
  #expect(!isTerminal(bundleID: nil))
}

@Test func longSelectionsAreCutWithoutSplittingALetter() {
  let emoji = String(repeating: "👋🏽", count: 1500)  // 4 UTF-16 units each
  let cut = cutText(emoji)
  #expect(cut.utf16.count <= 4000)
  #expect(cut.allSatisfy { $0 == "👋🏽" })
  #expect(TextBox(state: .ready, selected: "").selected == nil)
  #expect(TextBox(state: .ready, selected: String(repeating: "a", count: 5000)).selected?.count == 4000)
}
