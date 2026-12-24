// How a 3D answer looks in the home's list.
//
//   closed   14:05  How does a rocket engine work?          ┌──────┐
//                   ● It burns fuel in a chamber …          │  3D  │ (⤓)
//                                                           └──────┘
//   open     the words, and under them the clip itself, playing:
//            ┌───────────┐  Rocket engine
//            │           │  0:24 · with voice and captions
//            │   clip    │  [⤓ Download] [Copy] [Share]
//            └───────────┘  Or drag it straight into a post.
//
// A click on ⤓ saves the clip in Downloads. The clip can also be dragged out of the picture.

import AVFoundation
import MitraCore
import SwiftUI

private let done = Color(red: 0.36, green: 0.86, blue: 0.5)

extension EnvironmentValues {
  /// For the snapshot pictures: nothing plays, because ImageRenderer can't draw a video.
  @Entry var isStill = false
}

/// The thumbnail and the download button at the end of a closed row.
struct ClipChip: View {
  let item: ClipItem
  let library: ClipLibrary
  /// The pointer is on the row.
  let isPointedAt: Bool
  let open: () -> Void

  var body: some View {
    HStack(spacing: 9) {
      Button(action: open) { ClipThumbnail(item: item, isPointedAt: isPointedAt) }
        .buttonStyle(.plain)
        .help("Watch it")
        .accessibilityLabel("Watch the 3D clip")
      DownloadButton(item: item, library: library, isPointedAt: isPointedAt)
    }
  }
}

private struct ClipThumbnail: View {
  let item: ClipItem
  let isPointedAt: Bool
  static let size = CGSize(width: 58, height: 44)

  var body: some View {
    let shape = RoundedRectangle(cornerRadius: 11, style: .continuous)
    ZStack {
      if let picture = item.thumbnail {
        Image(nsImage: picture).resizable().interpolation(.high).scaledToFill().transition(.opacity)
      } else {
        LinearGradient(colors: [.white.opacity(0.13), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom)
        Image(systemName: "cube.transparent").font(.system(size: 15)).foregroundStyle(.white.opacity(0.4))
      }
      Image(systemName: "play.fill").font(.system(size: 10)).foregroundStyle(.white)
        .frame(width: 22, height: 22).background(.black.opacity(0.45), in: Circle())
        .opacity(isPointedAt ? 1 : 0).scaleEffect(isPointedAt ? 1 : 0.7)
    }
    .frame(width: Self.size.width, height: Self.size.height)
    .clipShape(shape)
    .overlay(shape.strokeBorder(.white.opacity(isPointedAt ? 0.3 : 0.14), lineWidth: 1))
    .animation(.spring(response: 0.3, dampingFraction: 0.75), value: isPointedAt)
    .animation(.easeOut(duration: 0.25), value: item.thumbnail == nil)
    .contentShape(shape)
  }
}

/// ⤓, then a ring that fills, then a green tick that shows the file in Finder.
private struct DownloadButton: View {
  let item: ClipItem
  let library: ClipLibrary
  let isPointedAt: Bool
  @State private var hovering = false

  var body: some View {
    Button {
      if item.saved != nil { library.reveal(item) } else { library.export(item) }
    } label: {
      ZStack {
        Circle().fill(.white.opacity(hovering ? 0.2 : isPointedAt ? 0.12 : 0.07))
        if item.saved != nil {
          Image(systemName: hovering ? "folder.fill" : "checkmark").font(.system(size: 11, weight: .bold))
            .foregroundStyle(hovering ? .white : done)
        } else if item.isWanted {
          ProgressRing(progress: item.progress ?? 0, width: 2.2).padding(2)
          Image(systemName: "arrow.down").font(.system(size: 9.5, weight: .bold)).foregroundStyle(.white.opacity(0.85))
        } else {
          Image(systemName: item.failed ? "arrow.clockwise" : "arrow.down.to.line").font(.system(size: 11, weight: .semibold))
            .foregroundStyle(.white.opacity(hovering || isPointedAt ? 1 : 0.6))
        }
      }
      .frame(width: 28, height: 28)
      .contentShape(Circle())
    }
    .buttonStyle(.plain)
    .onHover { hovering = $0 }
    .help(help)
    .accessibilityLabel(help)
    .animation(.easeOut(duration: 0.18), value: item.saved)
    .animation(.easeOut(duration: 0.18), value: item.isWanted)
  }

