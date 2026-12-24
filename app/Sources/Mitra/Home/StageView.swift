// The black card that grows out of the notch, whatever is on it.
//
//   notch ──▶ ▐███▌ ──grows──▶ ╭───────────────╮      the same black shape changes its size, so the
//                              │ home, question │     card seems to be part of the Mac's own notch
//                              ╰───────────────╯
//
// Where it fits: DockPanel owns the window, DockModel.stage says what to show, and each kind of card
// has its own file here: HomeView, QuestionCard and ArrivalCard.

import MitraCore
import SwiftUI

struct StageView: View {
  let model: DockModel
  let actions: DockActions
  /// For the snapshot pictures: the finished card, without growing.
  var still = false

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var size = CGSize.zero

  private var isOpen: Bool { model.stage != .hidden }
  private var shape: UnevenRoundedRectangle {
    UnevenRoundedRectangle(bottomLeadingRadius: 28, bottomTrailingRadius: 28, style: .continuous)
  }

  var body: some View {
    ZStack(alignment: .top) {
      if still {
        card.background(.black, in: shape).clipShape(shape).background(glow)
      } else {
        // What is drawn: the measured card while open, the notch while closed.
        let shown = isOpen && size.height > 0 ? size : model.notch
        glow.frame(width: shown.width, height: shown.height).opacity(isOpen ? 1 : 0)
        shape.fill(.black)
          .frame(width: shown.width, height: shown.height)
          .shadow(color: .black.opacity(isOpen ? 0.45 : 0), radius: 18, y: 8)
          .opacity(isOpen ? 1 : 0)
        card
          .onGeometryChange(for: CGSize.self) { $0.size } action: { new in
            guard new.height > 0 else { return }
            size = new
            model.cardSize = new
          }
          .mask(alignment: .top) { shape.frame(width: shown.width, height: shown.height) }
      }
      // Above the card and outside its edges, because the robot comes flying from below.
      if case .arrival(let job) = model.stage {
        ArrivingRobot(job: model.now(job), model: model).id(job.id)
      }
    }
    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
    .animation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.42, dampingFraction: 0.8), value: model.stage)
    .animation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.86), value: size)
  }

  @ViewBuilder private var card: some View {
    switch model.stage {
    case .hidden: Color.clear.frame(width: model.notch.width, height: 0)
    case .home: HomeView(model: model, actions: actions).transition(.opacity)
    case .question(let question): QuestionCard(question: question, model: model, actions: actions).transition(.opacity)
    case .arrival(let job): ArrivalCard(job: model.now(job), model: model, actions: actions).transition(.opacity)
    case .news(let job): NewsCard(job: model.now(job), model: model, actions: actions).transition(.opacity)
    }
  }

  /// Warm, low light under the launcher. Alerts use their own stronger glow.
  @ViewBuilder private var glow: some View {
    if let color = glowColor {
      Ellipse().fill(color.opacity(0.75)).padding(.horizontal, -22).padding(.vertical, -10).blur(radius: 26)
    }
  }

  private var glowColor: Color? {
    switch model.stage {
    case .hidden: nil
    case .home: model.local == nil ? nil : MitraMark.orange.opacity(0.32)
    case .question(let question): question.robot == nil ? MitraMark.orange : RobotPalette.lilac
    case .arrival(let job), .news(let job): RobotPalette.of(job.color).deep
    }
  }
}

/// Mitra's own sign: the glossy ball it also shows in the island while it speaks.
struct MitraMark: View {
  static let orange = Color(red: 1, green: 0.54, blue: 0.24)
  var size: CGFloat = 16

  var body: some View {
    ZStack {
      Circle().fill(
        AngularGradient(
          colors: [Self.orange, Color(red: 1, green: 0.78, blue: 0.59), Color(red: 1, green: 0.64, blue: 0.36), Self.orange],
          center: .center))
      Circle().fill(
        RadialGradient(
          colors: [.white.opacity(0.85), .white.opacity(0)], center: UnitPoint(x: 0.32, y: 0.28), startRadius: 0,
          endRadius: size * 0.56))
    }
    .frame(width: size, height: size)
    .shadow(color: Self.orange.opacity(0.6), radius: size * 0.3)
    .accessibilityHidden(true)
  }
}

/// A small round button for the corner of a card.
struct CornerButton: View {
  let symbol: String
  let label: String
  let action: () -> Void
  @State private var hovering = false

  var body: some View {
    Button(action: action) {
      Image(systemName: symbol)
        .font(.system(size: 11, weight: .bold))
        .foregroundStyle(.white.opacity(hovering ? 1 : 0.6))
        .frame(width: 24, height: 24)
        .background(.white.opacity(hovering ? 0.18 : 0.08), in: Circle())
        .contentShape(Circle())
    }
    .buttonStyle(.plain)
    .onHover { hovering = $0 }
    .accessibilityLabel(label)
    .help(label)
  }
}
