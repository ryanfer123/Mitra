import Foundation
import Testing
@testable import MitraCore

@Test func explicitScreenCommandsOnly() throws {
  #expect(LocalScreen(" Point to Settings! ") == .point("Settings"))
  #expect(LocalScreen("Summarise my screen.") == .explain)
  #expect(LocalScreen("How do I explain my screen?") == nil)
  #expect(LocalScreen("Point to ") == nil)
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
