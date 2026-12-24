// The notch while Mitra works: a black island that grows out of the notch, with a soft halo of
// light blooming underneath it.
//
//          halo (blurred, slowly turning colours)
//        ╭──────────────▐█ notch █▌──────────────╮
//        │  ● orb                     ▍▍▌▍▌ bars │   top row: beside the camera, never under it
//                                                   (while thinking, two soft sparks instead)
//        │            Thinking…                  │   text row: below the notch
//        ╰───────────────────────────────────────╯
//
// Listening is silver and its bars follow the microphone. Thinking is gold, two sparks breathe, and the
// word shimmers. Speaking is orange and the bars move like a voice. Lilac (a robot needs you), green
// (done) and red (failed) belong to the robots, so Mitra's own states never use them. A message from the app (an error,
// say) takes the text row. Everything grows and shrinks with springs, so a new state never jumps.

import MitraCore
import SwiftUI

/// How one state looks.
private struct Look: Equatable {
  /// The halo's colours, which turn around the island. The first is also the orb's.
  let colors: [Color]
  /// Seconds for one turn of the halo's colours.
  let turn: Double
  let word: String?
  /// How bright the halo is. A robot at work glows only faintly, because it may run for minutes.
  var glow: Double = 1

  static func of(_ state: AgentState) -> Look? {
    switch state {
    case .listening:
      Look(colors: [rgb(0xE8ECF2), rgb(0x9FB4CC), rgb(0xF6F8FB), rgb(0xB8C4D4)], turn: 6, word: "Listening")
    case .thinking:
      Look(colors: [rgb(0xFFD27A), rgb(0xF5B54A), rgb(0xFFE9B8), rgb(0xE9C46A)], turn: 2.6, word: "Thinking")
    case .speaking:
      Look(colors: [rgb(0xFFA45C), rgb(0xFF8A3D), rgb(0xFFC896), rgb(0xFF9F6E)], turn: 4, word: nil)
    case .idle: nil
    }
  }
}

