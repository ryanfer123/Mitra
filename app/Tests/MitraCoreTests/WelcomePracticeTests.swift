import Testing
@testable import MitraCore

@MainActor
struct WelcomePracticeTests {
  @Test func firstRunStartsAtShortcut() {
    let tour = WelcomePractice()
    #expect(tour.step == .open)
    #expect(!tour.holding && !tour.quickTap)
    #expect(tour.activity == .lesson && tour.topic == "Saturn" && !tour.hindi)
  }

  @Test func chordWithoutActivationCannotSkipFirstStep() {
    let tour = WelcomePractice()
    tour.practice(.start)
    tour.practice(.commit)
    #expect(!tour.holding && tour.step == .open)
  }

  @Test func physicalHoldAdvancesOnlyOnRelease() throws {
    let tour = WelcomePractice()
    var keys = HotkeyTracker()
    tour.next()
    let start = keys.modifiersChanged([.control, .option], at: 0)
    tour.practice(try #require(start))
    #expect(tour.holding && tour.step == .talk)
    let stop = keys.modifiersChanged([], at: 1)
    tour.practice(try #require(stop))
    #expect(tour.step == .tasks && !tour.holding)
  }

  @Test func quickTapCanBeRetried() throws {
    let tour = WelcomePractice()
    var keys = HotkeyTracker()
    tour.next()
    let start = keys.modifiersChanged([.control, .option], at: 0)
    tour.practice(try #require(start))
    let stop = keys.modifiersChanged([], at: 0.05)
    tour.practice(try #require(stop))
    #expect(tour.quickTap && !tour.holding && tour.step == .talk)
    tour.practice(.start)
    #expect(!tour.quickTap && tour.holding)
    tour.practice(.commit)
    #expect(tour.step == .tasks)
  }

  @Test func releaseAfterBackDoesNotAdvance() {
    let tour = WelcomePractice()
    tour.next()
    tour.practice(.start)
    tour.back()
    tour.next()
    tour.practice(.commit)
    #expect(tour.step == .talk && !tour.holding)
  }

  @Test func continueWorksWithoutShortcuts() {
    let tour = WelcomePractice()
    tour.next()
    tour.next()
    tour.next()
    #expect(tour.step == .tasks)
  }

  @Test(arguments: WelcomePractice.Activity.allCases)
  func backPreservesSelection(activity: WelcomePractice.Activity) {
    let tour = WelcomePractice()
    tour.next()
    tour.next()
    tour.activity = activity
    tour.topic = "Water cycle"
    tour.hindi = true
    tour.back()
    tour.next()
    #expect(tour.activity == activity && tour.topic == "Water cycle" && tour.hindi)
  }
}
