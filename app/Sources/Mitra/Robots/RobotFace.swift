// A robot's character: a flat dome in a bold colour, with two glossy pill eyes and no mouth. Every
// robot has the same shape and its own colour (Jai's pick, Dec 19), so they tell apart at a glance.
// The colours stay clear of green, red and lilac, which mean done, failed and needs you. The eyes,
// a small mark and a little motion say how the job is going:
//
//   running   eyes glance from side to side, the body bobs
//   question  eyes look up, a lilac outline and glow pulse around the body
//   done      eyes turn into happy arcs, with a small green check
//   failed    eyes droop, with a small red mark
//   waiting   eyes closed, dimmed
//
// Original characters, made for Mitra. With Reduce Motion they stay still.

import MitraCore
import SwiftUI

enum RobotPalette {
  /// A light tint and the bold colour of each robot, in the order of the helper's names
  /// (Mochi, Nova, Pixel, Bolt, Juno, Kiwi, Orbit, Pip).
  /// Orange, blue, pink, teal, indigo, amber, graphite and cocoa: far apart from each other and from
  /// the status colours, also at 18 points in the notch.
  static let colors: [(light: Color, deep: Color)] = [
    (rgb(0xFFB38A), rgb(0xFF6A1F)), (rgb(0xA9C8FF), rgb(0x2F7BF6)), (rgb(0xFFA9CB), rgb(0xEC4C93)),
    (rgb(0x96E6DD), rgb(0x10A99A)), (rgb(0xB9B6FF), rgb(0x4F46E5)), (rgb(0xFFD889), rgb(0xF2A11B)),
    (rgb(0xB8BEC9), rgb(0x3D4452)), (rgb(0xE3C2A6), rgb(0x9C6440)),
  ]

  static func of(_ index: Int) -> (light: Color, deep: Color) { colors[wrap(index)] }

  /// The glow for a robot that needs the user.
  static let lilac = rgb(0xC9A8FF)

  static func wrap(_ index: Int) -> Int { ((index % 8) + 8) % 8 }

  private static func rgb(_ hex: UInt32) -> Color {
    Color(red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
  }
}

struct RobotFace: View {
  let state: JobState
  let color: Int
  var size: CGFloat = 46
  /// Stop moving, such as while the face is hidden.
  var still = false

  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    // Only a running or waiting robot moves. A finished, failed or queued face is still, so it costs
    // nothing to keep on screen.
    TimelineView(.animation(minimumInterval: 1.0 / 30, paused: reduceMotion || !moves || still)) { timeline in
      let t = timeline.date.timeIntervalSinceReferenceDate
      let bold = RobotPalette.of(color).deep
      let shape = RobotShape()
      ZStack {
        glow(t: t, shape: shape)
        shape
          .fill(bold)
          .overlay(
            // A faint sheen on the top left, so the flat colour still feels like an object.
            shape.fill(
              LinearGradient(colors: [.white.opacity(0.22), .clear], startPoint: .topLeading, endPoint: .center))
          )
          .frame(width: size, height: size)
          .shadow(color: bold.opacity(0.35), radius: size * 0.08, y: size * 0.05)
        eyes(t: t)
          .offset(x: eyeShift.x * size, y: eyeShift.y * size)
        badge
      }
      .frame(width: size, height: size)
      .offset(y: bob(t))
      .opacity(state == .queued || state == .stopped ? 0.5 : 1)
    }
    .accessibilityHidden(true)
  }

  private var moves: Bool { state == .running || state == .question }

  /// The dome is heavier at the bottom, so the eyes sit a little low.
  private let eyeShift = CGPoint(x: 0, y: 0.04)

  // ---- parts ----

  @ViewBuilder private func glow(t: Double, shape: RobotShape) -> some View {
    if state == .question {
      let pulse = reduceMotion ? 1 : 0.6 + 0.4 * sin(t * 4)
      ZStack {
        // A soft lilac light, then a thin lilac outline just outside the body, so "needs you" reads
        // even at 18 points in the notch.
        shape.fill(RobotPalette.lilac.opacity(0.9 * pulse)).blur(radius: size * 0.16).scaleEffect(1.3)
        shape.stroke(RobotPalette.lilac, lineWidth: max(1.2, size * 0.045)).scaleEffect(1.14).opacity(0.6 + 0.4 * pulse)
      }
      .frame(width: size, height: size)
    }
  }

