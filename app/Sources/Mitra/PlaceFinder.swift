// Finds places, travel times and map pictures with Apple's maps. No key is needed.
//
// Where it fits: AppController passes on what the helper asks for.
//
//   places.find ──▶ find() ──▶ the area (by name, or where the user is) ──▶ places, nearest first
//   turn.map    ──▶ picture() ──▶ a map with numbered pins, as a JPEG for the card on the panel
//
// The helper and the AI never get coordinates. They know a place by its placeId, and this file keeps
// the rest, until Mitra quits. The user's location goes to Apple's maps and nowhere else.

import AppKit
import CoreLocation
import MitraCore
import MapKit

@MainActor
final class PlaceFinder: NSObject {
  private static let mostPlaces = 5  // as many as fit on the panel
  private static let placesWithTimes = 3  // each needs two requests, so only the nearest get them
  private static let longestWalk = 10_000.0  // metres. Nobody wants "3 h 40 min walk"
  private static let remembered = 200

  /// Where a search begins.
  private struct Start {
    var region: MKCoordinateRegion
    /// The middle to measure distances from. Nil in a big area, where they mean nothing.
    var center: CLLocation?
    /// The area's name, or nil when it is where the user is.
    var name: String?
  }

  private struct Known {
    var item: MKMapItem
    var start: CLLocation?
    var startIsUser: Bool
  }

  private var known: [String: Known] = [:]
  private var order: [String] = []  // oldest first
  private var jobs: [String: Task<Void, Never>] = [:]
  private let location = UserLocation()

  // ---- finding places ----

  func find(id: String, queries: [String], near: String?, answer: @escaping (PlacesAnswer) -> Void) {
    jobs[id] = Task { [weak self] in
      guard let self else { return }
      let found = await self.search(queries, near: near)
      self.jobs[id] = nil
      if !Task.isCancelled { answer(found) }
    }
  }

  func cancel(id: String) {
    jobs.removeValue(forKey: id)?.cancel()
  }

  private func search(_ queries: [String], near: String?) async -> PlacesAnswer {
    do {
      let start = try await start(near: near)
      var matched: [Int] = []
      let items: [MKMapItem]
      if queries.count == 1 {
        items = try await matches(for: queries[0], around: start)
      } else {
        // Sights by name. A name Apple doesn't know is left out, and the others still count.
        // Each search puts its result in its own place, so the order stays as asked.
        var best: [MKMapItem?] = Array(repeating: nil, count: queries.count)
        let searches = queries.enumerated().map { index, query in
          Task {
            guard let candidates = try? await self.matches(for: query, around: start) else { return }
            let choice = bestLandmarkIndex(query: query, names: candidates.map { $0.name ?? "" })
            best[index] = choice.map { candidates[$0] }
          }
        }
        for search in searches { await search.value }
        try Task.checkCancellation()
        matched = best.indices.filter { best[$0] != nil }
        items = best.compactMap { $0 }
      }
      guard !items.isEmpty else { return PlacesAnswer(error: .notFound) }

      // All at the same time, so five places take as long as one.
      let places = items.enumerated().map { index, item in
        Task { await self.describe(item, from: start, withTimes: index < Self.placesWithTimes) }
      }
      var found: [FoundPlace] = []
      for (index, job) in places.enumerated() {
        var place = await job.value
        if !matched.isEmpty { place.queryIndex = matched[index] }
        found.append(place)
      }
      return PlacesAnswer(from: start.name, places: found)
    } catch let problem as PlacesProblem {
      return PlacesAnswer(error: problem)
    } catch let error as MKError where error.code == .placemarkNotFound {
      return PlacesAnswer(error: .notFound)
    } catch {
      return PlacesAnswer(error: .failed)
    }
  }

