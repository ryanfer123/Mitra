// Live widgets: small cards under the menu bar that keep updating while the user does other things,
// such as a GitHub build. The helper sends widget.update with the same id to change a card, and the
// app sends widget.closed when the user closes one.
//
// Where it fits: Messages.swift reads widget.update into a LiveWidget. LiveWidgetList keeps the cards
// in order and says when one has just finished, so the notch can tell the user. WidgetPanel shows them.

import Foundation

public enum LiveState: String, Codable, Equatable, Sendable {
  case waiting, running, passed, failed, stopped

  /// A build that is over, one way or another.
  public var isFinished: Bool { self == .passed || self == .failed || self == .stopped }
}

public struct LiveRow: Codable, Equatable, Sendable {
  public var label: String
  public var state: LiveState
  public var detail: String?

  public init(label: String, state: LiveState, detail: String? = nil) {
    self.label = label
    self.state = state
    self.detail = detail
  }
}

public struct LiveWidget: Codable, Equatable, Sendable, Identifiable {
  public var id: String
  public var title: String
  public var subtitle: String?
  public var state: LiveState
  public var rows: [LiveRow]
  public var url: String?
  public var startedAt: String?
  public var finishedAt: String?
  public var updatedAt: String

  public init(
    id: String, title: String, subtitle: String? = nil, state: LiveState, rows: [LiveRow] = [], url: String? = nil,
    startedAt: String? = nil, finishedAt: String? = nil, updatedAt: String
  ) {
    self.id = id
    self.title = title
    self.subtitle = subtitle
    self.state = state
    self.rows = rows
    self.url = url
    self.startedAt = startedAt
    self.finishedAt = finishedAt
    self.updatedAt = updatedAt
  }

  /// Only a plain https link to GitHub may be opened from a card.
  public var link: URL? {
    guard let url, let link = URL(string: url), link.scheme == "https", link.host() == "github.com" else { return nil }
    return link
  }

  /// How long the build has run, or ran: "2m 14s". Nil when the start is unknown.
  public func elapsed(now: Date) -> String? {
    let parse = ISO8601DateFormatter()
    guard let start = startedAt.flatMap(parse.date(from:)) else { return nil }
    let end = finishedAt.flatMap(parse.date(from:)) ?? now
    let seconds = max(0, Int(end.timeIntervalSince(start)))
    if seconds < 60 { return "\(seconds)s" }
    if seconds < 3600 { return "\(seconds / 60)m \(String(format: "%02d", seconds % 60))s" }
    return "\(seconds / 3600)h \(String(format: "%02d", (seconds % 3600) / 60))m"
  }
}

/// The cards on screen: at most three, newest first.
public struct LiveWidgetList: Equatable, Sendable {
  public static let most = 3
  public private(set) var widgets: [LiveWidget] = []

  public init() {}

  /// Add or change a card. Returns true when this update finished it, so the notch can say so once.
  @discardableResult
  public mutating func update(_ widget: LiveWidget) -> Bool {
    if let index = widgets.firstIndex(where: { $0.id == widget.id }) {
      let wasFinished = widgets[index].state.isFinished
      widgets[index] = widget
      return widget.state.isFinished && !wasFinished
    }
    widgets.insert(widget, at: 0)
    if widgets.count > Self.most { widgets.removeLast(widgets.count - Self.most) }
    return false
  }

  /// The user closed it. Returns false if there was no such card.
  @discardableResult
  public mutating func close(_ id: String) -> Bool {
    let before = widgets.count
    widgets.removeAll { $0.id == id }
    return widgets.count != before
  }
}