  private var help: String {
    if item.saved != nil { return "Show in Finder" }
    if item.isWanted { return "Making the clip" }
    return item.failed ? "Try again" : "Download the clip"
  }
}

/// A thin circle that fills clockwise.
private struct ProgressRing: View {
  let progress: Double
  let width: CGFloat

  var body: some View {
    ZStack {
      Circle().stroke(.white.opacity(0.18), lineWidth: width)
      Circle().trim(from: 0, to: max(0.03, progress))
        .stroke(MitraMark.orange, style: StrokeStyle(lineWidth: width, lineCap: .round))
        .rotationEffect(.degrees(-90))
        .animation(.linear(duration: 0.25), value: progress)
    }
  }
}

/// The clip in an open row, with what can be done with it.
struct ClipCard: View {
  let item: ClipItem
  let library: ClipLibrary
  @Environment(\.isStill) private var isStill
  @State private var isMuted = true
  @State private var hasCopied = false
  private static let side: CGFloat = 208

  var body: some View {
    HStack(alignment: .center, spacing: 16) {
      picture
      VStack(alignment: .leading, spacing: 0) {
        Text(item.title.isEmpty ? "3D clip" : item.title).font(.system(size: 14, weight: .semibold))
          .foregroundStyle(.white.opacity(0.95)).lineLimit(2).fixedSize(horizontal: false, vertical: true)
        Text(note).font(.system(size: 11.5)).foregroundStyle(item.failed ? Color(red: 1, green: 0.6, blue: 0.55) : .white.opacity(0.5))
          .fixedSize(horizontal: false, vertical: true)
          .padding(.top, 4)
        VStack(alignment: .leading, spacing: 7) {
          download
          HStack(spacing: 7) {
            copy
            share
          }
        }
        .padding(.top, 14)
        Text("Or drag it straight into a post.").font(.system(size: 11)).foregroundStyle(.white.opacity(0.38))
          .fixedSize(horizontal: false, vertical: true)
          .opacity(item.file == nil ? 0 : 1)
          .padding(.top, 10)
      }
      .frame(maxWidth: .infinity, alignment: .leading)
    }
    .padding(12)
    .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
    .animation(.easeOut(duration: 0.25), value: item.file)
    .onAppear { if !isStill { library.prepare(item) } }
  }

  private var note: String {
    if item.failed { return "That didn't work. Try once more." }
    if item.saved != nil { return "Saved in Downloads" }
    if item.file == nil { return item.isWanted ? "Making your clip, then it goes to Downloads" : "Making your clip" }
    return "\(item.length) · with voice and captions"
  }

  // ---- the picture ----

  @ViewBuilder private var picture: some View {
    let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
    let content = ZStack {
      Color.black
      if let shown = item.poster ?? item.thumbnail {
        Image(nsImage: shown).resizable().interpolation(.high).scaledToFill()
          .frame(width: Self.side, height: Self.side)
          .blur(radius: item.file == nil ? 9 : 0).opacity(item.file == nil ? 0.55 : 1)
      }
      if let file = item.file {
        if !isStill { ClipPlayer(url: file, isMuted: isMuted).transition(.opacity) }
      } else if !item.failed {
        VStack(spacing: 9) {
          ProgressRing(progress: item.progress ?? 0, width: 3.5).frame(width: 40, height: 40)
          Text("\(Int((item.progress ?? 0) * 100))%").font(.system(size: 12, weight: .semibold).monospacedDigit())
            .foregroundStyle(.white.opacity(0.85))
        }
      }
    }
    .frame(width: Self.side, height: Self.side)
    .clipShape(shape)
    .overlay(shape.strokeBorder(.white.opacity(0.12), lineWidth: 1))
    .contentShape(shape)

    if let file = item.file {
      content
        .onDrag { NSItemProvider(object: file as NSURL) } preview: {
          if let shown = item.poster ?? item.thumbnail {
            Image(nsImage: shown).resizable().scaledToFit().frame(width: 120).clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
          }
        }
        .overlay(alignment: .bottomTrailing) { soundButton.padding(9) }
        .accessibilityLabel("The clip, playing. It can be dragged into another app")
    } else {
      content
    }
  }

