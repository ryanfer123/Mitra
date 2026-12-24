// Checks that one stuck job can't hold up, or lose, the results of the others.
import Testing

@testable import MitraCore

private func job(_ value: Int, after delay: Duration) -> Task<Int, Never> {
  Task {
    try? await Task.sleep(for: delay)
    return value
  }
}

@Test func aStuckJobIsLeftOutAndTheOthersKeepTheirPlaces() async {
  let stuck = job(1, after: .seconds(60))
  let started = ContinuousClock.now
  let found = await results(of: [stuck, job(2, after: .milliseconds(20)), job(3, after: .zero)], within: .seconds(2))
  #expect(found == [nil, 2, 3])
  #expect(started.duration(to: .now) < .seconds(5))
  stuck.cancel()
}

@Test func itDoesNotWaitLongerThanTheJobsNeed() async {
  let started = ContinuousClock.now
  #expect(await results(of: [job(1, after: .zero), job(2, after: .zero)], within: .seconds(30)) == [1, 2])
  #expect(started.duration(to: .now) < .seconds(5))
}

@Test func noJobsGiveNoResultsAtOnce() async {
  #expect(await results(of: [Task<Int, Never>](), within: .seconds(30)).isEmpty)
}