  /// Up to five places. Nearest first in a small area, and otherwise in Apple's order, best match first.
  private func matches(for query: String, around start: Start) async throws -> [MKMapItem] {
    let request = MKLocalSearch.Request()
    request.naturalLanguageQuery = query
    request.region = start.region
    request.resultTypes = [.pointOfInterest, .physicalFeature]  // no streets or cities
    var items = try await MKLocalSearch(request: request).start().mapItems.filter { $0.name != nil }
    if let center = start.center {
      items.sort { $0.location.distance(from: center) < $1.location.distance(from: center) }
    }
    return Array(items.prefix(Self.mostPlaces))
  }

  private func start(near: String?) async throws -> Start {
    guard let near else {
      let here = try await location.now()
      let region = MKCoordinateRegion(center: here.coordinate, latitudinalMeters: 5000, longitudinalMeters: 5000)
      return Start(region: region, center: here)
    }
    let request = MKLocalSearch.Request()
    request.naturalLanguageQuery = near
    let response = try await MKLocalSearch(request: request).start()
    guard let area = response.mapItems.first else { throw PlacesProblem.notFound }
    let kilometres = response.boundingRegion.span.latitudeDelta * 111  // one degree north is 111 km
    let small = distancesMakeSense(areaKilometres: kilometres)
    let region =
      small
      ? MKCoordinateRegion(center: area.location.coordinate, latitudinalMeters: 4000, longitudinalMeters: 4000)
      : response.boundingRegion
    return Start(region: region, center: small ? area.location : nil, name: area.name ?? near)
  }

  private func describe(_ item: MKMapItem, from start: Start, withTimes: Bool) async -> FoundPlace {
    let placeId = remember(Known(item: item, start: start.center, startIsUser: start.name == nil))
    var place = FoundPlace(
      placeId: placeId, title: String((item.name ?? "").prefix(200)),
      address: String((item.address?.shortAddress ?? item.address?.fullAddress ?? "").prefix(300)))
    guard let center = start.center else { return place }
    let metres = item.location.distance(from: center)
    place.metres = metres
    guard withTimes else { return place }
    let walk = metres < Self.longestWalk ? Task { await self.seconds(from: center, to: item, by: .walking) } : nil
    let drive = Task { await self.seconds(from: center, to: item, by: .automobile) }
    place.walkMinutes = await walk?.value.map(wholeMinutes)
    place.carMinutes = await drive.value.map(wholeMinutes)
    return place
  }

  private func directions(from: CLLocation, to item: MKMapItem, by kind: MKDirectionsTransportType) -> MKDirections {
    let request = MKDirections.Request()
    request.source = MKMapItem(location: from, address: nil)
    request.destination = item
    request.transportType = kind
    return MKDirections(request: request)
  }

  /// Nil when there is no way to get there, or Apple doesn't know one.
  private func seconds(from: CLLocation, to item: MKMapItem, by kind: MKDirectionsTransportType) async -> Double? {
    try? await directions(from: from, to: item, by: kind).calculateETA().expectedTravelTime
  }

  private func remember(_ place: Known) -> String {
    let id = UUID().uuidString
    known[id] = place
    order.append(id)
    if order.count > Self.remembered { known[order.removeFirst()] = nil }
    return id
  }

  // ---- drawing a map ----

  private static let pictureSize = NSSize(width: 696, height: 300)  // the card's shape in panel/style.css