  private var soundButton: some View {
    Button { isMuted.toggle() } label: {
      Image(systemName: isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill").font(.system(size: 10.5, weight: .semibold))
        .foregroundStyle(.white).frame(width: 26, height: 26).background(.black.opacity(0.5), in: Circle()).contentShape(Circle())
    }
    .buttonStyle(.plain)
    .help(isMuted ? "Sound on" : "Sound off")
    .accessibilityLabel(isMuted ? "Turn the sound on" : "Turn the sound off")
  }

  // ---- the buttons ----

  @ViewBuilder private var download: some View {
    if item.saved != nil {
      PillButton("Show in Finder", symbol: "folder.fill", look: .bright) { library.reveal(item) }
    } else if item.failed {
      PillButton("Try again", symbol: "arrow.clockwise", look: .bright) { library.prepare(item) }
    } else {
      PillButton(item.isWanted ? "Downloading" : "Download", symbol: "arrow.down.to.line", look: .bright) { library.export(item) }
        .disabled(item.isWanted)
    }
  }

  private var copy: some View {
    PillButton(hasCopied ? "Copied" : "Copy", symbol: hasCopied ? "checkmark" : "doc.on.doc", look: .quiet) {
      library.copy(item)
      hasCopied = true
    }
    .disabled(item.file == nil)
    .task(id: hasCopied) {
      guard hasCopied else { return }
      try? await Task.sleep(for: .seconds(1.8))
      hasCopied = false
    }
  }

  /// The Mac's own menu: AirDrop, Messages, Mail and what else the user has there.
  @ViewBuilder private var share: some View {
    if let file = item.file {
      ShareLink(item: file) { PillLabel(text: "Share", symbol: "square.and.arrow.up", look: .quiet) }.buttonStyle(.plain)
    } else {
      PillButton("Share", symbol: "square.and.arrow.up", look: .quiet) {}.disabled(true)
    }
  }
}

private enum PillLook { case bright, quiet }

private struct PillLabel: View {
  let text: String
  let symbol: String
  let look: PillLook
  @Environment(\.isEnabled) private var isEnabled
  @State private var hovering = false

  var body: some View {
    HStack(spacing: 6) {
      Image(systemName: symbol).font(.system(size: 10.5, weight: .semibold))
      Text(text).font(.system(size: 12, weight: .semibold))
    }
    .lineLimit(1)
    .fixedSize()
    .foregroundStyle(look == .bright ? Color.black.opacity(0.88) : .white.opacity(0.9))
    .padding(.horizontal, 13)
    .frame(height: 28)
    .background(look == .bright ? Color.white.opacity(hovering ? 1 : 0.92) : .white.opacity(hovering ? 0.2 : 0.12), in: Capsule())
    .opacity(isEnabled ? 1 : 0.4)
    .contentShape(Capsule())
    .onHover { hovering = $0 && isEnabled }
  }
}

private struct PillButton: View {
  let text: String
  let symbol: String
  let look: PillLook
  let action: () -> Void

  init(_ text: String, symbol: String, look: PillLook, action: @escaping () -> Void) {
    self.text = text
    self.symbol = symbol
    self.look = look
    self.action = action
  }

  var body: some View {
    Button(action: action) { PillLabel(text: text, symbol: symbol, look: look) }.buttonStyle(.plain)
  }
}

/// The clip, playing again and again. Clicks and drags go through it to the picture behind.
private struct ClipPlayer: NSViewRepresentable {
  let url: URL
  let isMuted: Bool

  func makeNSView(context: Context) -> PlayerView { PlayerView(url: url) }
  func updateNSView(_ view: PlayerView, context: Context) { view.player.isMuted = isMuted }
  static func dismantleNSView(_ view: PlayerView, coordinator: ()) { view.stop() }

  final class PlayerView: NSView {
    let player = AVQueuePlayer()
    private var loop: AVPlayerLooper?

    init(url: URL) {
      super.init(frame: .zero)
      player.isMuted = true
      player.preventsDisplaySleepDuringVideoPlayback = false
      loop = AVPlayerLooper(player: player, templateItem: AVPlayerItem(url: url))
      let layer = AVPlayerLayer(player: player)
      layer.videoGravity = .resizeAspectFill
      wantsLayer = true
      self.layer = layer
      player.play()
    }

    required init?(coder: NSCoder) { fatalError("made in code only") }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    func stop() {
      player.pause()
      loop?.disableLooping()
      loop = nil
    }
  }
}
