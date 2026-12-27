// Draws Mitra's native parts into PNG files: the notch in each state, the agent dock, a build card and
// Settings. Run with MITRA_SNAPSHOTS=folder (see main.swift). Nothing here runs in normal use.
// Each picture is also printed to standard output between SNAPSHOT-BEGIN and SNAPSHOT-END lines, as
// base64, because some places can read a build's log but not its downloads.

import AppKit
import MitraCore
import SwiftUI

@MainActor
enum Snapshots {
  static func render(to folder: URL) {
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    if ProcessInfo.processInfo.environment["MITRA_DESIGN_REVIEW"] == "1" {
      renderDesignReview(to:folder)
      return
    }
    let controller = AppController(settings: SettingsStore(defaults: UserDefaults(suiteName: "app.mitra.snapshots")!, sampleKeys: ApiKeys()))
    func taskShot(_ task: MacTaskView, _ name: String) {
      let model = DockModel()
      model.stage = .home
      model.macTask = task
      saveNative(Desktop {
        StageView(model:model, actions:DockActions(), still:true).environment(\.isStill,true).frame(width:640)
      },name,in:folder)
    }
    taskShot(MacTaskView(title:"Share this request with Sarvam and run it?",button:"Check and run",rows:[
      .init(app:"Brave Browser",action:"Search DuckDuckGo for “rainfall in Pune”",icon:NSWorkspace.shared.icon(forFile:"/Applications/Brave Browser.app")),
      .init(app:"Calculator",action:"Open app",icon:NSWorkspace.shared.icon(forFile:"/System/Applications/Calculator.app"))
    ],arrangeWindows:true,focusMinutes:20,chooseLocal:{}),"mac-workspace")
    taskShot(MacTaskView(title:"Type into “Search” in Maps",detail:"Gateway of India, Mumbai",button:"Type text"),"mac-approval")
    taskShot(MacTaskView(title:"Open Clock and select Stopwatch",detail:"Sarvam will receive this request and the tab name.",
      button:"Show Stopwatch"),"mac-consent")
    taskShot(MacTaskView(title:"New calendar event",detail:"New Year Celebration\n31 Dec 2026, 11:00 PM to 1 Jan 2027, 12:00 AM",button:"Create event"),"calendar-review")
    taskShot(MacTaskView(title:"Calendar and Reminders",detail:"Design review\n5 Jan 2027, 3:00 PM to 4:00 PM\nStudio B\n\nReview slides\nRemind me on 5 Jan 2027, 2:35 PM",button:"Create event and reminder"),"meeting-review")
    taskShot(MacTaskView(title:"Checking the next step…"),"mac-checking")
    taskShot(MacTaskView(title:"Stopwatch is open in Clock.", closing:true),"mac-verified")
    save(FocusIndicator(session:.paused(723),date:Date()).frame(width:80,height:30),"focus",in:folder)
    let example = "Could we move the design review to Friday at 3?"
    save(DraftView(phase: .review(example, "Notes", false)), "draft-review", in: folder)
    save(DraftView(phase: .review("क्या हम शुक्रवार को मिल सकते हैं?", nil, true), width: 320), "draft-copy", in: folder)
    saveNative(DraftView(phase: .review(String(repeating:example + " ",count: 12), "Mail", false)), "draft-long", in: folder)
    save(DraftView(phase: .listening, width: 320), "draft-listening", in: folder)
    let layout = NotchLayout()
    layout.isShowing = true
    let notchSize = CGSize(width: layout.size.width + NotchPanel.sideRoom * 2, height: layout.size.height + NotchPanel.bottomRoom)

    if ProcessInfo.processInfo.environment["MITRA_ACTION_MATRIX"] == "1" {
      ActionCards.examples { view, name in
        saveNative(Desktop { view }, name, in: folder)
      }
    }
    let local = LocalCommands()
    let home = DockModel()
    local.holdAvailable = true
    home.local = local
    home.stage = .home
    for item in [DashboardControls.Item.voice, .settings, .collapse] {
      save(DashboardControls(local:local,settings:{},preview:item).padding(8)
        .background(Color(red:0.08,green:0.09,blue:0.12)).preferredColorScheme(.dark),
        "header-" + item.rawValue.lowercased(), in:folder)
    }
    saveNative(Desktop {
      StageView(model: home, actions: DockActions(), still: true).environment(\.isStill, true).frame(width: 640)
    }, "mitra-home", in: folder)
    save(HStack { PointerMark(); PointerMark(left:true,above:true) }.padding().background(Color.gray), "pointer", in:folder)
    let timer = FocusTimer()
    timer.apply(.focus(25))
    timer.apply(.pause)
    local.focusTimer = timer
    saveNative(Desktop {
      StageView(model: home, actions: DockActions(), still: true).environment(\.isStill, true).frame(width:640)
    }, "focus-dashboard", in:folder)
    local.focusTimer = nil
    local.query = "Open Calendar and schedule a design review on January 5 at 3 pm in Studio B and remind me 25 minutes before in Reminders"
    saveNative(Desktop {
      StageView(model: home, actions: DockActions(), still: true).environment(\.isStill, true).frame(width:640)
    }, "multiline", in:folder)
    home.entries = ConversationEntry.grouped([
      .init(id:"edit",at:"",question:"Actually, make it 10:30 pm instead",reply:"Review the new time in Calendar.",threadId:"event"),
      .init(id:"event",at:"",question:"Add New Year Celebration at 11 pm on 31 December",reply:"Review the event before saving.")
    ])
    home.openEntry = "event"
    local.query = ""
    saveNative(Desktop {
      StageView(model: home, actions: DockActions(), still: true).environment(\.isStill, true).frame(width:640)
    }, "conversation", in:folder)
    home.openEntry = nil
    home.entries = []
    if ProcessInfo.processInfo.environment["MITRA_TOOL_MATRIX"] == "1" {
      renderTools(to: folder)
    }
    local.query = "Explain Saturn in Hindi"
    controller.showForSnapshot(state: .listening)
    saveNative(Desktop {
      VStack(spacing: 24) {
        GlowView(controller: controller, layout: layout).frame(height: notchSize.height)
        DictationStrip(model: local)
      }.frame(width: 580)
    }, "mitra-dictation", in: folder)
    let tour = WelcomePractice()
    let welcome = WelcomeView(tour: tour, shortcutAvailable: true, start: {}, accounts: {}, run: {})
    saveNative(welcome, "mitra-welcome", in: folder)
    if ProcessInfo.processInfo.environment["MITRA_TOUR_MATRIX"] == "1" {
      saveNative(welcome.environment(\.colorScheme, .light), "mitra-welcome-light", in: folder)
      let unavailable = WelcomeView(tour: tour, shortcutAvailable: false, start: {}, accounts: {}, run: {})
      saveNative(unavailable, "mitra-welcome-unavailable", in: folder)
      tour.next()
      saveNative(welcome, "mitra-welcome-voice", in: folder)
      tour.practice(.start)
      saveNative(welcome, "mitra-welcome-hold", in: folder)
      tour.practice(.cancel)
      saveNative(welcome, "mitra-welcome-retry", in: folder)
      tour.practice(.start)
      tour.practice(.commit)
      for activity in WelcomePractice.Activity.allCases {
        tour.activity = activity
        saveNative(welcome, "mitra-welcome-\(activity)", in: folder)
      }
      tour.activity = .lesson
      tour.topic = OfflineLesson.topics.max(by: { $0.count < $1.count }) ?? "Saturn"
      tour.hindi = true
      saveNative(welcome.environment(\.colorScheme, .light), "mitra-welcome-choice", in: folder)
    }
    let account = SettingsModel(store: SettingsStore(sampleKeys: ApiKeys()))
    saveNative(VoicePane(model: account)
      .formStyle(.grouped).frame(width: 510, height: 565).environment(\.colorScheme, .dark), "mitra-voice", in: folder)
    saveNative(CloudPane(model: account, cloud: account.cloud)
      .formStyle(.grouped).frame(width: 500, height: 475).environment(\.colorScheme, .dark), "mitra-cloud", in: folder)
    if ProcessInfo.processInfo.environment["MITRA_LAUNCHER_ONLY"] == "1" { return }

    let robots = sampleRobots
    let working = [robots[1], JobView(id: "f", robot: "Kiwi", name: "Research desks", kind: .research, state: .running, color: 6, line: "Reading 3 sites")]
    let looks: [(String, AgentState, String?, JobView?, [JobView])] = [
      ("notch-listening", .listening, nil, nil, []),
      ("notch-thinking", .thinking, nil, nil, []),
      ("notch-speaking", .speaking, nil, nil, []),
      ("notch-backup-voice", .speaking, "Can't reach Sarvam. Using your Mac's voice.", nil, []),
      ("notch-message", .idle, "No microphone yet. Allow it in System Settings.", nil, []),
      ("notch-robot-waiting", .idle, nil, robots[0], []),
      ("notch-robots-working", .idle, nil, nil, working),
    ]
    for (name, state, message, waiting, busy) in looks {
      controller.showForSnapshot(state: state, message: message, waiting: waiting, busy: busy)
      save(Desktop { GlowView(controller: controller, layout: layout) }.frame(width: notchSize.width, height: notchSize.height), name, in: folder)
    }
    // The quiet notch with the Clear pill under it, as it looks while widgets are on screen.
    controller.showForSnapshot(state: .idle, busy: working, canClear: true)
    save(
      Desktop {
        ZStack(alignment: .top) {
          GlowView(controller: controller, layout: layout)
          ClearPillView(clear: {}).frame(width: 84, height: 26).padding(.top, layout.size.height + 16)
        }
      }.frame(width: notchSize.width, height: notchSize.height), "notch-clear-pill", in: folder)
    // A walkthrough on step 2: the quiet notch with "Step 2 · Stop" under it.
    controller.showForSnapshot(state: .idle)
    save(
      Desktop {
        ZStack(alignment: .top) {
          GlowView(controller: controller, layout: layout)
          WalkPillView(step: 2, stop: {}).frame(width: WalkPill.size.width, height: WalkPill.size.height)
            .padding(.top, layout.size.height + 16)
        }
      }.frame(width: notchSize.width, height: notchSize.height), "notch-walk-pill", in: folder)
    save(penMarks, "pen-marks", in: folder)
    save(tripLayout, "trip-layout", in: folder)
    renderCanvas(to: folder)

    renderCards(robots, to: folder)

    // Every character in every mood, so the set can be judged side by side.
    let moods: [JobState] = [.running, .question, .done, .failed, .queued]
    let sheet = VStack(spacing: 18) {
      ForEach(0..<8, id: \.self) { color in
        HStack(spacing: 26) {
          ForEach(moods, id: \.self) { mood in RobotFace(state: mood, color: color, size: 56) }
        }
      }
    }
    .padding(28)
    .background(Color(white: 0.06))
    save(sheet, "characters", in: folder)

    if ProcessInfo.processInfo.environment["MITRA_ANSWER_MATRIX"] == "1" {
      let samples = [
        ("Motor", "Coils create a rotating magnetic field.", "The rotor follows the magnetic field."),
        ("Water cycle", "Heat turns liquid water into vapour.", "Cooling forms droplets that fall as rain."),
        ("ज्वार", "चाँद का गुरुत्वाकर्षण समुद्र को खींचता है।", "पृथ्वी के घूमने से ज्वार का समय बदलता है।"),
        ("Seed", "Water softens the seed coat.", "A small root emerges first."),
        ("Baking", "Mix the dry ingredients.", "Fold the wet ingredients into the flour."),
        ("Telescope", "The lens collects light.", "An eyepiece magnifies the image."),
        ("Sunlight", "A prism bends incoming light.", "Different colours emerge at different angles."),
        ("Translation", "Read the sentence aloud.", "Hide the answer and try from memory."),
        ("Sound", "A vibrating string moves the air.", "Changing air pressure reaches your ear."),
        ("Weekend plans", "Start at the Gateway of India.", "Walk along Marine Drive at sunset.")
      ]
      for (i, sample) in samples.enumerated() {
        for layout in ["sequence","notes","comparison","chart","hosted"] {
          let session = AnswerSession()
          var answer = Answer(question: "Explain " + sample.0, hosted: layout == "hosted",
                              title: sample.0, summary: sample.1, layout: layout)
          if layout == "chart" {
            answer.question = "Chart change: Jan \(i-4), Feb \(i + 5), Mar \(i * 2), Apr 12"
            answer.chart = ChartRequest(answer.question)
            answer.title = "Monthly change"
            answer.summary = "January to April"
          } else if layout != "hosted" {
            answer.summary = ""
            answer.points = [(layout == "sequence" ? "Start" : "First", sample.1), ("Next",sample.2)]
          }
          session.card = answer
          if i % 3 == 1 { session.spokenLine = layout == "hosted" ? 0 : 1 }
          saveNative(Desktop {
            AnswerView(model: session, limit: 510, resize: { _ in }).environment(\.isStill,true)
              .frame(width: i % 2 == 0 ? 446 : 362)
          }, "answer-\(layout)-\(i)", in: folder)
        }
      }
    }
    let builds = LiveWidgetsModel()
    _ = builds.list.update(
      LiveWidget(
        id: "build:ryanfer123/Mitra", title: "Mitra Checks", subtitle: "Improve live captions", state: .running,
        rows: [
          LiveRow(label: "Helper tests", state: .passed, detail: "41 s"),
          LiveRow(label: "Panel tests", state: .passed, detail: "38 s"),
          LiveRow(label: "Mac app build and tests", state: .running),
        ],
        url: "https://github.com/ryanfer123/Mitra/actions", startedAt: minutesAgo(1.5), updatedAt: minutesAgo(0)))
    save(Desktop { LiveCards(model: builds, open: { _ in }, close: { _ in }) }, "build-card", in: folder)
    if ProcessInfo.processInfo.environment["MITRA_SETTINGS_MATRIX"] == "1" {
      let states: [LiveState] = [.waiting, .running, .passed, .failed, .stopped]
      for i in 0..<10 {
        let sample = LiveWidgetsModel()
        let state = states[i % 5]
        let rows = i < 5 ? [] : [
          LiveRow(label: "Compile", state: .passed, detail: "23 s"),
          LiveRow(label: "Run tests", state: state),
          LiveRow(label: "Package", state: state == .passed ? .passed : .waiting),
        ]
        _ = sample.list.update(LiveWidget(
          id: "test", title: i < 5 ? "Mitra" : "Mitra for macOS", subtitle: "Build checks", state: state,
          rows: rows, startedAt: minutesAgo(2), updatedAt: minutesAgo(0)))
        save(Desktop { LiveCards(model: sample, open: { _ in }, close: { _ in }) }, "task-\(i)", in: folder)
      }
    }
    SettingsSnapshots.render(to: folder)
  }

