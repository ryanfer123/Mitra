import Foundation
import MitraCore
import Testing

@Test func toolbarDefaultsToSideAndSurvivesReopening() throws {
  let suite = "toolbar-tests-" + UUID().uuidString
  let store = try #require(UserDefaults(suiteName: suite))
  defer { store.removePersistentDomain(forName: suite) }
  #expect(CardToolbarLayout.read(from: store) == .side)
  #expect(CardToolbarLayout.shouldHide(in: store))
  CardToolbarLayout.setAutoHide(false, in: store)
  #expect(!CardToolbarLayout.shouldHide(in: store))
  for layout in CardToolbarLayout.allCases {
    layout.save(to: store)
    let reopened = try #require(UserDefaults(suiteName: suite))
    #expect(CardToolbarLayout.read(from: reopened) == layout)
  }
  store.set("retired", forKey: CardToolbarLayout.key)
  #expect(CardToolbarLayout.read(from: store) == .side)
}
