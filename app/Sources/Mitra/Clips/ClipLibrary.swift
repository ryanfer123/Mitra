// Every 3D answer that can be exported, and the work of exporting it.
//
//   the answer is over ──▶ keep(take, voice) ──▶ saved, and a thumbnail is made
//   the home opens     ──▶ homeOpened()      ──▶ a tap on the trackpad if there is a new 3D answer, and
//                                                its clip is made at once, so it is ready when wanted
//   the user clicks ⤓  ──▶ export(id)        ──▶ made if it isn't yet, then copied to Downloads
//
// Clips are made one at a time. A clip that is only being prepared waits while Mitra is busy with the
// user; one the user asked for doesn't. Where it fits: AppController owns it, Home/HomeView.swift shows it.

import AVFoundation
import AppKit
import MitraCore
import Observation

/// One 3D answer in the list.
@MainActor @Observable
final class ClipItem: Identifiable {
  let id: String
  var thumbnail: NSImage?
  var title = ""
  var seconds = 0.0
  /// From 0 to 1 while the clip is being made.
  var progress: Double?
  /// The finished clip, and its first picture.
  var file: URL?
  var poster: NSImage?
  /// The user asked for the file, so it goes to Downloads as soon as it is finished.
  var isWanted = false
  /// Where it was saved. "Show in Finder" until the home closes.
  var saved: URL?
  var failed = false

  init(id: String, thumbnail: NSImage? = nil) {
    self.id = id
    self.thumbnail = thumbnail
  }

  var length: String {
    let whole = max(1, Int(seconds.rounded()))
    return "\(whole / 60):\(String(format: "%02d", whole % 60))"
  }
}

@MainActor @Observable
final class ClipLibrary {
  private(set) var items: [String: ClipItem] = [:]

  /// Mitra is listening, thinking or speaking, so work nobody waits for should hold still.
  @ObservationIgnored var isBusy: () -> Bool = { false }

  @ObservationIgnored private let store: TakeStore
  @ObservationIgnored private let studio: ClipStudio
  /// Finished clips, until Mitra starts again.
  @ObservationIgnored private let made: URL
  /// The newest 3D answer, until the user opens the home for the first time after it.
  @ObservationIgnored private var fresh: String?
  @ObservationIgnored private var work: Task<Void, Never>?
  @ObservationIgnored private var waiting = 0
  /// The clips in `made`, oldest first.
  @ObservationIgnored private var order: [String] = []
  private static let mostMade = 12
  static let thumbnailSize = (width: 348, height: 264)

  init(store: TakeStore = TakeStore(), studio: ClipStudio = ClipStudio(), made: URL? = nil) {
    self.store = store
    self.studio = studio
    self.made = made ?? FileManager.default.temporaryDirectory.appending(path: "Mitra clips", directoryHint: .isDirectory)
  }

  /// At launch: the 3D answers of earlier days, with their thumbnails.
  func start() {
    try? FileManager.default.removeItem(at: made)
    for id in store.ids() { items[id] = ClipItem(id: id, thumbnail: NSImage(contentsOf: store.thumbnail(of: id))) }
  }

  /// Only for the snapshot pictures (Snapshots.swift).
  func showForSnapshot(_ shown: [ClipItem]) {
    items = Dictionary(uniqueKeysWithValues: shown.map { ($0.id, $0) })
  }

  /// A 3D answer is over: keep it, and make its little picture.
  func keep(_ take: Take, voice: Data) {
    guard (try? store.save(take)) != nil else { return }
    let item = ClipItem(id: take.id)
    items[take.id] = item
    fresh = take.id
    inLine { [self] in
      let file = store.voice(of: take.id)
      // Packing the sound takes a moment, so it happens beside the main thread.
      guard await Task.detached(operation: { (try? VoiceFile.write(voice, to: file)) != nil }).value else {
        store.remove(take.id)
        items[take.id] = nil
        return
      }
      for old in store.prune() { items[old] = nil }
      await makeThumbnail(item)
    }
  }

  /// The user looks at the home. The first look after a new 3D answer is felt on the trackpad.
  func homeOpened() {
    for item in items.values.filter({ $0.thumbnail == nil && $0.id != fresh }).prefix(3) {
      inLine { [self] in await makeThumbnail(item) }
    }
    guard let id = fresh, let item = items[id] else { return }
    fresh = nil
    NSHapticFeedbackManager.defaultPerformer.perform(.generic, performanceTime: .now)
    prepare(item)
  }

