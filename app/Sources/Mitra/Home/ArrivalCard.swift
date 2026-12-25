// A new robot arrives: it flies up from below, docks in a bay under the notch, says what it will do,
// and a few seconds later moves up into the notch, where its face stays while it works.
//
//   0.0 s  the card opens, and a ring of light draws the bay
//   0.2 s  the robot comes flying on a curve, with a trail     ╭──────────────────────────────╮
//   1.0 s  it lands: the ring flashes                           │  ( o o )  Mochi is on it     │
//   1.1 s  its name, its job and the place appear               │           Toothbrush page    │
//   5.0 s  it shrinks and flies up beside the camera            │           Desktop › Tooth…   │
//                                                               ╰──────────────────────────────╯
// A click anywhere on the card opens the home with this robot's row open.
//
// ArrivalMotion is plain maths: give it the seconds, and it says where everything is. That way the
// snapshot pictures can draw any moment of the flight.

import MitraCore
import SwiftUI

/// Where the robot and the ring are, `t` seconds after the card appeared.
struct ArrivalMotion {
  /// From the middle of the bay, in points. y grows downward.
  var offset = CGSize.zero
  var scale = 1.0
  var tilt = 0.0
  /// How much of the bay's ring is drawn.
  var ring = 1.0
  /// 0 at the landing, 1 when the flash is over. Nil when there is none.
  var flash: Double?
  var words = 1.0
  var robot = 1.0

  static let takeOff = 0.2
  static let landing = 1.0

  /// `leaving`: seconds since the robot began to move up into the notch. `up`: how far that is.
  init(_ t: Double, leaving: Double?, up: CGSize, calm: Bool) {
    if calm {  // Reduce Motion: nothing flies, it only fades.
      robot = min(1, t / 0.3)
      words = robot
      return
    }
    ring = Self.ease(t / 0.45)
    words = Self.ease((t - 1.05) / 0.35)
    if t < Self.landing {
      let p = (t - Self.takeOff) / (Self.landing - Self.takeOff)
      robot = p <= 0 ? 0 : min(1, p * 5)
      let left = 1 - Self.ease(p)
      // It starts at the lower right and swings in, so the path is a curve and not a line.
      offset = CGSize(width: 190 * left + 60 * sin(left * .pi), height: 250 * pow(left, 1.35))
      scale = 1 + 0.35 * left
      tilt = -26 * left
    } else {
      let after = t - Self.landing
      flash = after < 0.7 ? after / 0.7 : nil
      // A small bounce, like something heavy clicking into place.
      let bounce = exp(-after * 7) * cos(after * 22)
      offset.height = -5 * bounce
      scale = 1 + 0.07 * bounce
    }
    if let leaving {
      let p = Self.easeBoth(leaving / 0.5)
      offset = CGSize(width: up.width * p, height: up.height * p - 14 * sin(p * .pi))
      scale = 1 + (18.0 / ArrivalCard.robotSize - 1) * p
      tilt = -10 * sin(p * .pi)
      words = 1 - min(1, leaving / 0.2)
      ring = 1 - p
    }
  }

  /// Fast at first, then settling.
  private static func ease(_ x: Double) -> Double { 1 - pow(1 - min(1, max(0, x)), 3) }
  private static func easeBoth(_ x: Double) -> Double {
    let p = min(1, max(0, x))
    return p * p * (3 - 2 * p)
  }
}

struct ArrivalCard: View {
  let job: JobView
  let model: DockModel
  let actions: DockActions

  static let width: CGFloat = 440
  nonisolated static let robotSize: CGFloat = 66
  /// The middle of the bay, from the card's left edge and from the bottom of the notch.
  static let bay = CGPoint(x: 66, y: 58)

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    Button { actions.open(job.id) } label: {
      TimelineView(.animation) { timeline in
        let motion = ArrivalMotion(
          timeline.date.timeIntervalSince(model.since), leaving: model.leaving.map { timeline.date.timeIntervalSince($0) },
          up: .zero, calm: reduceMotion)
        HStack(spacing: 16) {
          Bay(color: job.color, motion: motion).frame(width: 92, height: 92)
          // Closer together than the bay, so the folder's name has room beside the arrow.
          HStack(spacing: 6) {
            VStack(alignment: .leading, spacing: 4) {
              Text("\(job.robot) is on it").font(.system(size: 18, weight: .semibold)).foregroundStyle(.white)
              Text(job.name).font(.system(size: 13.5)).foregroundStyle(.white.opacity(0.72)).lineLimit(1)
              HStack(spacing: 6) {
                if let place = job.place { Chip(symbol: "folder.fill", text: place) }
                Chip(symbol: job.kind.symbol, text: job.tool).fixedSize()  // a long folder name shortens first
              }
              .padding(.top, 4)
            }
            .layoutPriority(1)
            .opacity(motion.words)
            .offset(x: reduceMotion ? 0 : -14 * (1 - motion.words))
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(.white.opacity(0.35 * motion.words))
          }
        }
      }
      .padding(.leading, 20)
      .padding(.trailing, 20)
      .padding(.top, model.notch.height + 12)
      .padding(.bottom, 14)
      .frame(width: Self.width)
      .fixedSize(horizontal: false, vertical: true)
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .accessibilityLabel("\(job.robot) is on it: \(job.name). Open.")
  }
}