  /// A map with one numbered pin per place. With a single place, it also shows the way there.
  func picture(of placeIds: [String], appearance: NSAppearance) async -> Data? {
    let places = placeIds.compactMap { known[$0] }
    guard let first = places.first else { return nil }
    var way: MKPolyline?
    var from: CLLocation?
    if places.count == 1, let start = first.start {
      let walk = first.item.location.distance(from: start) < 2000
      way = try? await directions(from: start, to: first.item, by: walk ? .walking : .automobile)
        .calculate().routes.first?.polyline
      if way != nil { from = start }
    }
    // The user's own spot is a blue dot, as in other maps, when it is close enough to fit in.
    if from == nil, first.startIsUser, let start = first.start,
      places.allSatisfy({ $0.item.location.distance(from: start) < 5000 })
    {
      from = start
    }

    let options = MKMapSnapshotter.Options()
    options.mapRect = Self.area(around: places.map(\.item.location) + (from.map { [$0] } ?? []), way: way)
    options.size = Self.pictureSize
    options.appearance = appearance
    // A quiet map without other shops, so our pins stand out.
    let style = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .muted)
    style.pointOfInterestFilter = .excludingAll
    options.preferredConfiguration = style
    guard let map = try? await MKMapSnapshotter(options: options).start() else { return nil }
    return draw(map, places: places, way: way, from: from)
  }

  /// The part of the world to show: all points with room around them, and never closer than a few streets.
  private static func area(around points: [CLLocation], way: MKPolyline?) -> MKMapRect {
    var rect = way?.boundingMapRect ?? .null
    for point in points {
      rect = rect.union(MKMapRect(origin: MKMapPoint(point.coordinate), size: MKMapSize(width: 0, height: 0)))
    }
    let metre = MKMapPointsPerMeterAtLatitude(points[0].coordinate.latitude)
    let width = max(rect.width * 1.4, 900 * metre)
    // More room above than below, because pins stand on top of their point.
    let height = max(rect.height * 1.6, 450 * metre)
    return MKMapRect(x: rect.midX - width / 2, y: rect.midY - height * 0.54, width: width, height: height)
  }

  private func draw(_ map: MKMapSnapshotter.Snapshot, places: [Known], way: MKPolyline?, from: CLLocation?) -> Data? {
    let size = Self.pictureSize
    // Twice as many pixels as points, so it is sharp on a Retina display.
    guard
      let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: Int(size.width) * 2, pixelsHigh: Int(size.height) * 2, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0,
        bitsPerPixel: 0)
    else { return nil }
    bitmap.size = size
    guard let context = NSGraphicsContext(bitmapImageRep: bitmap) else { return nil }
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = context
    map.image.draw(in: NSRect(origin: .zero, size: size))

    if let way {
      let path = NSBezierPath()
      let points = way.points()
      for i in 0..<way.pointCount {
        let point = map.point(for: points[i].coordinate)
        if i == 0 { path.move(to: point) } else { path.line(to: point) }
      }
      path.lineCapStyle = .round
      path.lineJoinStyle = .round
      for (width, color) in [(8.0, NSColor.white), (5.0, NSColor.systemBlue)] {
        path.lineWidth = width
        color.setStroke()
        path.stroke()
      }
    }
    if let from { dot(at: map.point(for: from.coordinate)) }

    // Pins first, then names, and only names that fit without covering anything.
    let pins = places.map { map.point(for: $0.item.location.coordinate) }
    var taken = pins.map(Self.pinFrame)
    for (index, point) in pins.enumerated().reversed() { pin(at: point, text: "\(index + 1)") }
    for (index, point) in pins.enumerated() {
      name(places[index].item.name ?? "", beside: point, taken: &taken)
    }
    return bitmap.representation(using: .jpeg, properties: [.compressionFactor: 0.85])
  }

  /// The blue dot for where the way begins.
  private func dot(at point: NSPoint) {
    for (radius, color) in [(8.0, NSColor.white), (6.0, NSColor.systemBlue)] {
      color.setFill()
      NSBezierPath(ovalIn: NSRect(x: point.x - radius, y: point.y - radius, width: 2 * radius, height: 2 * radius)).fill()
    }
  }

  /// The round head of a pin that stands on `point`.
  private static func pinFrame(_ point: NSPoint) -> NSRect {
    NSRect(x: point.x - 13, y: point.y + 6, width: 26, height: 26)
  }

  private func pin(at point: NSPoint, text: String) {
    let head = Self.pinFrame(point)
    let shape = NSBezierPath(ovalIn: head)
    let tip = NSBezierPath()
    tip.move(to: point)
    tip.line(to: NSPoint(x: head.minX + 5, y: head.minY + 6))
    tip.line(to: NSPoint(x: head.maxX - 5, y: head.minY + 6))
    tip.close()
    // Both white edges first, then both red shapes, so no edge runs through the middle of the pin.
    NSColor.white.setStroke()
    for part in [shape, tip] {
      part.lineWidth = 3
      part.stroke()
    }
    NSColor.systemRed.setFill()
    for part in [shape, tip] { part.fill() }
    let label = NSAttributedString(
      string: text, attributes: [.font: NSFont.systemFont(ofSize: 14, weight: .bold), .foregroundColor: NSColor.white])
    let size = label.size()
    label.draw(at: NSPoint(x: head.midX - size.width / 2, y: head.midY - size.height / 2))
  }

  private func name(_ text: String, beside point: NSPoint, taken: inout [NSRect]) {
    let short = text.count > 28 ? text.prefix(27) + "…" : text
    let label = NSAttributedString(
      string: short, attributes: [.font: NSFont.systemFont(ofSize: 12, weight: .semibold), .foregroundColor: NSColor.black])
    let size = label.size()
    let head = Self.pinFrame(point)
    let picture = NSRect(origin: .zero, size: Self.pictureSize).insetBy(dx: 4, dy: 4)
    // To the right of the pin, or to the left, or not at all.
    for x in [head.maxX + 5, head.minX - size.width - 17] {
      let box = NSRect(x: x, y: head.midY - size.height / 2 - 2, width: size.width + 12, height: size.height + 4)
      guard picture.contains(box), !taken.contains(where: { $0.intersects(box) }) else { continue }
      NSColor.white.withAlphaComponent(0.92).setFill()
      NSBezierPath(roundedRect: box, xRadius: 6, yRadius: 6).fill()
      label.draw(at: NSPoint(x: box.minX + 6, y: box.minY + 2))
      taken.append(box)
      return
    }
  }
}

