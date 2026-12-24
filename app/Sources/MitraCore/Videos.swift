// The rules for playing a video: which IDs are allowed, and when it plays or pauses.
//
// Where it fits: "play …" arrives as a message from the helper, and a click on a video card arrives as a
// link. Both end in VideoPanel, the window with YouTube's player. The window asks VideoRules what to do,
// so the rules can be tested without a window or the internet.
//
//   Mitra listens, thinks or speaks ──▶ the video pauses
//   Mitra is quiet again            ──▶ it carries on, unless the user had paused it

import Foundation

/// The 11 characters that name a YouTube video. Anything else is refused, so it is always safe to put
/// in the player's page.
public struct VideoID: Codable, Equatable, Sendable {
  public let text: String

  public init?(_ text: String) {
    guard text.wholeMatch(of: /[A-Za-z0-9_\-]{11}/) != nil else { return nil }
    self.text = text
  }

  /// The video a card leads to, or nil if its link is not exactly a YouTube video.
  public init?(link: URL) {
    guard link.scheme?.lowercased() == "https", let host = link.host(),
      ["www.youtube.com", "youtube.com", "m.youtube.com"].contains(host), link.path() == "/watch",
      let items = URLComponents(url: link, resolvingAgainstBaseURL: false)?.queryItems,
      let id = items.first(where: { $0.name == "v" })?.value
    else { return nil }
    self.init(id)
  }

  public init(from decoder: any Decoder) throws {
    let box = try decoder.singleValueContainer()
    guard let id = VideoID(try box.decode(String.self)) else {
      throw DecodingError.dataCorruptedError(in: box, debugDescription: "not a video ID")
    }
    self = id
  }

  public func encode(to encoder: any Encoder) throws {
    var box = encoder.singleValueContainer()
    try box.encode(text)
  }

  /// The video's page on YouTube, for videos that may not be played anywhere else.
  public var page: URL { URL(string: "https://www.youtube.com/watch?v=\(text)")! }
}

/// What the user can ask of an open video by voice. Closing it is closed(), as for the ✕.
public enum VideoAction: Sendable {
  case pause, resume
}

/// Decides whether the open video should be playing right now.
public struct VideoRules: Equatable, Sendable {
  /// Mitra is listening, thinking or speaking, so the video must be quiet.
  private var mitraIsBusy = false
  /// What the user wants. It stays true while the video is only paused for Mitra.
  private var userWantsIt = false

  public init() {}

  public var shouldPlay: Bool { userWantsIt && !mitraIsBusy }

  /// Playing as far as the user is concerned. The AI is asked while Mitra is busy, when every video is
  /// held for a moment. Telling it "paused" then would make a playing video look like a paused one.
  public var isPlayingForUser: Bool { userWantsIt }

  /// A new video was opened. It starts by itself, as soon as Mitra is quiet.
  public mutating func opened() { userWantsIt = true }
  public mutating func closed() { userWantsIt = false }
  public mutating func mitra(isBusy: Bool) { mitraIsBusy = isBusy }

  public mutating func asked(for action: VideoAction) {
    switch action {
    case .pause: userWantsIt = false
    case .resume: userWantsIt = true
    }
  }

  /// The player started or stopped. While Mitra is busy a pause is our own doing, so it says nothing
  /// about what the user wants. At any other time, the user pressed the button or the video ended.
  public mutating func playerChanged(isPlaying: Bool) {
    if !mitraIsBusy { userWantsIt = isPlaying }
  }
}

/// What to do when YouTube says that a video can't play here.
public enum VideoProblem: Equatable, Sendable {
  /// Its owner only allows it on YouTube itself.
  case onlyOnYouTube
  case cannotPlay

  public init(code: Int) {
    self = [101, 150, 153].contains(code) ? .onlyOnYouTube : .cannotPlay
  }
}
