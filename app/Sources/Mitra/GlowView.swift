// A compact activity indicator beside the camera. The status stays inside the notch.
import MitraCore
import SwiftUI

/// How one state looks.
private struct Look: Equatable {
  let colors: [Color]
  let word: String?

  static func of(_ state: AgentState) -> Look? {
    switch state {
    case .listening:
      Look(colors: [rgb(0xE8ECF2), rgb(0x9FB4CC), rgb(0xF6F8FB), rgb(0xB8C4D4)], word: "Listening")
    case .thinking:
      Look(colors: [rgb(0xB9C7FF), rgb(0x91A1FA), rgb(0xBCD9FF), rgb(0x8BBDED)], word: "Thinking")
    case .speaking:
      Look(colors: [MitraMark.teal, MitraMark.accent], word: nil)
    case .idle: nil
    }
  }
}

private func rgb(_ hex: UInt32) -> Color {
  Color(
    red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
}

/// Remembers where the animation is between frames: a smoothed voice level.
@MainActor
private final class Motion {
  private var last: Date?
  private(set) var level = 0.0
  private(set) var seconds = 0.0

  func move(to now: Date, level target: Double) {
    let step = min(now.timeIntervalSince(last ?? now), 1.0 / 20)  // after a pause, one frame only
    last = now
    seconds += step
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
  @Environment(\.isStill) private var still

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
      return Look(colors: [palette.deep, palette.light, palette.deep, palette.light], word: nil)
    }
    if let waiting {
      let lilac = RobotPalette.lilac
      return Look(colors: [lilac, RobotPalette.of(waiting.color).deep, rgb(0xE5D4FF), lilac], word: "\(waiting.robot) needs you")
    }
    return Look.of(controller.islandState)
  }
  private var text: String? { controller.message ?? look?.word }
  private var isOpen: Bool { look != nil || controller.message != nil }
  /// Mitra thinking, with nothing else to show: show the duration of long requests.
  private var thinking: Bool { controller.islandState == .thinking && waiting == nil }

  private var islandSize: CGSize {
    guard isOpen else { return layout.size }
    let width = layout.size.width + Self.side * 2 + (controller.message != nil ? 60 : 0)
    return CGSize(width: width, height: layout.size.height + (text == nil ? 4 : Self.textRow))
  }

  var body: some View {
    TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !layout.isShowing || still || reduceMotion || !isOpen)) { timeline in
      let _ = motion.move(
        to: timeline.date,
        level: controller.islandState == .listening ? Double(controller.micLevel) : voiceLevel(timeline.date))
      island(at: timeline.date)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    }
    .animation(reduceMotion ? nil : .snappy(duration: 0.24), value: controller.islandState)
    .animation(reduceMotion ? nil : .snappy(duration: 0.24), value: controller.message)
    .animation(reduceMotion ? nil : .snappy(duration: 0.24), value: controller.waitingRobot)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(text ?? (busy.isEmpty ? "Mitra" : "Robots at work: \(busy.count)"))
  }

  // ---- the island ----

  private func island(at now: Date) -> some View {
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
              } else {
                orb
              }
            }
            .padding(.leading, 18)
            Spacer(minLength: layout.size.width)
            Group {
              if thinking {
                ThinkingProgress(now: now, still: still || reduceMotion)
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

  private var orb: some View {
    MitraMark(size: 19)
      .scaleEffect(reduceMotion ? 1 : 1 + 0.08 * motion.level)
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

  private func label(_ text: String) -> some View {
    Text(text).font(.system(size: 12, weight: .medium))
      .foregroundStyle(.white.opacity(0.92))
      .lineLimit(1).minimumScaleFactor(0.75)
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