/// Where the Mac is, asked for only when a question needs it.
@MainActor
private final class UserLocation: NSObject, @MainActor CLLocationManagerDelegate {
  private let manager = CLLocationManager()
  private var waiting: [CheckedContinuation<CLLocation, any Error>] = []
  /// The app that was in front before the Location prompt brought Mitra forward.
  private var returnTo: NSRunningApplication?

  override init() {
    super.init()
    manager.delegate = self
    manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
  }

  func now() async throws -> CLLocation {
    switch manager.authorizationStatus {
    case .notDetermined:
      // Bring Mitra forward so macOS shows the Location Services prompt above other apps, and
      // give the front back to the user's app once they have answered, so their typing goes there.
      returnTo = NSWorkspace.shared.frontmostApplication
      NSApp.activate(ignoringOtherApps: true)
      // Don't wait for the user's click: the voice tells them what to do.
      manager.requestWhenInUseAuthorization()
      throw PlacesProblem.asking
    case .denied, .restricted: throw PlacesProblem.notAllowed
    default: break
    }
    if let last = manager.location, last.timestamp.timeIntervalSinceNow > -120 { return last }
    return try await withCheckedThrowingContinuation {
      waiting.append($0)
      if waiting.count == 1 { manager.requestLocation() }
    }
  }

  private func finish(_ result: Result<CLLocation, any Error>) {
    for continuation in waiting { continuation.resume(with: result) }
    waiting = []
  }

  func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
    if let newest = locations.last { finish(.success(newest)) }
  }

  func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
    guard manager.authorizationStatus != .notDetermined, let app = returnTo else { return }
    returnTo = nil
    if app.processIdentifier != ProcessInfo.processInfo.processIdentifier { app.activate() }
  }

  func locationManager(_ manager: CLLocationManager, didFailWithError error: any Error) {
    finish(.failure((error as? CLError)?.code == .denied ? PlacesProblem.notAllowed : PlacesProblem.failed))
  }
}
