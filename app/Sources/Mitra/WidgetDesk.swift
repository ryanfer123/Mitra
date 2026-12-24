// Everything Mitra has on the screen, as one list.
//
// Where it fits: drawings, the video and build cards are three classes, because they work very
// differently inside. To the user they are all just "widgets". This class is the one place that treats
// them the same, so nothing else has to know that there are three kinds.
//
//   DrawingPanel ─┐                ┌─▶ windowNumbers   they may be in the AI's snapshots
//   VideoPanel   ─┼── WidgetDesk ──┼─▶ list(on:)       ids, titles and places, sent with each question
//   WidgetPanel  ─┘                └── change(_:)  ◀── "close that", "make it bigger", by voice
//
// How a voice command gets here: control_widgets (helper) ──▶ app.do ──▶ ActionRunner ──▶ change(_:).
// The answer goes back the same way, so the AI knows if there was nothing to change.

import AppKit
import MitraCore

/// A widget's window that can be sent to a place by voice. It stays there until it closes: the next
/// drawing or video starts at its usual place again, unlike after a drag with the mouse.
@MainActor
protocol VoiceMovable: NSWindow {
  func moveByVoice(to frame: CGRect, on screen: NSScreen)
}

@MainActor
final class WidgetDesk {
  private let drawing: DrawingPanel
  private let video: VideoPanel
  private let live: WidgetPanel

  init(drawing: DrawingPanel, video: VideoPanel, live: WidgetPanel) {
    self.drawing = drawing
    self.video = video
    self.live = live
  }

  /// The windows of every open widget, as macOS numbers them.
  var windowNumbers: [Int] {
    drawing.visibleWindowNumbers + [video, live].filter(\.isVisible).map(\.windowNumber)
  }

  /// Every open widget, with its place on `display` (a screen's frame) if it is there.
  func list(on display: CGRect?) -> [OpenWidget] {
    var all = drawing.openParts.map { ($0.widget, $0.frame) }
    if let open = video.open { all.append((open, video.frame)) }
    all += live.open.map { ($0, live.frame) }  // the cards share one window
    return all.map { widget, frame in
      var placed = widget
      placed.box = display.flatMap { boxOnDisplay(frame, $0) }
      return placed
    }
  }

  // ---- changes by voice ----

  /// Do it, and say in words for the AI what happened. `display` is the screen in its snapshot, which
  /// a point ("put it here") is measured on.
  func change(_ change: WidgetChange, display: NSScreen?) -> ActionResult {
    let open = list(on: nil)
    let chosen = open.filter { widgetMatches($0.id, change.target) }
    guard !chosen.isEmpty else {
      let ids = open.map(\.id).joined(separator: ", ")
      return ActionResult(.notFound, ids.isEmpty ? "Mitra has no widget open." : "Open now: \(ids).")
    }
    switch change.action {
    case .close:
      for widget in chosen { close(widget.id) }
      return ActionResult(.done)
    case .pause, .resume:
      guard chosen.contains(where: { $0.id == "video" }) else {
        return ActionResult(.notFound, "Only the video can be paused, and none was meant.")
      }
      video.control(change.action == .pause ? .pause : .resume)
      return ActionResult(.done)
    case .move: return move(chosen, change, display: display)
    case .resize:
      guard let size = change.size else { return ActionResult(.refused, "No size was given.") }
      return resize(chosen, size)
    }
  }

  private func close(_ id: String) {
    if id == "video" { return video.closeVideo() }
    if let slot = slot(of: id) { return drawing.close(slot: slot) }
    live.close(id)
  }

  private func move(_ chosen: [OpenWidget], _ change: WidgetChange, display: NSScreen?) -> ActionResult {
    let windows = windows(of: chosen)
    let place: WidgetPlace
    let screen: NSScreen?
    if let at = change.at {
      screen = display ?? NSScreen.main
      let mark = ScreenMark(x: at.x, y: at.y, width: 0, height: 0)
      place = .point(screen.map { screenRect(for: mark, in: $0.frame).origin } ?? .zero)
    } else if let spot = change.spot {
      screen = windows.first?.screen ?? NSScreen.main  // the display it is on now
      place = .spot(spot)
    } else {
      return ActionResult(.refused, "No place was given.")
    }
    guard let screen else { return ActionResult(.failed) }
    let frames = placedFrames(windows.map(\.frame.size), at: place, in: screen.visibleFrame)
    for (window, frame) in zip(windows, frames) { window.moveByVoice(to: frame, on: screen) }
    return ActionResult(.done)
  }

  private func resize(_ chosen: [OpenWidget], _ change: SizeChange) -> ActionResult {
    // The build cards share one window, so one step for it, not one for each card.
    var changed = false
    var liveDone = false
    for widget in chosen {
      let size = change.applied(to: widget.size)
      let isCard = widget.id != "video" && slot(of: widget.id) == nil
      if size == widget.size || (isCard && liveDone) { continue }
      changed = true
      if widget.id == "video" {
        video.resize(to: size)
      } else if let slot = slot(of: widget.id) {
        drawing.resize(slot: slot, to: size)
      } else {
        live.resize(to: size)
        liveDone = true
      }
    }
    return ActionResult(.done, changed ? nil : "But nothing changed: it already has that size, or can't go further.")
  }

  /// The windows these widgets are in, each once.
  private func windows(of chosen: [OpenWidget]) -> [any VoiceMovable] {
    var all: [any VoiceMovable] = chosen.compactMap { slot(of: $0.id) }.map { drawing.window(slot: $0) }
    if chosen.contains(where: { $0.id == "video" }) { all.append(video) }
    if chosen.contains(where: { $0.id != "video" && slot(of: $0.id) == nil }) { all.append(live) }
    return all
  }

  /// "drawing:2" is the drawing's second window, slot 1. Nil for the other kinds.
  private func slot(of id: String) -> Int? {
    drawing.openParts.first { $0.widget.id == id }?.slot
  }
}
