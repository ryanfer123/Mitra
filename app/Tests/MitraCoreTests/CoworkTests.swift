import Testing
@testable import MitraCore

@Test func coworkKeepsAtLeastOneChoiceAndRestoresOrder() {
  var choices = CoworkTask.defaults
  for item in CoworkTask.allCases { choices = CoworkTask.toggling(item, in: choices) }
  #expect(CoworkTask.enabled(in: choices) == [.explain])
  #expect(CoworkTask.enabled(in: CoworkTask.toggling(.mac, in: choices)) == [.mac, .explain])
  #expect(CoworkTask.enabled(in: "obsolete") == CoworkTask.allCases)
  #expect(CoworkTask.enabled(in: "trip,trip,reminder") == [.reminder, .trip])
}

@Test func coworkMacActionsRequireAnExplicitDraft() {
  #expect(CoworkTask.mac.prompt == "Use my Mac to ")
  #expect(CoworkTask.allCases.filter { $0.prompt.hasPrefix("Use my Mac") } == [.mac])
  #expect(Set(CoworkTask.allCases.map(\.prompt)).count == CoworkTask.allCases.count)
}