  private func eyes(t: Double) -> some View {
    let blinking = !reduceMotion && (state == .running || state == .question) && t.truncatingRemainder(dividingBy: 4.6) > 4.45
    let lookX: CGFloat = state == .running && !reduceMotion ? CGFloat(sin(t * 1.4)) * size * 0.045 : 0
    let lookY: CGFloat = state == .question ? -size * 0.05 : 0
    return HStack(spacing: size * 0.13) {
      eye(blinking: blinking, leftSide: true)
      eye(blinking: blinking, leftSide: false)
    }
    .offset(x: lookX, y: lookY)
  }

  @ViewBuilder private func eye(blinking: Bool, leftSide: Bool) -> some View {
    let width = size * 0.11
    let height = size * (state == .question ? 0.26 : 0.22)
    switch state {
    case .done:
      // A happy closed eye: a small arc.
      HappyEye().stroke(.white, style: StrokeStyle(lineWidth: size * 0.07, lineCap: .round))
        .frame(width: size * 0.15, height: size * 0.08)
    case .failed:
      // Drooping eyes: short pills tilted down at the outer ends.
      Capsule().fill(.white)
        .frame(width: size * 0.16, height: size * 0.07)
        .rotationEffect(.degrees(leftSide ? -18 : 18))
    case .queued, .stopped:
      Capsule().fill(.white.opacity(0.9)).frame(width: size * 0.14, height: size * 0.045)
    case .running, .question:
      Capsule()
        .fill(.white)
        .frame(width: width, height: blinking ? size * 0.03 : height)
        .overlay(alignment: .top) {
          // The gloss: a tiny lighter streak near the top of each eye.
          Capsule().fill(.white.opacity(0.6)).frame(width: width * 0.3, height: height * 0.22)
            .offset(x: -width * 0.12, y: height * 0.12)
            .blendMode(.plusLighter)
            .opacity(blinking ? 0 : 1)
        }
    }
  }

  @ViewBuilder private var badge: some View {
    if state == .done || state == .failed {
      let fill = state == .done ? Color(red: 0.2, green: 0.78, blue: 0.35) : Color(red: 1, green: 0.27, blue: 0.23)
      Image(systemName: state == .done ? "checkmark" : "exclamationmark")
        .font(.system(size: size * 0.17, weight: .heavy))
        .foregroundStyle(.white)
        .frame(width: size * 0.34, height: size * 0.34)
        .background(fill, in: Circle())
        .overlay(Circle().strokeBorder(.black, lineWidth: max(1, size * 0.04)))
        .offset(x: size * 0.38, y: size * 0.36)
    }
  }

  private func bob(_ t: Double) -> CGFloat {
    reduceMotion || state != .running ? 0 : CGFloat(sin(t * 2.4)) * size * 0.03
  }
}

/// The body: a round top on a flat base with soft corners.
struct RobotShape: Shape {
  func path(in rect: CGRect) -> Path {
    let r = rect.insetBy(dx: rect.width * 0.04, dy: rect.height * 0.04)
    var p = Path()
    let base = r.maxY - r.height * 0.08
    let corner = r.width * 0.14
    p.move(to: CGPoint(x: r.minX, y: base - corner))
    p.addCurve(
      to: CGPoint(x: r.maxX, y: base - corner), control1: CGPoint(x: r.minX, y: r.minY - r.height * 0.18),
      control2: CGPoint(x: r.maxX, y: r.minY - r.height * 0.18))
    p.addQuadCurve(to: CGPoint(x: r.maxX - corner, y: base), control: CGPoint(x: r.maxX, y: base))
    p.addLine(to: CGPoint(x: r.minX + corner, y: base))
    p.addQuadCurve(to: CGPoint(x: r.minX, y: base - corner), control: CGPoint(x: r.minX, y: base))
    p.closeSubpath()
    return p
  }
}

/// A small upward arc for a happy closed eye.
private struct HappyEye: Shape {
  func path(in rect: CGRect) -> Path {
    var path = Path()
    path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
    path.addQuadCurve(to: CGPoint(x: rect.maxX, y: rect.maxY), control: CGPoint(x: rect.midX, y: rect.minY - rect.height))
    return path
  }
}
