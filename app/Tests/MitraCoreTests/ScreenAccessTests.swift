import Testing
import MitraCore

@Suite struct ScreenAccessTests {
  @Test func noImplicitConsentAcrossLaunches() {
    let fresh = ScreenAccess()
    #expect(!fresh.local && !fresh.passive)
    var state = fresh
    state.record(.allowed,preflight:false)
    state.refresh(false)
    #expect(state.local && !state.passive)
    state.refresh(true)
    #expect(state.local && state.passive)
    state.refresh(false)
    #expect(!state.local && !state.passive)
  }

  @Test func staleEnabledSwitchDoesNotTriggerRepeatedAttempts() {
    var state = ScreenAccess()
    state.record(.denied,preflight:true)
    state.refresh(true)
    state.record(.unavailable,preflight:true)
    #expect(state.check == .denied)
    #expect(!state.local && !state.passive)
    state.record(.allowed,preflight:true)
    #expect(state.local && state.passive)
  }

  @Test func grantAfterDenialIsDetected() {
    var state = ScreenAccess()
    state.record(.denied,preflight:false)
    state.refresh(true)
    #expect(state.check == nil)
    #expect(state.local && state.passive)
  }
}
