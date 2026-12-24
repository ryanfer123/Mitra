// Tests for the rules about places, and for which turn may still get a map.
import MitraCore
import Testing

@Test func distancesOnlyMeanSomethingInASmallArea() {
  #expect(distancesMakeSense(areaKilometres: 0))  // a station
  #expect(distancesMakeSense(areaKilometres: 4))  // a neighbourhood
  #expect(!distancesMakeSense(areaKilometres: 49))  // a city
}

@Test func travelTimesAreWholeMinutesAndNeverZero() {
  #expect(wholeMinutes(5) == 1)
  #expect(wholeMinutes(150) == 3)
  #expect(wholeMinutes(3600) == 60)
}

@Test func aMapIsDrawnOnlyForTheLiveTurn() {
  var m = TurnMachine(makeId: { "t1" })
  let map = TurnEvent.helper(.turnMap(turnId: "t1", number: 9, placeIds: ["a", "b"]))
  #expect(m.handle(map).isEmpty)  // before any question
  _ = m.handle(.hotkey(.start))
  _ = m.handle(.hotkey(.commit))
  #expect(m.handle(map) == [.drawMap(turnId: "t1", number: 9, placeIds: ["a", "b"])])
  #expect(m.handle(.helper(.turnMap(turnId: "old", number: 9, placeIds: ["a"]))).isEmpty)
  _ = m.handle(.escape)
  #expect(m.handle(map).isEmpty)  // stopped
}

@Test func lookingForPlacesDoesNotChangeTheTurn() {
  var m = TurnMachine(makeId: { "t1" })
  _ = m.handle(.hotkey(.start))
  _ = m.handle(.hotkey(.commit))
  #expect(m.handle(.helper(.placesFind(id: "p1", queries: ["café"], near: nil))).isEmpty)
  #expect(m.handle(.helper(.placesCancel(id: "p1"))).isEmpty)
  #expect(m.state == .thinking)
}

@Test func preferNamedSightOverNearbyBusiness() {
  #expect(bestLandmarkIndex(query: "Sensoji Temple", names: ["Cafe", "Sensō-ji"]) == 1)
  #expect(bestLandmarkIndex(query: "Shibuya Crossing", names: ["Crossing View", "Shibuya Crossing"]) == 1)
  #expect(bestLandmarkIndex(query: "Market", names: []) == nil)
}
