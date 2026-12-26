// Mitra's home: what opens when the user points at the notch or clicks it.
//
//   ╭──── ● Mitra ───▐█ notch █▌─────────── ⚙ ────╮
//   │ Good afternoon, Jai                          │   hello, and what is going on
//   │ 2 robots at work · hold ⌃⌥ to talk            │
//   │ ┌ Mitra asks ───────────────────────────┐   │   only while a question is open
//   │ ROBOTS                                        │
//   │ (o o) Mochi  Toothbrush page   Desktop › … ⌄ │   a click opens its card (JobViews.swift)
//   │ RECENT                                  Clear │
//   │ 14:05  Make a landing page on my desktop      │   what the user said,
//   │        Mochi is building it on your desktop.  │   and the words Mitra really spoke
//   │ 14:02  How does a rocket work?      [3D] (⤓) │   a 3D answer can be saved as a clip (Clips/ClipViews.swift)
//   ╰───────────────────────────────────────────────╯
//
// Where it fits: StageView shows this for NotchStage.home. The robots come from the helper's "jobs"
// message and the conversation from its "history" message (helper/src/history/store.ts).

import MitraCore
import SwiftUI

struct HomeView: View {
  let model: DockModel
  let actions: DockActions

  @Environment(\.isStill) private var isStill
  @AppStorage("Mitra.recentCollapsed") private var recentCollapsed = false
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @State private var showsAllEntries = false
  @State private var historyHeight: CGFloat = 0
  @State private var showsAllRobots = false
  /// The first press on Clear asks, the second one deletes.
  @State private var isClearing = false
  @State private var startedFresh = false

