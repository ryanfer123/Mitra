// A question that stays in the notch until the user replies.
//
//        ▐████ notch ████▌
//   ╭─────────────────────────────╮
//   │ ● Mitra asks             ✕ │   or the robot's face and "Nova asks · Find monitors"
//   │ Which size do you want?     │
//   │ [27 inch] [32 inch]  type…  │   a click answers it, and so does typing
//   │ Hold ⌃⌥ to answer           │   or the voice, as always
//   ╰─────────────────────────────╯

import MitraCore
import SwiftUI

struct QuestionCard: View {
  let question: OpenQuestion
  let model: DockModel
  let actions: DockActions

  var body: some View {
    VStack(alignment: .leading, spacing: 11) {
      HStack(spacing: 8) {
        if let robot = question.robot {
          RobotFace(state: .question, color: robot.color, size: 22)
          Text("\(robot.robot) asks").font(.system(size: 13, weight: .semibold)).foregroundStyle(RobotPalette.lilac)
          Text(robot.name).font(.system(size: 12)).foregroundStyle(.white.opacity(0.45)).lineLimit(1)
        } else {
          MitraMark()
          Text("Mitra asks").font(.system(size: 13, weight: .semibold)).foregroundStyle(MitraMark.orange)
        }
        Spacer()
        CornerButton(symbol: "xmark", label: "Close the question", action: actions.closeQuestion)
      }
      QuestionBody(question: question, model: model, actions: actions)
    }
    .padding(.top, model.notch.height + 8)
    .padding(.horizontal, 20)
    .padding(.bottom, 16)
    .frame(width: 460)
    .fixedSize(horizontal: false, vertical: true)
  }
}

/// The question, its answers and the hint. The home shows this part too.
struct QuestionBody: View {
  let question: OpenQuestion
  let model: DockModel
  let actions: DockActions

  var body: some View {
    VStack(alignment: .leading, spacing: 11) {
      Text(question.text)
        .font(.system(size: 17, weight: .medium))
        .foregroundStyle(.white)
        .fixedSize(horizontal: false, vertical: true)
      Answers(options: question.options, draft: Binding(get: { model.draft }, set: { model.draft = $0 })) { words in
        model.draft = ""
        if let robot = question.robot { actions.answerRobot(robot.id, words) } else { actions.reply(words) }
      }
      HStack(spacing: 5) {
        KeyCap("⌃")
        KeyCap("⌥")
        Text("Hold to answer \(question.robot?.robot ?? "by voice")").font(.system(size: 11.5)).foregroundStyle(.white.opacity(0.5))
      }
    }
  }
}

/// A key as it looks on the keyboard.
struct KeyCap: View {
  let symbol: String
  init(_ symbol: String) { self.symbol = symbol }

  var body: some View {
    Text(symbol)
      .font(.system(size: 11, weight: .semibold))
      .foregroundStyle(.white.opacity(0.85))
      .frame(width: 19, height: 18)
      .background(.white.opacity(0.14), in: RoundedRectangle(cornerRadius: 5, style: .continuous))
  }
}
