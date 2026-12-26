import Testing
@testable import MitraCore

@Test func quickActionsSwapAndPersist() {
  var buttons = QuickAccess()
  buttons.assign(.document, to: 0)
  buttons.assign(.clipboard, to: 1)
  #expect(buttons.actions == [.document, .clipboard, .capture])
  #expect(QuickAccess(rawValue: buttons.rawValue) == buttons)
  #expect(QuickAccess(rawValue: "mac,mac,capture") == nil)
  #expect(QuickAccess(rawValue: "document,mac,screen")?.actions == [.document, .folder, .screen])
  #expect(QuickAccess(rawValue: "folder,capture,mac")?.actions == [.folder, .capture, .clipboard])
  #expect(QuickAccess(rawValue: "timer,screen") == nil)
  #expect(QuickAccess(rawValue: "folder,screen,missing") == nil)
}

@Test func everyQuickActionFitsEachPosition() {
  let actions = QuickAction.allCases
  for a in actions {
    for b in actions where b != a {
      for c in actions where c != a && c != b {
        let input = [a, b, c].map(\.rawValue).joined(separator: ",")
        guard let initial = QuickAccess(rawValue: input) else {
          Issue.record("Rejected a valid layout")
          return
        }
        for item in actions {
          for slot in 0..<3 {
            var buttons = initial
            buttons.assign(item, to: slot)
            if buttons.actions[slot] != item || Set(buttons.actions).count != 3 ||
              QuickAccess(rawValue: buttons.rawValue) != buttons {
              Issue.record("Invalid quick action assignment")
              return
            }
          }
        }
      }
    }
  }
}
