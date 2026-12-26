import Foundation
import Testing
@testable import MitraCore

@Test func explicitScreenCommandsOnly() throws {
  #expect(LocalScreen(" Point to Settings! ") == .point("Settings"))
  #expect(LocalScreen("Summarise my screen.") == .explain)
  #expect(LocalScreen("How do I explain my screen?") == nil)
  #expect(LocalScreen("Point to ") == nil)
  #expect(LocalScreen("Explain what's on my screen right now.") == .explain)
  #expect(LocalScreen("What’s on my screen?") == .explain)
  #expect(LocalScreen("Please describe my screen now.") == .explain)
  #expect(LocalScreen("Translate what's on my screen into Hindi.") == nil)
  #expect(LocalScreen("Can you see my screen?") == nil)
  #expect(LocalScreen("Explain my screen and email it.") == nil)
  let request = HelperMessage.turnLocalScreen(turnId: "1", text: "Explain my screen")
  let data = try JSONEncoder().encode(request)
  #expect(try JSONDecoder().decode(HelperMessage.self, from: data) == request)
}

@Test func preferExactScreenLabelsAndClipToDisplay() {
  let button = FoundWords(box: CGRect(x: 1, y: 0, width: 30, height: 15), alone: true)
  let sentence = FoundWords(box: CGRect(x: 200, y: 50, width: 30, height: 15), alone: false)
  let size = CGSize(width: 1000, height: 1000)
  let matches = LocalScreen.marks([sentence,button], display: size)
  #expect(matches == [ScreenMark(x: 0,y: 0,width: 40,height: 21)])
  #expect(LocalScreen.marks(Array(repeating: sentence, count: 9), display: size).count == 5)
  #expect(LocalScreen.marks([sentence], display: .zero).isEmpty)
}

@Test func selectedWindowMatchesRespectDisplayOffsetAndClipping() {
  let display = CGRect(x: -1600, y: -100, width: 1600, height: 1000)
  let window = CGRect(x: -800, y: 100, width: 1000, height: 500)
  let words = [FoundWords(box: CGRect(x: 200, y: 100, width: 160, height: 80), alone: true),
               FoundWords(box: CGRect(x: 720, y: 0, width: 160, height: 80), alone: false),
               FoundWords(box: CGRect(x: 900, y: 0, width: 100, height: 80), alone: true)]
  let placed = LocalScreen.onDisplay(words, window: window, display: display)
  #expect(placed == [FoundWords(box: CGRect(x: 625, y: 250, width: 100, height: 40), alone: true),
                     FoundWords(box: CGRect(x: 950, y: 200, width: 50, height: 40), alone: false)])
  #expect(LocalScreen.onDisplay(words, window: window, display: .zero).isEmpty)
}
