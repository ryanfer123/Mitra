import MitraCore
import SwiftUI

/// Uses the same shortcut listeners as the launcher, without recording during practice.
struct WelcomeView: View {
  @Bindable var tour: WelcomePractice
  let shortcutAvailable: Bool
  let start: () -> Void
  let accounts: () -> Void
  let run: () -> Void
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @AccessibilityFocusState private var headingFocused: Bool

  var body: some View {
    VStack(spacing: 0) {
      VStack(spacing: 18) {
        Text(title)
          .font(.system(size: 24, weight: .semibold))
          .accessibilityAddTraits(.isHeader)
          .accessibilityFocused($headingFocused)
        switch tour.step {
        case .open:
          if shortcutAvailable {
            keys("⌥ Option", "Space", label: "Option and Space")
          } else {
            Label("Open Mitra", systemImage: "menubar.arrow.up.rectangle")
              .font(.title2).frame(height: 48)
          }
        case .talk:
          keys("⌃ Control", "⌥ Option", label: "Control and Option")
        case .tasks:
          Picker("Task", selection: $tour.activity) {
            Text("Lesson").tag(WelcomePractice.Activity.lesson)
            Text("Question").tag(WelcomePractice.Activity.type)
            Text("Folder").tag(WelcomePractice.Activity.folder)
            Text("Capture").tag(WelcomePractice.Activity.capture)
          }.pickerStyle(.segmented).controlSize(.large).labelsHidden().frame(width: 414)
          if tour.activity == .lesson {
            lessonOptions
          }
        }
        Text(instruction)
          .font(.system(size: 15))
          .foregroundStyle(.secondary)
          .lineSpacing(3)
          .multilineTextAlignment(.center)
          .fixedSize(horizontal: false, vertical: true)
      }
      .id(tour.step)
      .transition(.opacity)
      .frame(maxWidth: .infinity)
      .padding(.top, 50)
      Spacer()
      HStack(spacing: 14) {
        Button("Skip tour", action: start).keyboardShortcut(.cancelAction).buttonStyle(.link)
        if tour.step == .talk {
          Button("Connect Sarvam", action: accounts).buttonStyle(.link)
        }
        Spacer()
        if tour.step != .open {
          Button("Back", action: tour.back)
        }
        Button(primaryAction) {
          if tour.step == .tasks { run() } else { tour.next() }
        }
        .buttonStyle(.borderedProminent)
        .keyboardShortcut(.defaultAction)
      }.controlSize(.large)
    }
    .padding(.horizontal, 30)
    .padding(.bottom, 22)
    .frame(width: 520, height: 292)
    .background(Color(nsColor: .windowBackgroundColor))
    .animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: tour.step)
    .onChange(of: tour.step) { headingFocused = true }
  }

  private var lessonOptions: some View {
    HStack(spacing: 14) {
      Picker("Lesson", selection: $tour.topic) {
        ForEach(OfflineLesson.topics, id: \.self) { Text($0).tag($0) }
      }
      .frame(width: 226)
      Picker("Language", selection: $tour.hindi) {
        Text("English").tag(false)
        Text("हिन्दी").tag(true)
      }
      .pickerStyle(.segmented).frame(width: 174)
    }
    .labelsHidden().controlSize(.large)
  }

  private var primaryAction: String {
    guard tour.step == .tasks else { return tour.step == .open ? "Practice voice shortcut" : "Choose a task" }
    switch tour.activity {
    case .lesson: return "Play lesson"
    case .type: return "Type a question"
    case .folder: return "Choose folder"
    case .capture: return "Capture text"
    }
  }

  private var title: String {
    switch tour.step {
    case .open: "Open Mitra from any app"
    case .talk: "Hold to talk"
    case .tasks: "Choose a task"
    }
  }

  private var instruction: String {
    switch tour.step {
    case .open:
      shortcutAvailable
        ? "Press both keys to practice opening Mitra."
        : "Option and Space are in use. Choose Open Mitra from the Mitra menu in the menu bar."
    case .talk:
      if tour.holding { "Now release both keys. Your microphone is off." }
      else if tour.quickTap { "Hold both keys a little longer, then release. Your microphone is off." }
      else { "Hold both keys, then release. Your microphone stays off during practice." }
    case .tasks:
      switch tour.activity {
      case .lesson: "Connect Sarvam in Accounts for lessons and voice."
      case .type: "Type your question in the launcher and press Return to send it."
      case .folder: "Compare file sizes on your Mac. Mitra skips hidden files and subfolders."
      case .capture: "Select text on screen to read it on your Mac. macOS may ask for Screen Recording permission."
      }
    }
  }

  private func keys(_ first: String, _ second: String, label: String) -> some View {
    HStack(spacing: 10) {
      ForEach([first, second], id: \.self) { key in
        Text(key)
          .font(.system(size: 19, weight: .medium))
          .padding(.horizontal, 18)
          .frame(height: 44)
          .background(tour.holding ? Color.accentColor.opacity(0.16) : Color(nsColor: .controlBackgroundColor),
                      in: RoundedRectangle(cornerRadius: 9))
          .overlay(RoundedRectangle(cornerRadius: 9).strokeBorder(.primary.opacity(0.18)))
          .shadow(color: .black.opacity(0.15), radius: 0, y: tour.holding ? 0 : 2)
      }
    }
    .frame(height: 48)
    .offset(y: tour.holding ? 2 : 0)
    .animation(reduceMotion ? nil : .spring(response: 0.2, dampingFraction: 1), value: tour.holding)
    .accessibilityElement(children: .ignore)
    .accessibilityLabel(label)
  }
}