  /// No pasteboard, file system scan or screen access in preview mode.
  private static func renderTools(to folder: URL) {
    func sample(_ name: String, _ tool: MacTool, _ result: MacToolSession.Result, speaking: String? = nil) {
      let dock = DockModel()
      let local = LocalCommands()
      dock.stage = .home
      dock.local = local
      local.tools.source = tool
      local.tools.result = result
      local.activeLine = speaking
      saveNative(Desktop {
        StageView(model: dock, actions: DockActions(), still: true).environment(\.isStill, true).frame(width: 640)
      }, name, in: folder)
    }

    let texts = [
      "Marine Drive to Colaba\nTake the southbound bus from Churchgate. Get off at Regal Cinema.\nWalk past the museum and turn left for the Gateway of India.",
      "आज की योजना\nसुबह स्टेशन पर मिलते हैं। साथ में पानी और एक छाता ले आना।",
      "No text found. This sentence is part of the original document.",
      "Q1     32 units\nQ2     48 units\nQ3     41 units\nQ4     67 units",
      "A", "Saturday · 08:30\nMeet outside the library.\n\nBring your notebook.",
      "Water vapour cools and forms tiny droplets. These droplets gather in clouds. When they become heavy enough, they fall as rain.",
      String(repeating: "The Moon takes about 27 days to orbit Earth. ", count: 100),
    ]
    for (label, source) in [("capture", MacTool.capture), ("clipboard", .clipboard), ("image", .clipboardImage)] {
      for (i, content) in texts.enumerated() {
        sample("tool-\(label)-\(i)", source, .text(content), speaking: i == 1 ? "text" : nil)
      }
      let local = LocalCommands()
      if let notice = local.review(.empty, from: source) {
        sample("tool-\(label)-empty", source, notice)
      }
      if let notice = local.review(label == "capture" ? .permissionRequired : .unavailable, from: source) {
        sample("tool-\(label)-access", source, notice)
      }
    }
    let types = ["Videos", "Images", "Audio", "PDFs", "Text", "Archives", "Other"]
    for i in 0..<10 {
      let url = URL(filePath: "/Example/" + (i == 5 ? String(repeating: "Presentation ", count: 7) : "Field trip"))
      let groups = types.prefix(min(i, 7)).enumerated().map { index, type in
        FileGroup(id: type, entries: (1...(index + 1)).map { n in
          ScannedFile(url: url.appendingPathComponent("Sample \(n)"), bytes: i == 8 ? 0 : (98_000_000 >> index) / Int64(index + 1))
        })
      }
      sample("tool-folder-\(i)", .folder(url), .report(url, groups), speaking: i == 9 ? "Images" : nil)
    }
  }