private func rgb(_ hex: UInt32) -> Color {
  Color(
    red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
}

/// Remembers where the animation is between frames: the halo's angle and a smoothed voice level.
@MainActor
private final class Motion {
  private var last: Date?
  private(set) var angle = 0.0
  private(set) var level = 0.0
  private(set) var seconds = 0.0

  func move(to now: Date, turn: Double, level target: Double) {
    let step = min(now.timeIntervalSince(last ?? now), 1.0 / 20)  // after a pause, one frame only
    last = now
    seconds += step
    angle += step / turn * 360
    // Rises fast and falls a little slower, as a level meter does.
    let ease = 1 - exp(-step / (target > level ? 0.05 : 0.16))
    level += (target - level) * ease
  }
}

struct GlowView: View {
  let controller: AppController
  let layout: NotchLayout

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var motion = Motion()

  /// Room beside the camera for the orb and the bars.
  private static let side: CGFloat = 78
  /// The text row below the notch.
  private static let textRow: CGFloat = 28

  /// A robot that needs the user, while Mitra itself is quiet.
  private var waiting: JobView? { controller.islandState == .idle ? controller.waitingRobot : nil }
  /// Robots at work while Mitra itself is quiet and nothing else is shown: the island shows them.
  private var busy: [JobView] {
    controller.islandState == .idle && controller.waitingRobot == nil && controller.message == nil ? controller.busyRobots : []
  }
  private var look: Look? {
    if let first = busy.first {
      let palette = RobotPalette.of(first.color)
      return Look(colors: [palette.deep, palette.light, palette.deep, palette.light], turn: 8, word: nil, glow: 0.35)
    }
    if let waiting {
      let lilac = RobotPalette.lilac
      return Look(colors: [lilac, RobotPalette.of(waiting.color).deep, rgb(0xE5D4FF), lilac], turn: 3, word: "\(waiting.robot) needs you")
    }
    return Look.of(controller.islandState)
  }
  private var text: String? { controller.message ?? look?.word }
  private var isOpen: Bool { look != nil || controller.message != nil }
  /// Mitra thinking, with nothing else to show: the sparks take the place of the orb and the bars.
  private var thinking: Bool { controller.islandState == .thinking && waiting == nil }

  private var islandSize: CGSize {
    guard isOpen else { return layout.size }
    let width = layout.size.width + Self.side * 2 + (controller.message != nil ? 60 : 0)
    return CGSize(width: width, height: layout.size.height + (text == nil ? 4 : Self.textRow))
  }

  var body: some View {
    TimelineView(.animation(minimumInterval: 1.0 / 60, paused: !layout.isShowing)) { timeline in
      let _ = motion.move(
        to: timeline.date, turn: reduceMotion ? 60 : (look?.turn ?? 4),
        level: controller.islandState == .listening ? Double(controller.micLevel) : voiceLevel(timeline.date))
      ZStack(alignment: .top) {
        halo
        island
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
    .animation(.spring(response: 0.42, dampingFraction: 0.78), value: controller.islandState)
    .animation(.spring(response: 0.42, dampingFraction: 0.82), value: controller.message)
    .animation(.spring(response: 0.42, dampingFraction: 0.82), value: controller.waitingRobot)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(text ?? (busy.isEmpty ? "Mitra" : "Robots at work: \(busy.count)"))
  }

  // ---- the halo ----

  private var halo: some View {
    let colors = look?.colors ?? [rgb(0xFF8A80), rgb(0xFFC99A)]
    let size = islandSize
    let strength = look.map { (0.55 + 0.45 * motion.level) * $0.glow } ?? (controller.message != nil ? 0.5 : 0)
    return Ellipse()
      .fill(AngularGradient(colors: colors + [colors[0]], center: .center, angle: .degrees(motion.angle)))
      .frame(width: size.width + 70 + 50 * motion.level, height: size.height * 1.6 + 30 * motion.level)
      .offset(y: size.height * 0.2)
      .blur(radius: 22)
      .opacity(strength)
      .allowsHitTesting(false)
  }

  // ---- the island ----

  private var island: some View {
    let size = islandSize
    let radius = min(22, size.height / 2)
    return ZStack(alignment: .top) {
      UnevenRoundedRectangle(bottomLeadingRadius: radius, bottomTrailingRadius: radius, style: .continuous)
        .fill(.black)
        .opacity(isOpen || !layout.hasNotch ? 1 : 0)
        .shadow(color: .black.opacity(isOpen ? 0.35 : 0), radius: 10, y: 4)
      if isOpen {
        VStack(spacing: 0) {
          HStack {
            Group {
              if let waiting {
                RobotFace(state: .question, color: waiting.color, size: 18)
              } else if !busy.isEmpty {
                HStack(spacing: -5) {
                  ForEach(busy.prefix(3)) { RobotFace(state: .running, color: $0.color, size: 18) }
                }
              } else if thinking {
                ThinkingSpark(time: motion.seconds, colors: look?.colors ?? [.white], still: reduceMotion)
              } else {
                orb
              }
            }
            .padding(.leading, 18)
            Spacer(minLength: layout.size.width)
            Group {
              if thinking {
                ThinkingSpark(time: motion.seconds, colors: look?.colors ?? [.white], size: 10, phase: 1.4, still: reduceMotion)
              } else if !busy.isEmpty {
                WorkingDots(time: motion.seconds, count: busy.count, still: reduceMotion)
              } else {
                bars
              }
            }
            .padding(.trailing, 18)
          }
          .frame(height: layout.size.height)
          if let text {
            label(text)
              .frame(height: Self.textRow - 6)
              .transition(.opacity.combined(with: .scale(scale: 0.92, anchor: .top)))
          }
        }
        .transition(.opacity)
      }
    }
    .frame(width: size.width, height: size.height)
  }

  /// A small glossy ball in the state's colour. While thinking, its colours turn.
  private var orb: some View {
    let colors = look?.colors ?? [rgb(0xFF8A80), rgb(0xFF5A5F)]
    return ZStack {
      Circle().fill(AngularGradient(colors: colors + [colors[0]], center: .center, angle: .degrees(motion.angle * 2)))
      Circle().fill(
        RadialGradient(
          colors: [.white.opacity(0.85), .white.opacity(0)], center: UnitPoint(x: 0.32, y: 0.28),
          startRadius: 0, endRadius: 9))
    }
    .frame(width: 16, height: 16)
    .scaleEffect(1 + 0.12 * motion.level)
    .shadow(color: colors[0].opacity(0.7), radius: 5)
  }

  /// Five bars that follow the voice: the user's while listening, Mitra's while speaking.
  private var bars: some View {
    let color = look?.colors.first ?? .white
    return HStack(spacing: 3) {
      ForEach(0..<5, id: \.self) { i in
        let wave = 0.5 + 0.5 * sin(motion.seconds * 11 + Double(i) * 1.3)
        let shape = [0.55, 0.85, 1.0, 0.8, 0.6][i]
        let height = 4 + 14 * shape * (0.25 + 0.75 * motion.level) * (0.6 + 0.4 * wave)
        Capsule().fill(color).frame(width: 3, height: reduceMotion ? 8 : height)
      }
    }
    .frame(height: 18)
  }

  /// The word below the notch. "Thinking" has a light that runs across it.
  private func label(_ text: String) -> some View {
    let base = Text(text).font(.system(size: 12, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.75)
    let shimmering = controller.islandState == .thinking && controller.message == nil && !reduceMotion
    return base
      .foregroundStyle(shimmering ? Color(white: 0.55) : .white.opacity(0.92))
      .overlay {
        if shimmering {
          GeometryReader { box in
            let x = (motion.seconds.truncatingRemainder(dividingBy: 1.6) / 1.6) * (box.size.width + 80) - 40
            LinearGradient(colors: [.clear, .white, .clear], startPoint: .leading, endPoint: .trailing)
              .frame(width: 40)
              .offset(x: x)
          }
          .mask(base)
        }
      }
      .padding(.horizontal, 16)
  }

  /// Mitra's own voice has no meter yet, so speaking gets a lively made-up level.
  private func voiceLevel(_ date: Date) -> Double {
    guard controller.islandState == .speaking else { return controller.islandState == .thinking ? 0.25 : 0 }
    let t = date.timeIntervalSinceReferenceDate
    return 0.45 + 0.25 * sin(t * 7.3) + 0.15 * sin(t * 13.1 + 1)
  }
}

/// Three small dots that brighten one after another, like work under way. With more than one
/// robot at work, the count stands before them.
private struct WorkingDots: View {
  let time: Double
  let count: Int
  let still: Bool

  var body: some View {
    HStack(spacing: 5) {
      if count > 1 {
        Text("\(count)").font(.system(size: 11, weight: .semibold).monospacedDigit()).foregroundStyle(.white.opacity(0.75))
      }
      HStack(spacing: 3) {
        ForEach(0..<3, id: \.self) { i in
          let wave = still ? 0.5 : 0.5 + 0.5 * sin(time * 3.2 - Double(i) * 0.9)
          Circle().fill(.white.opacity(0.35 + 0.55 * wave)).frame(width: 4, height: 4)
        }
      }
    }
    .frame(height: 18)
  }
}