  static let width = DashboardPlacement.width
  private static let fewRobots = 4

  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      topRow.padding(.top, model.headerInset)
      if let task = model.macTask {
        task
      } else if let draft = model.dictation {
        draft
      } else {
        dashboard
      }
    }
    .frame(width: Self.width)
    .fixedSize(horizontal: false, vertical: true)
    .animation(reduceMotion ? nil : .spring(response: 0.35, dampingFraction: 0.86), value: model.openEntry)
    .animation(reduceMotion ? nil : .spring(response: 0.4, dampingFraction: 0.86), value: model.jobs)
  }

  private var dashboard: some View {
      VStack(alignment: .leading, spacing: 14) {
        if let timer = model.local?.focusTimer, timer.session != .idle {
          FocusControls(timer: timer)
        }
        if let local = model.local, model.question == nil, model.focus == nil, !clipIsOpen {
          if let tool = local.tools.source {
            MacToolView(model: local, tool: tool)
          } else {
            AssistantView(model: local, newChat: actions.newSession)
          }
        } else {
          hello
        }
        if let question = model.question { ask(question) }
        if model.local?.tools.source == nil || model.question != nil || model.focus != nil || clipIsOpen {
          if !model.codingApps.isEmpty, model.question == nil, model.focus == nil, !clipIsOpen {
            CodingAppRow(apps: model.codingApps, switchTo: actions.activateCodingApp)
          }
          if !model.jobs.isEmpty { robots }
          if !model.entries.isEmpty { conversation }
        }
      }
      .padding(.horizontal, 20)
      .padding(.top, 12)
      .padding(.bottom, 15)
  }

  // ---- the top ----

  /// Beside the camera, never under it.
  private var topRow: some View {
    HStack(spacing: 7) {
      MitraMark(size: 23)
      Text("Mitra").font(.system(size: 15, weight: .semibold)).foregroundStyle(.white.opacity(0.94))
      Spacer()
      if let task = model.macTask {
        Button(task.closing ? "Close" : task.button == nil ? "Stop" : "Cancel", action: task.stop)
          .buttonStyle(.plain).font(.system(size: 13, weight: .medium))
          .foregroundStyle(.white.opacity(0.84)).padding(.trailing, 6)
      } else if model.dictation == nil {
        DashboardControls(local: model.local, settings: actions.openSettings)
      }
    }
    .padding(.leading, 20)
    .padding(.trailing, 14)
    .frame(height: max(model.notch.height, 36))
  }

  private var hello: some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(Self.greeting(hour: Calendar.current.component(.hour, from: .now), name: isStill ? "" : Self.firstName))
        .font(.system(size: 23, weight: .semibold)).foregroundStyle(.white)
      HStack(spacing: 5) {
        KeyCap("⌃")
        KeyCap("⌥")
        Text("Hold to talk").foregroundStyle(.white.opacity(0.7))
      }
      .font(.system(size: 12.5))
    }
  }

  static func greeting(hour: Int, name: String) -> String {
    let hello =
      switch hour {
      case 5..<12: "Good morning"
      case 12..<17: "Good afternoon"
      default: "Good evening"
      }
    return name.isEmpty ? hello : "\(hello), \(name)"
  }

  private static let firstName = NSFullUserName().split(separator: " ").first.map(String.init) ?? ""

  private func ask(_ question: OpenQuestion) -> some View {
    VStack(alignment: .leading, spacing: 9) {
      HStack(spacing: 7) {
        MitraMark(size: 13)
        Text("Mitra asks").font(.system(size: 12, weight: .semibold)).foregroundStyle(MitraMark.accent)
        Spacer()
        CornerButton(symbol: "xmark", label: "Close the question", action: actions.closeQuestion)
      }
      QuestionBody(question: question, model: model, actions: actions)
    }
    .padding(14)
    .background(MitraMark.accent.opacity(0.1), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(MitraMark.accent.opacity(0.35), lineWidth: 1))
  }

  // ---- the robots ----

  /// A clip is open in the list. It needs the room, so the robots step back to one line until it closes.
  private var clipIsOpen: Bool { model.openEntry.map { model.clips?.items[$0] != nil } ?? false }

  @ViewBuilder private var robots: some View {
    if clipIsOpen {
      if !model.jobs.isEmpty {
        HStack {
          SectionTitle("Background tasks")
          Spacer()
          MoreButton("Show \(model.jobs.count)") { model.openEntry = nil }
        }
      }
    } else {
      robotList
    }
  }

  private var robotList: some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        SectionTitle("Background tasks")
        Spacer()
        let status = CodingStatus.summary(model.jobs)
        if !status.isEmpty {
          Text(status).monospacedDigit()
            .font(.system(size: 12, weight: .medium)).foregroundStyle(MitraMark.accent)
        }
      }
      if showsAllRobots {
        ScrollView { robotRows(model.jobs) }.frame(height: 330).scrollIndicators(.automatic)
      } else {
        robotRows(CodingStatus.visible(model.jobs, selected: model.focus?.id, limit: Self.fewRobots))
      }
      if model.jobs.count > Self.fewRobots {
        MoreButton(showsAllRobots ? "Show fewer" : "Show all \(model.jobs.count)") { showsAllRobots.toggle() }
      }
    }
  }

  private func robotRows(_ jobs: [JobView]) -> some View {
    VStack(spacing: 6) {
      ForEach(jobs) { job in
        let isOpen = model.focus?.id == job.id
        VStack(spacing: 0) {
          Button {
            withAnimation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.9)) {
              model.allClosed = isOpen
              model.selected = isOpen ? nil : job.id
              model.draft = ""
            }
          } label: {
            JobRow(job: job, isOpen: isOpen)
          }
          .buttonStyle(.plain)
          .accessibilityLabel("\(job.robot), \(job.name), \(job.line)")
          if isOpen {
            JobCard(
              job: job, draft: Binding(get: { model.draft }, set: { model.draft = $0 }), press: actions.press,
              answer: { id, words in
                model.draft = ""
                actions.answerRobot(id, words)
              }
            )
            .padding([.horizontal, .bottom], 10)
            .transition(.opacity)
          }
        }
        .background(Color.white.opacity(isOpen ? 0.09 : 0.055), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
      }
    }
  }

  // ---- what was said ----

  /// Fewer while a robot's card or a question needs the room.
  private var fewEntries: Int { (model.focus == nil || clipIsOpen) && model.question == nil ? 4 : 2 }

  @ViewBuilder private var conversation: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack {
        Button {
          withAnimation(reduceMotion ? nil : .snappy(duration: 0.22)) {
            recentCollapsed.toggle()
            model.openEntry = nil
          }
        } label: {
          HStack(spacing: 6) {
            Image(systemName: "clock.arrow.circlepath")
            Text("Recent conversations")
            Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold))
              .rotationEffect(.degrees(recentCollapsed ? 0 : 90))
          }
          .font(.system(size: 12, weight: .semibold))
          .foregroundStyle(.white.opacity(0.78))
          .frame(height: 24).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(recentCollapsed ? "Show recent conversations" : "Hide recent conversations")
        Spacer()
        if !model.entries.isEmpty {
          HStack(spacing: 10) {
            if model.local?.answers.visible != true {
              MoreButton(startedFresh ? "Chat started" : "New chat") {
                actions.newSession()
                startedFresh = true
              }
              .task(id: startedFresh) {
                guard startedFresh else { return }
                try? await Task.sleep(for: .seconds(2))
                startedFresh = false
              }
            }
            MoreButton(isClearing ? "Delete all for good?" : "Clear", danger: isClearing) {
              if isClearing { actions.clearHistory() }
              isClearing.toggle()
            }
            .task(id: isClearing) {
              guard isClearing else { return }
              try? await Task.sleep(for: .seconds(4))
              isClearing = false
            }
          }
        }
      }
      if !recentCollapsed {
        if showsAllEntries || model.openEntry != nil {
          let limit: CGFloat = clipIsOpen ? 420 : model.jobs.isEmpty ? 300 : 190
          ScrollViewReader { scroll in
            ScrollView {
              entryRows(showsAllEntries ? model.entries : Array(model.entries.prefix(fewEntries)))
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { historyHeight = $0 }
            }
            .frame(height: historyHeight > 0 ? min(limit, ceil(historyHeight)) : limit)
            .onChange(of: model.openEntry) { _, id in
              if let id { scroll.scrollTo(id, anchor: .top) }
            }
          }
        } else {
          entryRows(Array(model.entries.prefix(fewEntries)))
        }
        if model.entries.count > fewEntries {
          MoreButton(showsAllEntries ? "Show fewer" : "Show older") {
            if showsAllEntries { model.openEntry = nil }
            showsAllEntries.toggle()
          }.padding(.top, 2)
        }
      }
    }
    .padding(.top, 9)
    .overlay(alignment: .top) { Rectangle().fill(.white.opacity(0.12)).frame(height: 1) }
    .padding(.top, -8)
  }

  private func entryRows(_ entries: [ConversationEntry]) -> some View {
    VStack(spacing: 1) {
      ForEach(entries) { entry in
        EntryRow(
          entry: entry, isOpen: model.openEntry == entry.id, clip: model.clips?.items[entry.latest.id] ?? model.clips?.items[entry.id], library: model.clips,
          hovering: model.pointedEntry == entry.id
        ) {
          model.openEntry = model.openEntry == entry.id ? nil : entry.id
        }
      }
    }
  }
}

