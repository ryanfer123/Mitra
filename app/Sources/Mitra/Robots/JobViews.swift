// How one background robot looks in the notch's home: its row, and the card that opens under it.
//
//   (o o) Mochi  Toothbrush page        Desktop › Toothbrush ⌄    JobRow
//         Running the tests
//   ┌──────────────────────────────────────────────────────┐
//   │ Built a landing page with a hero, features and a form │     JobCard: its question with answers,
//   │ [Open it] [Open in VS Code] [Show in Finder]          │     or its result with buttons
//   └──────────────────────────────────────────────────────┘
//
// Which buttons a robot offers is the helper's choice (rowFor in helper/src/abilities/jobs.ts).

import MitraCore
import SwiftUI

/// One line per robot: its face, its name and task, and what it is doing now.
struct JobRow: View {
  let job: JobView
  let isOpen: Bool

  var body: some View {
    HStack(spacing: 12) {
      RobotFace(state: job.state, color: job.color, size: 34)
      VStack(alignment: .leading, spacing: 2) {
        HStack(spacing: 6) {
          Text(job.robot).font(.system(size: 13, weight: .semibold)).foregroundStyle(.white)
          Text(job.name).font(.system(size: 13)).foregroundStyle(.white.opacity(0.6)).lineLimit(1)
        }
        Text(job.line)
          .font(.system(size: 12, weight: .medium))
          .foregroundStyle(statusColor(job.state))
          .lineLimit(1)
      }
      Spacer(minLength: 8)
      Text(job.place ?? job.tool).font(.system(size: 11, weight: .medium)).foregroundStyle(.white.opacity(0.35)).lineLimit(1)
      Image(systemName: "chevron.down")
        .font(.system(size: 10, weight: .semibold))
        .foregroundStyle(.white.opacity(0.4))
        .rotationEffect(.degrees(isOpen ? 180 : 0))
    }
    .padding(.horizontal, 12)
    .padding(.vertical, 9)
    .contentShape(Rectangle())
  }
}

func statusColor(_ state: JobState) -> Color {
  switch state {
  case .running, .queued: Color(red: 1, green: 0.77, blue: 0.54)
  case .question: RobotPalette.lilac
  case .done: Color(red: 0.56, green: 0.89, blue: 0.66)
  case .failed: Color(red: 1, green: 0.55, blue: 0.5)
  case .stopped: .white.opacity(0.5)
  }
}

struct JobCard: View {
  let job: JobView
  @Binding var draft: String
  let press: (String, JobButton) -> Void
  let answer: (String, String) -> Void

  var body: some View {
    // The row above already names the robot, its task and its tool, so the card starts with the content.
    VStack(alignment: .leading, spacing: 10) {
      if let question = job.question, job.state == .question {
        Text(question.text).font(.system(size: 15, weight: .medium)).foregroundStyle(.white).fixedSize(horizontal: false, vertical: true)
        Answers(options: question.options, draft: $draft) { answer(job.id, $0) }
      } else {
        Text(job.summary ?? job.line)
          .font(.system(size: 13)).foregroundStyle(.white.opacity(0.88))
          .fixedSize(horizontal: false, vertical: true)
          .lineLimit(8)
      }
      if !job.buttons.isEmpty {
        HStack(spacing: 8) {
          ForEach(job.buttons, id: \.self) { button in
            Button(button.label(for: job)) { press(job.id, button) }
              .buttonStyle(Pill(primary: button == .merge || button == .retry || button == .view, danger: button == .stop))
          }
        }
      }
    }
    .frame(maxWidth: .infinity, alignment: .leading)
    .padding(14)
    .background(Color(white: 0.09), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    .overlay(
      RoundedRectangle(cornerRadius: 18, style: .continuous)
        .strokeBorder(job.state == .question ? RobotPalette.lilac.opacity(0.4) : .white.opacity(0.08), lineWidth: 1))
  }
}

extension JobButton {
  func label(for job: JobView) -> String {
    switch self {
    case .stop: "Stop"
    case .retry: "Try again"
    case .merge: "Merge"
    case .view: job.kind == .research ? "Open document" : "Open it"
    case .open: "Open in VS Code"
    case .reveal: "Show in Finder"
    case .undo: "Undo"
    case .dismiss: "Dismiss"
    }
  }
}

/// The ways to answer a question by hand: its ready answers as buttons, and a field to type in.
struct Answers: View {
  let options: [String]
  @Binding var draft: String
  let send: (String) -> Void

  var body: some View {
    HStack(spacing: 8) {
      ForEach(options, id: \.self) { option in
        Button(option) { send(option) }.buttonStyle(Pill(primary: option == options.first))
      }
      TextField("Type an answer", text: $draft)
        .textFieldStyle(.plain)
        .font(.system(size: 13))
        .foregroundStyle(.white)
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .frame(minWidth: 110)
        .background(.white.opacity(0.08), in: Capsule())
        .onSubmit {
          let words = draft.trimmingCharacters(in: .whitespacesAndNewlines)
          if !words.isEmpty { send(words) }
        }
    }
  }
}

struct Pill: ButtonStyle {
  var primary = false
  var danger = false

  func makeBody(configuration: Configuration) -> some View {
    configuration.label
      .lineLimit(1)
      .fixedSize()
      .font(.system(size: 13, weight: .semibold))
      .foregroundStyle(primary ? .black : danger ? Color(red: 1, green: 0.55, blue: 0.5) : .white)
      .padding(.horizontal, 14)
      .padding(.vertical, 7)
      .background(primary ? AnyShapeStyle(.white) : AnyShapeStyle(.white.opacity(0.12)), in: Capsule())
      .scaleEffect(configuration.isPressed ? 0.96 : 1)
      .animation(.spring(response: 0.25, dampingFraction: 0.7), value: configuration.isPressed)
  }
}