  /// Every card that hangs from the notch, and the docking robot at four moments of its flight.
  private static func renderCards(_ robots: [JobView], to folder: URL) {
    func card(_ name: String, _ stage: NotchStage, height: CGFloat? = nil, _ change: (DockModel) -> Void = { _ in }) {
      let model = DockModel()
      model.jobs = robots
      model.stage = stage
      change(model)
      saveNative(
        Desktop { StageView(model: model, actions: DockActions(), still: true).environment(\.isStill, true).frame(width: 640, height: height) },
        name, in: folder)
    }
    let mochi = JobView(
      id: "n", robot: "Mochi", name: "Toothbrush landing page", kind: .coding, state: .running, color: 0, line: "Planning it",
      place: "Desktop › Toothbrush")
    for (name, seconds, leaving) in [("flying", 0.45, nil), ("landing", 1.12, nil), ("docked", 3, nil), ("leaving", 6, 0.25)] as [(String, Double, Double?)] {
      card("robot-\(name)", .arrival(mochi), height: 380) {
        $0.since = Date().addingTimeInterval(-seconds)
        $0.leaving = leaving.map { Date().addingTimeInterval(-$0) }
      }
    }
    var done = mochi
    (done.state, done.line, done.buttons) = (.done, "Built in Toothbrush", [.view, .open, .reveal, .dismiss])
    card("robot-finished", .news(done))
    let question = OpenQuestion(text: "Which size do you want?", options: ["27 inch", "32 inch"])
    card("question", .question(question))
    card("question-robot", .question(OpenQuestion(text: robots[0].question!.text, options: robots[0].question!.options, robot: robots[0])))
    let said = [
      ("Make a landing page for a toothbrush company on my desktop.", "Mochi is building your landing page on the desktop."),
      ("What's the weather like tonight?", "Clear and cool, about 12 degrees. Take a light jacket."),
      ("How does an induction motor work?", "Coils in the outer ring make a turning magnetic field. The rotor chases it and never quite catches up."),
      ("Find me a good monitor.", "Nova is looking into it. Which size do you want?"),
      ("Open my notes.", ""),
    ]
    let entries = said.enumerated().map { i, words in
      ConversationEntry(
        id: "\(i)", at: Date().addingTimeInterval(Double(i) * -5400).formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true)),
        question: words.0, reply: words.1)
    }
    for sample in ["ready", "history", "expanded", "question", "typed", "listening", "startup", "busy", "long", "hindi", "message", "task", "fallback"] {
      card("dashboard-" + sample, .home) { dock in
        let local = LocalCommands()
        local.holdAvailable = true
        dock.jobs = []
        dock.local = local
        switch sample {
        case "history": dock.entries = entries
        case "expanded": dock.entries = entries; dock.openEntry = entries[2].id
        case "question": dock.question = question
        case "typed": local.query = "Draw the Earth and Moon"
        case "listening": local.listening = true; local.query = "Explain the water cycle"
        case "startup": local.startingVoice = true
        case "busy": local.busy = true
        case "long": local.query = "Plan a weekend by the sea in Mumbai, show me the stops on a map, and suggest places to eat along the way."
        case "hindi": local.query = "मुझे चाँद की कक्षा दिखाओ"
        case "message": local.message = "Allow microphone access in System Settings."
        case "task": dock.jobs = [mochi]; dock.entries = entries
        case "fallback": local.holdAvailable = false
        default: break
        }
      }
    }
    card("home", .home) {
      $0.jobs = [mochi, robots[2], robots[3]]
      $0.entries = entries
    }
    card("home-robot-open", .home) {
      $0.jobs = [done, robots[1]]
      $0.selected = done.id
      $0.entries = entries
    }
    card("home-empty", .home) { $0.jobs = [] }
    renderClips(to: folder) { card($0, .home, $1) }
  }

  /// 3D answers in the list: quiet, with the pointer on one, being saved, saved, and opened. The little
  /// pictures come from MITRA_CLIP's run, if the build did that first. Without it they are cubes.
  private static func renderClips(to folder: URL, card: (String, (DockModel) -> Void) -> Void) {
    let made = ProcessInfo.processInfo.environment["MITRA_CLIP_PICTURES"].map { URL(filePath: $0) }
    let picture = { (name: String) in made.flatMap { NSImage(contentsOf: $0.appending(path: "clip-\(name)-thumb.jpg")) } }
    let rocketWords =
      "A rocket engine burns propellants inside a chamber connected to a widening nozzle. Propellant lines feed fuel and "
      + "oxidizer into the chamber, where ignition starts combustion. Hot, high-pressure gas forms and accelerates as it "
      + "squeezes through the nozzle throat. Exhaust rushes backward out the nozzle, pushing the rocket forward by equal reaction."
    let answers: [(String, String, String?, Double)] = [
      ("How does a rocket engine work?", rocketWords, "rocket", 2),
      ("What's the weather like tonight?", "Clear and cool, about 12 degrees. Take a light jacket.", nil, 20),
      ("Show me how the heart pumps blood.", "The heart has four chambers, with upper atria receiving blood and lower ventricles pumping it onward.", "heart", 64),
      ("How does a key open a lock?", "In a common pin tumbler lock, the key slides into a round plug.", "lock", 130),
      ("Find me a good monitor.", "Nova is looking into it. Which size do you want?", nil, 1500),
    ]
    let entries = answers.enumerated().map { i, words in
      ConversationEntry(
        id: "\(i)", at: Date().addingTimeInterval(-60 * words.3).formatted(Date.ISO8601FormatStyle(includingFractionalSeconds: true)),
        question: words.0, reply: words.1)
    }
    func shot(_ name: String, _ change: @escaping (DockModel, ClipItem) -> Void) {
      let items = answers.enumerated().compactMap { i, words in
        words.2.map { clip in
          let item = ClipItem(id: "\(i)", thumbnail: picture(clip))
          item.title = ["rocket": "Rocket engine", "heart": "How the heart pumps blood"][clip] ?? "How a pin tumbler lock opens"
          return item
        }
      }
      let library = ClipLibrary()
      library.showForSnapshot(items)
      card(name) {
        $0.entries = entries
        $0.jobs = [sampleRobots[1]]
        $0.clips = library
        change($0, items[0])
      }
    }
    let file = made?.appending(path: "clip-rocket.mp4") ?? URL(filePath: "/tmp/clip.mp4")
    let poster = NSImage(contentsOf: made?.appending(path: "clip-rocket-poster.jpg") ?? file)
    shot("home-clips") { _, _ in }
    shot("home-clips-hover") { model, _ in model.pointedEntry = "0" }
    shot("home-clips-saving") { model, item in
      model.pointedEntry = "0"
      (item.isWanted, item.progress) = (true, 0.62)
    }
    shot("home-clips-saved") { _, item in (item.file, item.saved) = (file, file) }
    shot("home-clip-making") { model, item in
      model.openEntry = "0"
      item.progress = 0.38
    }
    shot("home-clip-ready") { model, item in
      model.openEntry = "0"
      (item.file, item.poster, item.seconds) = (file, poster, 25)
    }
    // The fullest the home gets with a clip open. It must stay under DockPanel's 860 points.
    shot("home-clip-full") { model, item in
      model.jobs = sampleRobots
      model.openEntry = "0"
      (item.file, item.poster, item.seconds) = (file, poster, 25)
    }
    shot("home-clip-saved") { model, item in
      model.openEntry = "0"
      (item.file, item.poster, item.seconds, item.saved) = (file, poster, 25, file)
    }
  }

  // ---- the canvas: Mitra's pen over a made-up desktop ----

  /// A 13-inch MacBook Air screen, in AppKit coordinates.
  private static let air = CGRect(x: 0, y: 0, width: 1470, height: 956)

  /// A box given from the top left of the screen, as people read it, in AppKit coordinates.
  private static func top(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
    CGRect(x: x, y: air.height - y - h, width: w, height: h)
  }

  /// Three scenes drawn by CanvasPanel.compose, the code the app draws with: a trip with a line
  /// and a note between its cards, help with a chart on the screen (spotlight, a note, a circled
  /// button, and a card that keeps clear of the chart), and two products compared.
  static func renderCanvas(to folder: URL) {
    let visible = top(0, 33, air.width, air.height - 33)

    // 1. A trip: the first stop joined to the map, and a note on a stop that sells out.
    let map = top(1050, 53, 400, 230), day1 = top(1050, 295, 400, 300)
    let stop1 = top(1066, 380, 180, 150), stop2 = top(1254, 380, 180, 150)
    let day2 = top(634, 53, 400, 300), day3 = top(634, 365, 400, 300)
    paint(
      "canvas-trip",
      backdrop: [.window(top(20, 60, 560, 700), "Safari"), .card(map, "Map", nil), .card(day1, "Day 1  Higashiyama", nil),
        .tile(stop1, "Kiyomizu-dera", 0), .tile(stop2, "Gion at night", 1), .card(day2, "Day 2  Arashiyama", nil),
        .card(day3, "Day 3  Fushimi Inari", nil)],
      items: [
        .connect("c1", from: "day1.1", to: "map", style: .dotted, note: "start here"),
        .callout("n1", at: "day1.2", text: "Book ahead"),
      ],
      anchors: ["map": map, "day1": day1, "day1.1": stop1, "day1.2": stop2, "day2": day2, "day3": day3],
      spots: [:], widgets: [map, day1, day2, day3], visible: visible, in: folder)

    // 2. Help with what is on the screen. The chart is kept in view, so the card steps left of it.
    let chart = top(860, 150, 560, 340), export = top(1320, 96, 100, 30)
    let card = keptColumnFrame(
      column: 0, size: CGSize(width: 400, height: 260), in: visible, avoiding: [chart])
    paint(
      "canvas-screen",
      backdrop: [.window(top(20, 45, 1430, 880), "Numbers"), .chart(chart), .button(export, "Export"),
        .card(card, "Why March dipped", "Two big orders moved to April. The rest of the quarter grew 6%.")],
      items: [
        .keep("k1", around: ["chart"]),
        .spotlight("s1", at: "chart"),
        .callout("n1", at: "chart", text: "March is the dip"),
        .circle("g1", around: ["export"]),
      ],
      anchors: [:], spots: ["chart": chart, "export": export], widgets: [card], visible: visible, in: folder)

    // A walkthrough's scroll step: an arrow in the middle of the page, where a circle would mislead.
    let scroll = WalkStep(
      walkId: "w", step: 2, goal: "Merge it", marks: [ScreenMark(x: 14, y: 50, width: 972, height: 930)], waitFor: .scrollDown)
    paint(
      "canvas-walk-scroll", backdrop: [.window(top(20, 45, 1430, 880), "Pull request")], items: [], anchors: [:], spots: [:],
      widgets: [], marks: scroll.shownMarks, visible: visible, in: folder)

    // 3. Two headphones side by side, a quiet line for what they share and a note on the price.
    let a = top(634, 53, 400, 420), b = top(1050, 53, 400, 420)
    paint(
      "canvas-compare",
      backdrop: [.window(top(20, 60, 560, 700), "Safari"),
        .card(a, "Sony WH-1000XM6", "30 h battery · 250 g · $449"), .card(b, "Bose QC Ultra", "30 h battery · 254 g · $399")],
      items: [
        .connect("c1", from: "a", to: "b", style: .subtle, note: "same battery"),
        .callout("n1", at: "b", text: "$50 less"),
      ],
      anchors: ["a": a, "b": b], spots: [:], widgets: [a, b], visible: visible, in: folder)

    // 4. Three steps on the screen, numbered in order, as the voice reached the third.
    let file = top(120, 120, 90, 30), exportItem = top(330, 260, 120, 30), pdf = top(560, 420, 90, 30)
    paint(
      "canvas-order",
      backdrop: [.window(top(60, 60, 900, 640), "Pages"), .button(file, "File"), .button(exportItem, "Export…"),
        .button(pdf, "PDF")],
      items: [.order("o1", ["file", "export", "pdf"])],
      anchors: [:], spots: ["file": file, "export": exportItem, "pdf": pdf], widgets: [], visible: visible,
      shown: ["o1": 3], in: folder)
  }

  private enum Backdrop {
    case window(CGRect, String)
    case card(CGRect, String, String?)
    case tile(CGRect, String, Int)
    case chart(CGRect)
    case button(CGRect, String)
  }

  private static func paint(
    _ name: String, backdrop: [Backdrop], items: [CanvasItem], anchors: [String: CGRect], spots: [String: CGRect],
    widgets: [CGRect], marks: [ScreenMark] = [], visible: CGRect, shown: [String: Int] = [:], in folder: URL
  ) {
    let scale: CGFloat = 2
    let root = CALayer()
    root.isGeometryFlipped = true
    root.frame = CGRect(origin: .zero, size: air.size)
    let wallpaper = CAGradientLayer()
    wallpaper.frame = root.bounds
    wallpaper.colors = [CGColor(srgbRed: 0.30, green: 0.36, blue: 0.55, alpha: 1), CGColor(srgbRed: 0.68, green: 0.56, blue: 0.66, alpha: 1)]
    root.addSublayer(wallpaper)
    let flip = { (r: CGRect) in CGRect(x: r.minX, y: air.height - r.maxY, width: r.width, height: r.height) }
    func text(_ words: String, _ frame: CGRect, size: CGFloat, weight: NSFont.Weight = .regular, gray: CGFloat = 0.1) -> CATextLayer {
      let layer = CATextLayer()
      layer.frame = frame
      layer.contentsScale = scale
      layer.isWrapped = true
      layer.string = NSAttributedString(
        string: words,
        attributes: [.font: NSFont.systemFont(ofSize: size, weight: weight), .foregroundColor: NSColor(white: gray, alpha: 1)])
      return layer
    }
    for part in backdrop {
      switch part {
      case .window(let r, let app):
        let w = CALayer()
        w.frame = flip(r)
        w.backgroundColor = CGColor(gray: 0.98, alpha: 1)
        w.cornerRadius = 12
        w.borderWidth = 0.5
        w.borderColor = CGColor(gray: 0, alpha: 0.2)
        root.addSublayer(w)
        let bar = CALayer()
        bar.frame = CGRect(x: 0, y: 0, width: r.width, height: 40)
        bar.backgroundColor = CGColor(gray: 0.92, alpha: 1)
        w.addSublayer(bar)
        w.addSublayer(text(app, CGRect(x: 80, y: 11, width: 300, height: 20), size: 13, weight: .semibold, gray: 0.35))
        for i in 0..<14 {
          let line = CALayer()
          line.frame = CGRect(x: 32, y: 70 + CGFloat(i) * 30, width: min(r.width - 64, 480) - CGFloat((i * 37) % 120), height: 10)
          line.backgroundColor = CGColor(gray: 0.84, alpha: 1)
          line.cornerRadius = 5
          w.addSublayer(line)
        }
      case .card(let r, let title, let body):
        let c = CALayer()
        c.frame = flip(r)
        c.backgroundColor = CGColor(gray: 1, alpha: 0.96)
        c.cornerRadius = 18
        c.shadowOpacity = 0.25
        c.shadowRadius = 14
        c.shadowOffset = CGSize(width: 0, height: -4)
        root.addSublayer(c)
        c.addSublayer(text(title, CGRect(x: 18, y: 16, width: r.width - 36, height: 26), size: 19, weight: .semibold))
        if let body { c.addSublayer(text(body, CGRect(x: 18, y: 50, width: r.width - 36, height: 80), size: 15, gray: 0.35)) }
      case .tile(let r, let title, let color):
        let t = CAGradientLayer()
        t.frame = flip(r)
        t.cornerRadius = 12
        t.masksToBounds = true
        t.colors = color == 0
          ? [CGColor(srgbRed: 0.93, green: 0.62, blue: 0.45, alpha: 1), CGColor(srgbRed: 0.75, green: 0.36, blue: 0.32, alpha: 1)]
          : [CGColor(srgbRed: 0.35, green: 0.38, blue: 0.62, alpha: 1), CGColor(srgbRed: 0.14, green: 0.16, blue: 0.32, alpha: 1)]
        root.addSublayer(t)
        t.addSublayer(text(title, CGRect(x: 10, y: r.height - 30, width: r.width - 20, height: 22), size: 14, weight: .semibold, gray: 1))
      case .chart(let r):
        let c = CALayer()
        c.frame = flip(r)
        c.backgroundColor = CGColor(gray: 1, alpha: 1)
        c.borderWidth = 1
        c.borderColor = CGColor(gray: 0, alpha: 0.12)
        root.addSublayer(c)
        c.addSublayer(text("Revenue by month", CGRect(x: 16, y: 12, width: 300, height: 22), size: 15, weight: .semibold))
        let heights: [CGFloat] = [180, 205, 120, 215, 240, 250]
        for (i, h) in heights.enumerated() {
          let bar = CALayer()
          bar.frame = CGRect(x: 40 + CGFloat(i) * 84, y: r.height - 30 - h, width: 52, height: h)
          bar.backgroundColor = i == 2 ? CGColor(srgbRed: 0.95, green: 0.55, blue: 0.2, alpha: 1) : CGColor(srgbRed: 0.25, green: 0.5, blue: 0.9, alpha: 1)
          bar.cornerRadius = 4
          c.addSublayer(bar)
        }
      case .button(let r, let title):
        let btn = CALayer()
        btn.frame = flip(r)
        btn.backgroundColor = CGColor(srgbRed: 0.2, green: 0.45, blue: 0.95, alpha: 1)
        btn.cornerRadius = 7
        root.addSublayer(btn)
        btn.addSublayer(text(title, CGRect(x: 0, y: 6, width: r.width, height: 20), size: 14, weight: .semibold, gray: 1))
        (btn.sublayers?.last as? CATextLayer)?.alignmentMode = .center
      }
    }
    let starts = Dictionary(uniqueKeysWithValues: items.map { ($0.id, CFTimeInterval(0)) })
    // How long one redraw takes, as when a widget is dragged and the pen follows it every frame.
    let clock = ContinuousClock()
    let rounds = 200
    let spent = clock.measure {
      for _ in 0..<rounds {
        _ = CanvasPanel.compose(
          items: items, spots: spots, anchors: anchors, marks: [], startedAt: starts, shown: shown, screen: air,
          visible: visible, widgets: widgets, scale: scale, still: true)
      }
    }
    print("PERF \(name) redraw \(String(format: "%.3f", spent / .milliseconds(1) / Double(rounds))) ms")
    let picture = CanvasPanel.compose(
      items: items, spots: spots, anchors: anchors, marks: marks.map { ($0, screenRect(for: $0, in: air)) },
      startedAt: starts, shown: shown, screen: air, visible: visible,
      widgets: widgets, scale: scale, still: true)
    for layer in picture.layers { root.addSublayer(layer) }

    let width = Int(air.width * scale)
    let height = Int(air.height * scale)
    guard let context = CGContext(
      data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
      space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return print("SNAPSHOT-FAILED \(name)") }
    // render(in:) comes out upside down for a canvas whose 0,0 is the top left, so the picture is
    // turned over as it is drawn. On screen the window does this itself.
    context.translateBy(x: 0, y: CGFloat(height))
    context.scaleBy(x: scale, y: -scale)
    root.layoutIfNeeded()
    root.render(in: context)
    guard let image = context.makeImage(),
      let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])
    else { return print("SNAPSHOT-FAILED \(name)") }
    write(png, "\(name).png", in: folder)
  }

  /// Where a four-day trip's parts stand on a 13-inch MacBook Air, worked out by the same layout
  /// code the app uses. The heights are the ones measured on Jai's Mac for the Kyoto plan.
  private static var tripLayout: some View {
    let screen = CGRect(x: 0, y: 0, width: 1470, height: 956 - 33 - 80)  // minus menu bar and Dock
    var splitter = WidgetSplitter()
    _ = splitter.ingest("root = Stack([map, d1, d2, d3, d4, weather])")
    let parts: [(String, CGFloat)] = [("Map", 215), ("Day 1", 234), ("Day 2", 234), ("Day 3", 234), ("Day 4", 234), ("Weather", 160)]
    let groups = WidgetSplitter.slotGroups(["map", "d1", "d2", "d3", "d4", "weather"])
    let width = widgetWidth(.large, compact: true, in: screen)
    var boxes: [(String, CGRect)] = []
    var index = 0
    for (column, group) in groups.enumerated() {
      let height = group.indices.map { parts[index + $0].1 }.reduce(0, +) + CGFloat(group.count - 1) * 12
      let frame = columnFrame(column: readingColumn(slot: column, of: groups.count), size: CGSize(width: width, height: height), in: screen)
      var top = screen.maxY - frame.maxY  // flipped for drawing
      for _ in group {
        let (name, h) = parts[index]
        boxes.append((name, CGRect(x: frame.minX, y: top, width: frame.width, height: h)))
        top += h + 12
        index += 1
      }
    }
    return ZStack(alignment: .topLeading) {
      LinearGradient(colors: [Color(white: 0.16), Color(white: 0.05)], startPoint: .top, endPoint: .bottom)
      ForEach(boxes.indices, id: \.self) { i in
        let (name, box) = boxes[i]
        RoundedRectangle(cornerRadius: 18, style: .continuous)
          .fill(Color.white.opacity(0.9))
          .overlay(Text(name).font(.system(size: 22, weight: .semibold)).foregroundStyle(.black.opacity(0.7)))
          .frame(width: box.width, height: box.height)
          .offset(x: box.minX, y: box.minY)
      }
    }
    .frame(width: screen.width, height: screen.height)
  }

  /// The red pen round a button and an arrow at a link, on a made-up page.
  private static var penMarks: some View {
    let button = CGRect(x: 70, y: 70, width: 120, height: 36)
    let link = CGPoint(x: 330, y: 160)
    let ink = Color(red: 0.90, green: 0.16, blue: 0.14)
    let stroke = StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round)
    let line = { (points: [CGPoint]) in Path { $0.addLines(points) } }
    let (shaft, head) = PenStroke.arrow(from: CGPoint(x: link.x - 64, y: link.y - 52), to: link, seed: 9)
    return ZStack(alignment: .topLeading) {
      Color.white
      RoundedRectangle(cornerRadius: 8).fill(Color.blue).frame(width: button.width, height: button.height)
        .overlay(Text("Submit").font(.system(size: 14, weight: .semibold)).foregroundStyle(.white))
        .offset(x: button.minX, y: button.minY)
      Text("Read the terms").font(.system(size: 14)).foregroundStyle(.blue).underline()
        .offset(x: link.x - 20, y: link.y - 9)
      line(PenStroke.loop(around: button, squareness: 4, seed: 4)).stroke(ink, style: stroke)
      line(shaft).stroke(ink, style: stroke)
      line(head).stroke(ink, style: stroke)
    }
    .frame(width: 480, height: 230)
  }

  private static func minutesAgo(_ minutes: Double) -> String {
    Date().addingTimeInterval(-minutes * 60).formatted(.iso8601)
  }

  private static var sampleRobots: [JobView] {
    [
      JobView(
        id: "a", robot: "Nova", name: "Find a 27 inch monitor", kind: .research, state: .question, color: 2,
        line: "Asks: which size?", question: JobQuestion(text: "Two fit your desk. Which size do you want?", options: ["27 inch", "32 inch"])),
      JobView(id: "b", robot: "Pixel", name: "Fix the login bug", kind: .coding, state: .running, color: 4, line: "Running the tests"),
      JobView(
        id: "c", robot: "Mochi", name: "Read the OpenUI docs", kind: .research, state: .done, color: 0, line: "Done in 3 min",
        summary: "OpenUI renders a reply as it streams.", buttons: [.dismiss]),
      JobView(id: "d", robot: "Bolt", name: "Compare two flights", kind: .research, state: .failed, color: 3, line: "Couldn't reach the airline"),
      JobView(id: "e", robot: "Juno", name: "Tidy the desktop", kind: .research, state: .queued, color: 4, line: "Waiting for a free slot"),
    ]
  }

  /// A plain desktop behind the part, so its glow and shadow show as they would on a real screen.
  /// Render a complete sample workflow without running apps, contacting a
  /// service, saving a timer or writing anything to Calendar or Notes.
  private static func renderDesignReview(to folder:URL) {
    let local = LocalCommands()
    local.holdAvailable = true
    func shot(_ name:String, task:MacTaskView? = nil, draft:DraftView? = nil) {
      let model = DockModel()
      model.stage = .home
      model.local = local
      model.macTask = task
      model.dictation = draft
      saveNative(StageView(model:model, actions:DockActions(), still:true)
        .environment(\.isStill,true).frame(width:640),"film-" + name,in:folder)
    }
    shot("home")
    local.query = "Open Brave and search for accessible color palettes, then open Calculator, put both windows side by side and start a 20-minute focus timer"
    shot("ask")
    local.query = ""
    let steps: [MacTaskView.StepRow] = [
      .init(app:"Brave Browser",action:"Search DuckDuckGo for “accessible color palettes”",icon:NSWorkspace.shared.icon(forFile:"/Applications/Brave Browser.app")),
      .init(app:"Calculator",action:"Open app",icon:NSWorkspace.shared.icon(forFile:"/System/Applications/Calculator.app"))
    ]
    shot("review",task:MacTaskView(title:"Share this request with Sarvam and run it?",button:"Check and run",
      rows:steps,arrangeWindows:true,focusMinutes:20))
    shot("checking",task:MacTaskView(title:"Checking the steps with Sarvam…"))
    shot("brave",task:MacTaskView(title:"Typing in Brave Browser…",progress:.init(index:1,total:4,row:steps[0])))
    shot("calculator",task:MacTaskView(title:"Opening Calculator…",progress:.init(index:2,total:4,row:steps[1])))
    shot("tile",task:MacTaskView(title:"Arranging windows…",progress:.init(index:3,total:4)))
    let timer = FocusTimer()
    timer.apply(.focus(20))
    local.focusTimer = timer
    shot("focus")
    timer.apply(.pause)
    shot("paused")
    timer.apply(.stop)
    local.focusTimer = nil
    shot("meeting",task:MacTaskView(title:"Calendar and Reminders",
      detail:"Design review\n8 Jan 2027, 3:00 PM to 4:00 PM\n\nCheck contrast\nRemind me on 8 Jan 2027, 2:35 PM",
      button:"Create event and reminder"))
    shot("dictating",draft:DraftView(phase:.listening,width:DashboardPlacement.width))
    shot("draft",draft:DraftView(phase:.review("Show the original palette first. Then compare the accessible version.","Notes",false),width:DashboardPlacement.width))
  }

  private struct Desktop<Content: View>: View {
    @ViewBuilder let content: Content
    var body: some View {
      content
        .padding(.bottom, 24)
        .background(
          LinearGradient(colors: [Color(red: 0.34, green: 0.40, blue: 0.52), Color(red: 0.7, green: 0.78, blue: 0.84)], startPoint: .top, endPoint: .bottom))
    }
  }

  // SwiftUI's ImageRenderer replaces menus and AppKit drag regions with warning tiles.
  private static func saveNative(_ view: some View, _ name: String, in folder: URL) {
    let host = NSHostingView(rootView: view)
    let size = host.fittingSize
    let window = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: false)
    window.contentView = host
    host.layoutSubtreeIfNeeded()
    guard let bitmap = host.bitmapImageRepForCachingDisplay(in: host.bounds) else { return print("SNAPSHOT-FAILED \(name)") }
    host.cacheDisplay(in: host.bounds, to: bitmap)
    guard let png = bitmap.representation(using: .png, properties: [:]) else { return print("SNAPSHOT-FAILED \(name)") }
    write(png, "\(name).png", in: folder)
  }

  private static func save(_ view: some View, _ name: String, in folder: URL) {
    let renderer = ImageRenderer(content: view)
    renderer.scale = 2
    guard let image = renderer.cgImage else { return print("SNAPSHOT-FAILED \(name)") }
    let bitmap = NSBitmapImageRep(cgImage: image)
    guard let png = bitmap.representation(using: .png, properties: [:]) else { return print("SNAPSHOT-FAILED \(name)") }
    write(png, "\(name).png", in: folder)
  }

  /// Saves the picture, and prints it to the build's log too (see the top of this file).
  static func write(_ png: Data, _ file: String, in folder: URL) {
    try? png.write(to: folder.appending(path: file))
    print("SNAPSHOT-BEGIN \(file)")
    let text = png.base64EncodedString()
    var start = text.startIndex
    while start < text.endIndex {
      let end = text.index(start, offsetBy: 8000, limitedBy: text.endIndex) ?? text.endIndex
      print("SNAPSHOT \(text[start..<end])")
      start = end
    }
    print("SNAPSHOT-END")
  }
}