/// Quiet toolbar controls stay above the composer and outside the camera area.
/// The label occupies a fixed slot beside the icons, clear of the camera.
struct DashboardControls: View {
  enum Item: String { case voice = "Voice", settings = "Settings", collapse = "Collapse" }
  let local: LocalCommands?
  let settings: () -> Void
  var preview: Item? = nil
  @State private var hovered: Item?
  @FocusState private var focused: Item?
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  private var current: Item? { hovered ?? focused ?? preview }

  var body: some View {
    HStack(spacing: 3) {
      Text(current?.rawValue ?? "")
        .font(.system(size: 12, weight: .medium))
        .foregroundStyle(.white.opacity(0.9))
        .lineLimit(1)
        .frame(width: 61, alignment: .trailing)
        .padding(.trailing, 4)
        .accessibilityHidden(true)
        .allowsHitTesting(false)
      if let local {
        control(.voice, "speaker.wave.2", "Voice settings") { local.onVoiceGuide() }
      }
      control(.settings, "gearshape", "Settings", action: settings)
      if let local {
        Rectangle().fill(.white.opacity(0.2)).frame(width: 1, height: 13)
          .padding(.horizontal, 3).accessibilityHidden(true)
        control(.collapse, "chevron.up", "Collapse Mitra") { local.toggle() }
      }
    }
    .onDisappear { hovered = nil }
    .animation(reduceMotion ? nil : .easeOut(duration: 0.10), value: current)
  }

  private func control(_ item: Item, _ symbol: String, _ label: String, action: @escaping () -> Void) -> some View {
    Button(action: action) {
      Image(systemName: symbol)
        .font(.system(size: 14, weight: .medium))
        .foregroundStyle(.white.opacity(current == item ? 1 : 0.78))
        .frame(width: 29, height: 29)
        .background(.white.opacity(current == item ? 0.14 : 0), in: RoundedRectangle(cornerRadius: 7))
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .focused($focused, equals: item)
    .onHover { inside in
      if inside { hovered = item }
      else if hovered == item { hovered = nil }
    }
    .accessibilityLabel(label)
    .help(label)
  }
}

/// One exchange. Closed, it is two lines. Open, it holds every word, and the clip of a 3D answer.
private struct EntryRow: View {
  let entry: ConversationEntry
  let isOpen: Bool
  /// Set when this answer was drawn in 3D.
  let clip: ClipItem?
  let library: ClipLibrary?
  @State var hovering: Bool
  let toggle: () -> Void

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack(alignment: clip == nil || isOpen ? .top : .center, spacing: 10) {
        words
        if let clip, let library, !isOpen { ClipChip(item: clip, library: library, isPointedAt: hovering, open: toggle) }
      }
      if let clip, let library, isOpen { ClipCard(item: clip, library: library).transition(.opacity) }
    }
    .padding(.horizontal, 6)
    .padding(.vertical, 9)
    .background(.white.opacity(isOpen ? 0.07 : hovering ? 0.055 : 0), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    .contentShape(Rectangle())
    .onHover { hovering = $0 }
  }

