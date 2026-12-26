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
    let top: CGFloat = model.dashboardDrop > 0 ? 18 : 0
    return UnevenRoundedRectangle(topLeadingRadius: top, bottomLeadingRadius: 22,
                                  bottomTrailingRadius: 22, topTrailingRadius: top, style: .continuous)
  }

  var body: some View {
    ZStack(alignment: .top) {
      if still {
        card.background(MitraMark.surface, in: shape).clipShape(shape)
      } else {
        // What is drawn: the measured card while open, the notch while closed.
        let shown = isOpen && size.height > 0 ? size : model.notch
        shape.fill(MitraMark.surface)
          .frame(width: shown.width, height: shown.height)
          .shadow(color: .black.opacity(isOpen ? 0.21 : 0), radius: 9, y: 5)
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
    .animation(reduceMotion ? .easeOut(duration: 0.15) : .spring(response: 0.32, dampingFraction: 0.9), value: model.stage)
    .animation(reduceMotion ? nil : .spring(response: 0.26, dampingFraction: 0.91), value: size)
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

}

/// A short waveform, also used by the app icon. No spill outside its bounds.
struct MitraMark: View {
  nonisolated static let accent = Color(red: 0.65, green: 0.74, blue: 1)
  nonisolated static let surface = Color(red: 0.083, green: 0.094, blue: 0.124)
  nonisolated static let teal = Color(red: 0.38, green: 0.83, blue: 0.85)
  var size: CGFloat = 16

  var body: some View {
    HStack(spacing: size * 0.065) {
      ForEach(0..<5, id: \.self) { i in
        Capsule()
          .fill(i < 2 ? Color(red: 0.51, green: 0.59, blue: 1) : i == 2 ? Self.accent : Self.teal)
          .frame(width: size * 0.135, height: size * [0.34, 0.74, 0.44, 0.74, 0.34][i])
      }
    }
    .frame(width: size, height: size)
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