  func homeClosed() {
    for item in items.values {
      if item.saved != nil { item.saved = nil }
      if item.failed { item.failed = false }
    }
  }

  /// Make the clip if it isn't there yet.
  func prepare(_ item: ClipItem) {
    guard item.file == nil, item.progress == nil else { return }
    item.failed = false
    item.progress = 0
    inLine { [self] in await make(item) }
  }

  /// Save the clip in Downloads, once it is made.
  func export(_ item: ClipItem) {
    guard let file = item.file else {
      item.isWanted = true
      return prepare(item)
    }
    item.isWanted = false
    do {
      let target = freeURL(file.lastPathComponent, in: FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0])
      try FileManager.default.copyItem(at: file, to: target)
      item.saved = target
    } catch {
      item.failed = true
    }
  }

  /// Put the clip itself on the clipboard, ready to paste into a post or a message.
  func copy(_ item: ClipItem) {
    guard let file = item.file else { return }
    NSPasteboard.general.clearContents()
    NSPasteboard.general.writeObjects([file as NSURL])
  }

  func reveal(_ item: ClipItem) {
    if let saved = item.saved { NSWorkspace.shared.activateFileViewerSelecting([saved]) }
  }

  /// Clear in the home: every take, thumbnail and clip goes.
  func clear() {
    items = [:]
    order = []
    fresh = nil
    store.clear()
    try? FileManager.default.removeItem(at: made)
  }

  // ---- the work ----

  /// One job after another. When none is left, the hidden page is closed.
  private func inLine(_ job: @escaping @MainActor () async -> Void) {
    let before = work
    waiting += 1
    work = Task { [self] in
      await before?.value
      await job()
      waiting -= 1
      if waiting == 0 { studio.close() }
    }
  }

  private func makeThumbnail(_ item: ClipItem) async {
    guard let take = store.take(item.id) else { return }
    let size = Self.thumbnailSize
    guard let jpeg = try? await studio.thumbnail(of: take, width: size.width, height: size.height), items[item.id] != nil else { return }
    try? jpeg.write(to: store.thumbnail(of: item.id), options: .atomic)
    item.thumbnail = NSImage(data: jpeg)
  }

  /// If making a clip goes wrong, a second try with a fresh page usually works. Only then is it a failure.
  private func make(_ item: ClipItem) async {
    defer { item.progress = nil }
    for _ in 0..<2 {
      if await tryToMake(item) || items[item.id] == nil { return }
      studio.close()
      item.progress = 0
    }
    item.isWanted = false
    item.failed = true
  }

  /// True when it is made, or no longer wanted.
  private func tryToMake(_ item: ClipItem) async -> Bool {
    do {
      guard let take = store.take(item.id) else { throw ClipStudio.Broken() }
      let sound = store.voice(of: item.id)
      let plan = try await studio.load(take)
      let track = try await Task.detached {
        VoiceFile.soundtrack(voice: try VoiceFile.read(sound), lines: take.lines, plan: plan)
      }.value
      let folder = made.appending(path: item.id, directoryHint: .isDirectory)
      try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
      let url = folder.appending(path: clipFileName(plan.title))
      let file = try ClipFile(url: url, plan: plan, track: track)
      item.title = plan.title
      item.seconds = plan.seconds
      var done = false
      while !done {
        while !item.isWanted, isBusy() { try await Task.sleep(for: .milliseconds(250)) }
        // Cleared while it was being made.
        guard items[item.id] != nil else {
          file.cancel()
          return true
        }
        let batch = try await studio.next()
        try await file.add(batch)
        item.progress = batch.progress
        done = batch.done
      }
      try await file.finish()
      item.poster = await Self.firstPicture(of: url)
      item.file = url
      forgetOldest(adding: item.id)
      if item.isWanted { export(item) }
      return true
    } catch {
      return false
    }
  }

  private func forgetOldest(adding id: String) {
    order.append(id)
    while order.count > Self.mostMade {
      let old = order.removeFirst()
      items[old]?.file = nil
      try? FileManager.default.removeItem(at: made.appending(path: old))
    }
  }

  static func firstPicture(of url: URL) async -> NSImage? {
    let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
    generator.appliesPreferredTrackTransform = true
    guard let image = try? await generator.image(at: .zero).image else { return nil }
    return NSImage(cgImage: image, size: .zero)
  }
}