  private var words: some View {
    Button(action: toggle) {
      HStack(alignment: .top, spacing: 12) {
        Image(systemName: clip != nil ? "cube" : "bubble.left")
          .font(.system(size: 13, weight: .regular))
          .foregroundStyle(isOpen ? MitraMark.accent : .white.opacity(0.58))
          .frame(width: 17,height: 17)
          .accessibilityHidden(true)
        VStack(alignment: .leading, spacing: isOpen ? 8 : 3) {
          Text(entry.question).font(.system(size: 13, weight: .medium)).foregroundStyle(.white.opacity(0.92))
            .lineLimit(isOpen ? nil : 1)
          if !isOpen, let last = entry.updates?.last {
            Text(last.question).font(.system(size:12.5)).foregroundStyle(.white.opacity(0.72)).lineLimit(1)
          } else if isOpen || clip?.saved != nil {
            if clip?.saved != nil, !isOpen {
              Text("Saved in Downloads").font(.system(size: 12.5)).foregroundStyle(Color(red: 0.36, green: 0.86, blue: 0.5))
            } else {
              Text(entry.reply.isEmpty ? "Stopped before it spoke" : entry.reply)
                .font(.system(size: 12.5)).foregroundStyle(.white.opacity(entry.reply.isEmpty ? 0.52 : 0.72))
                .lineLimit(isOpen ? nil : 1)
            }
          }
          if isOpen {
            ForEach(entry.updates ?? []) { update in
              VStack(alignment:.leading,spacing:4) {
                Text(update.question).font(.system(size:13,weight:.medium)).foregroundStyle(.white.opacity(0.92))
                if !update.reply.isEmpty {
                  Text(update.reply).font(.system(size:12.5)).foregroundStyle(.white.opacity(0.72))
                }
              }.padding(.top,5)
            }
          }
        }
        .multilineTextAlignment(.leading)
        .fixedSize(horizontal: false, vertical: true)
        Spacer(minLength: 0)
        Text(Self.time(entry.latest.date))
          .font(.system(size: 12).monospacedDigit())
          .foregroundStyle(.white.opacity(0.64))
          .lineLimit(1).fixedSize().padding(.top, 1)
        Image(systemName: "chevron.down")
          .font(.system(size: 10, weight: .semibold))
          .rotationEffect(.degrees(isOpen ? 180 : 0))
          .foregroundStyle(.white.opacity(hovering ? 0.95 : 0.45))
          .padding(.top, 3)
      }
      .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .contextMenu {
      Button("Copy question") { copyEntry(entry.question) }
      Button("Copy answer") { copyEntry(entry.latest.reply) }.disabled(entry.latest.reply.isEmpty)
      if entry.updates != nil { Button("Copy conversation") { copyEntry(transcript) } }
    }
    .accessibilityLabel(isOpen ? transcript : entry.question)
  }

  private var transcript:String {
    ([entry] + (entry.updates ?? [])).map { $0.question + "\n" + $0.reply }.joined(separator:"\n\n")
  }

  private func copyEntry(_ text: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(text, forType: .string)
  }

  /// "14:05" today, "Yesterday", or "18 Dec".
  private static func time(_ date: Date?) -> String {
    guard let date else { return "" }
    if Calendar.current.isDateInToday(date) { return date.formatted(date: .omitted, time: .shortened) }
    if Calendar.current.isDateInYesterday(date) { return "Yesterday" }
    return date.formatted(.dateTime.day().month(.abbreviated))
  }
}

private struct SectionTitle: View {
  let text: String
  init(_ text: String) { self.text = text }
  var body: some View {
    Text(text).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white.opacity(0.78))
  }
}

private struct MoreButton: View {
  let text: String
  let danger: Bool
  let action: () -> Void
  @State private var hovering = false

  init(_ text: String, danger: Bool = false, action: @escaping () -> Void) {
    self.text = text
    self.danger = danger
    self.action = action
  }

  var body: some View {
    Button(action: action) {
      Text(text).font(.system(size: 12, weight: .medium)).frame(minHeight: 25)
        .foregroundStyle(danger ? Color(red: 1, green: 0.55, blue: 0.5) : .white.opacity(hovering ? 1 : 0.67))
        .contentShape(Rectangle())
    }
    .buttonStyle(.plain)
    .onHover { hovering = $0 }
  }
}
