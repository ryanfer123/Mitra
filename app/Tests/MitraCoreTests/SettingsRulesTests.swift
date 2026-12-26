// Checks the rules behind the Settings window.
import Testing

@testable import MitraCore

@Test func everyServiceHasItsOwnPlaceInTheKeys() {
  var keys = ApiKeys()
  for service in KeyService.allCases { keys[service] = "key-\(service.rawValue)" }
  #expect(
    keys == ApiKeys(
      sarvam: "key-sarvam", fish: "key-fish", openai: "key-openai", anthropic: "key-anthropic", brave: "key-brave"))
  for service in KeyService.allCases { #expect(keys[service] == "key-\(service.rawValue)") }
  keys[.brave] = nil
  #expect(keys.brave == nil && keys.fish != nil)
}

@Test func aPastedKeyLosesWhatCameAlong() {
  #expect(cleanKey("  sk-abc123\n") == "sk-abc123")
  #expect(cleanKey("\"sk-abc123\"") == "sk-abc123")
  #expect(cleanKey(" \n ") == nil)
  #expect(cleanKey("") == nil)
}

@Test func aPasteIsToldFromTyping() {
  #expect(looksPasted(from: "", to: "sk-1234567890abcdef"))
  #expect(!looksPasted(from: "sk-1234567890abcde", to: "sk-1234567890abcdef"))
  #expect(!looksPasted(from: "sk-1234567890abcdef", to: ""))
  // Over a key that was refused, even one just as long.
  #expect(looksPasted(from: "sk-bad-1234567890abcdef", to: "sk-new-0987654321fedcba"))
  // One character changed in the middle, or taken out, is typing.
  #expect(!looksPasted(from: "sk-1234567890abcdef-xyz", to: "sk-1234567x90abcdef-xyz"))
  #expect(!looksPasted(from: "aaaaaaaaaaaaaaaaaaaa", to: "aaaaaaaaaaaaaaaaaaa"))
}

@Test func theNextStepIsTheFirstThingInTheWay() {
  func next(_ keys: [KeyService: KeyResult], model: KeyService = .openai, mic: Bool = true, access: Bool = true) -> SetupStep {
    SetupStep.next(modelService: model, keys: keys, microphone: mic, accessibility: access)
  }
  #expect(next([.sarvam: .missing, .openai: .missing], mic: false, access: false) == .addKey(.sarvam))
  #expect(next([.sarvam: .works, .openai: .missing]) == .addKey(.openai))
  #expect(next([.sarvam: .works, .openai: .refused]) == .fixKey(.openai))
  #expect(next([.sarvam: .works, .openai: .works], mic: false, access: false) == .allowMicrophone)
  #expect(next([.sarvam: .works, .openai: .works], access: false) == .allowAccessibility)
  #expect(next([.sarvam: .works, .openai: .works]) == .ready)
}

@Test func onlyTheChosenModelsKeyIsAskedFor() {
  let keys: [KeyService: KeyResult] = [.sarvam: .works, .openai: .missing, .anthropic: .works, .brave: .missing, .fish: .refused]
  #expect(SetupStep.next(modelService: .anthropic, keys: keys, microphone: true, accessibility: true) == .ready)
  #expect(SetupStep.next(modelService: .openai, keys: keys, microphone: true, accessibility: true) == .addKey(.openai))
}

@Test func aKeyThatCouldNotBeCheckedDoesNotStandInTheWay() {
  let offline: [KeyService: KeyResult] = [.sarvam: .unsure, .openai: .unsure]
  #expect(SetupStep.next(modelService: .openai, keys: offline, microphone: true, accessibility: true) == .ready)
  #expect(SetupStep.next(modelService: .openai, keys: [:], microphone: true, accessibility: true) == .ready)
}

@Test func importOnlyExplicitSarvamAssignments() {
  #expect(sarvamValue(in:"UNRELATED=value\nSARVAM_API_KEY='example' # note") == "example")
  #expect(sarvamValue(in:"export SARVAM_API_KEY = example\r\n") == "example")
  #expect(sarvamValue(in:"SARVAM_API_KEY=\"example\"") == "example")
  for bad in ["SARVAM_API_KEY=", "OTHER_SARVAM_API_KEY=example", "# SARVAM_API_KEY=example",
              "SARVAM_API_KEY=$OTHER", "SARVAM_API_KEY='unterminated", "SARVAM_API_KEY=$(command)",
              "SARVAM_API_KEY=a\nSARVAM_API_KEY=b"] {
    #expect(sarvamValue(in: bad) == nil)
  }
}

@Test func spokenCoworkVariantsRequireAnExplicitCommand() {
  for prefix in ["Cowork,", "Co-work:", "Co work.", "Cowork mode,", "Control my Mac.", "Please use my Mac to"] {
    #expect(DesktopRequest(prefix + " open Clock") == .operate("open Clock"))
  }
  for phrase in ["Cowork", "Coworking in Mumbai", "What can Cowork do?", "Don't use my Mac to open Clock"] {
    #expect(DesktopRequest(phrase) == nil)
  }
}