/// The ring of light the robot lands in.
private struct Bay: View {
  let color: Int
  let motion: ArrivalMotion

  var body: some View {
    let palette = RobotPalette.of(color)
    ZStack {
      Circle().fill(RadialGradient(colors: [palette.deep.opacity(0.35), .clear], center: .center, startRadius: 6, endRadius: 46))
      Circle().stroke(.white.opacity(0.08), lineWidth: 2)
      Circle().trim(from: 0, to: motion.ring)
        .stroke(palette.deep, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
        .rotationEffect(.degrees(-90))
      if let flash = motion.flash {
        Circle().stroke(palette.light.opacity(1 - flash), lineWidth: 5 * (1 - flash) + 0.5).scaleEffect(1 + 0.45 * flash)
        Circle().fill(palette.light.opacity(0.5 * (1 - flash)))
      }
    }
  }
}

/// The robot itself with its trail. It is drawn over the whole window, so it can come from outside the card.
struct ArrivingRobot: View {
  let job: JobView
  let model: DockModel

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    // From the bay to the spot left of the camera where the island shows the robots at work.
    let bayX = ArrivalCard.bay.x - ArrivalCard.width / 2
    let up = CGSize(
      width: -(model.notch.width / 2 + 51) - bayX, height: model.notch.height / 2 - (model.notch.height + ArrivalCard.bay.y))
    TimelineView(.animation) { timeline in
      let t = timeline.date.timeIntervalSince(model.since)
      let leaving = model.leaving.map { timeline.date.timeIntervalSince($0) }
      let motion = ArrivalMotion(t, leaving: leaving, up: up, calm: reduceMotion)
      ZStack {
        if !reduceMotion, leaving == nil, t < ArrivalMotion.landing + 0.12 {
          ForEach(1..<9, id: \.self) { i in
            let past = ArrivalMotion(t - Double(i) * 0.028, leaving: nil, up: up, calm: false)
            Circle().fill(RobotPalette.of(job.color).light)
              .frame(width: 26 - CGFloat(i) * 2.4, height: 26 - CGFloat(i) * 2.4)
              .blur(radius: 3)
              .opacity(past.robot * (0.5 - Double(i) * 0.05))
              .offset(past.offset)
          }
        }
        RobotFace(state: job.state == .queued ? .running : job.state, color: job.color, size: ArrivalCard.robotSize)
          .rotationEffect(.degrees(motion.tilt))
          .scaleEffect(motion.scale)
          .offset(motion.offset)
          .opacity(motion.robot)
      }
      .offset(x: bayX, y: model.notch.height + ArrivalCard.bay.y - ArrivalCard.robotSize / 2)
    }
    .allowsHitTesting(false)
  }
}

/// A robot finished, or hit a problem: what came out of it, with the buttons to open it.
struct NewsCard: View {
  let job: JobView
  let model: DockModel
  let actions: DockActions

  private var buttons: [JobButton] { job.buttons.filter { $0 != .dismiss && $0 != .open }.prefix(3).map { $0 } }

  var body: some View {
    VStack(alignment: .leading, spacing: 12) {
      HStack(spacing: 14) {
        RobotFace(state: job.state, color: job.color, size: 50)
        VStack(alignment: .leading, spacing: 3) {
          Text(job.state == .failed ? "\(job.robot) hit a problem" : "\(job.robot) finished")
            .font(.system(size: 17, weight: .semibold)).foregroundStyle(.white)
          Text(job.name).font(.system(size: 13)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
          Text(job.state == .failed ? (job.summary ?? job.line) : job.line)
            .font(.system(size: 12.5, weight: .medium)).foregroundStyle(statusColor(job.state)).lineLimit(2)
            .fixedSize(horizontal: false, vertical: true)
        }
        Spacer(minLength: 0)
        Image(systemName: "chevron.right").font(.system(size: 12, weight: .bold)).foregroundStyle(.white.opacity(0.35))
      }
      .contentShape(Rectangle())
      .onTapGesture { actions.open(job.id) }
      .accessibilityElement(children: .combine)
      .accessibilityAddTraits(.isButton)
      if !buttons.isEmpty {
        HStack(spacing: 8) {
          ForEach(buttons, id: \.self) { button in
            Button(button.label(for: job)) { actions.press(job.id, button) }
              .buttonStyle(Pill(primary: button == buttons.first))
          }
        }
      }
    }
    .padding(.top, model.notch.height + 12)
    .padding(.horizontal, 20)
    .padding(.bottom, 16)
    .frame(width: ArrivalCard.width)
    .fixedSize(horizontal: false, vertical: true)
  }
}

/// A small label with a symbol, such as a folder's name.
struct Chip: View {
  let symbol: String
  let text: String

  var body: some View {
    HStack(spacing: 4) {
      Image(systemName: symbol).font(.system(size: 9.5))
      Text(text).font(.system(size: 11, weight: .medium)).lineLimit(1)
    }
    .foregroundStyle(.white.opacity(0.7))
    .padding(.horizontal, 8)
    .padding(.vertical, 3.5)
    .background(.white.opacity(0.1), in: Capsule())
  }
}

extension JobKind {
  var symbol: String {
    switch self {
    case .coding: "chevron.left.forwardslash.chevron.right"
    case .research: "magnifyingglass"
    case .files: "tray.full.fill"
    }
  }
}
