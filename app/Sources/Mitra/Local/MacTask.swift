import AppKit
import MitraCore
import SwiftUI

@MainActor final class MacTask {
  private(set) var presentation: MacTaskView?
  private var job: Task<Void,Never>?
  private var timeout: Task<Void,Never>?
  private var approval: (() -> Void)?
  private var generation = UUID()
  private var plan = MacPlan(goal:"")
  private var settings: SettingsStore?
  var changed: () -> Void = {}
  private let timing = TurnTiming()
  private var began = ContinuousClock.now
  var active: Bool { presentation != nil }

  func start(_ goal: String, settings: SettingsStore) {
    guard !active else { return }
    began = .now
    plan = MacPlan(goal:goal)
    self.settings = settings
    let names = MacPlan.apps.keys.filter { goal.range(of:"(?i)\\b"+$0+"\\b",options:.regularExpression) != nil }.sorted()
    guard !names.isEmpty else {
      return finish("Name an app in your request. Try Calculator, Calendar, Clock, Maps, Notes, Reminders or TextEdit.")
    }
    guard names.allSatisfy({ MacPlan.allowed(MacPlan.apps[$0]!,excluding:settings.blockedIDs) != nil }) else {
      return finish("One of those apps is hidden from Mitra.")
    }
    guard settings.keys.sarvam?.isEmpty == false else { return finish("Connect Sarvam in Settings → Accounts to use Mac controls.") }
    guard AXIsProcessTrusted() else {
      display("Allow Mitra to control apps", detail: "Enable Mitra in Accessibility, then repeat your request.",
              button: "Open Accessibility") { [weak self] in
        self?.cancel()
        Permissions.requestAccessibility()
      }
      return
    }
    if settings.macApproval == .full {
      next()
      return
    }
    if let tab = plan.clockTab {
      display("Open Clock and select \(tab)", detail:"Sarvam will receive this request and the tab name.",
              button:"Show " + tab) { [weak self] in self?.next() }
      return
    }
    let reminder = settings.macApproval == .ask ? "Review each action before it runs." : "Mitra can open apps and navigate views."
    display(goal,detail:"Sarvam will receive this request and visible control labels from \(names.joined(separator:", ")). \(reminder)",
      button:"Share and plan") { [weak self] in self?.next() }
  }

  func quitApp(_ name:String, settings:SettingsStore) {
    guard !active else { return }
    switch AppControl.quitTarget(name) {
    case .missing(let reason): finish(reason.text ?? "Name one open app.")
    case .found(let app):
      guard AppCatalog.permits(app.bundleIdentifier,excluding:settings.blockedIDs) else { return finish("Check hidden apps in Settings.") }
      let title = app.localizedName ?? name
      guard case .click(let ask) = permission(for:.quitApp(name:title)) else { return }
      display(ask.title,detail:ask.details,button:ask.button) { [weak self] in
        guard let self else { return }
        let token = self.display("Quitting " + title)
        self.job = Task { [weak self] in
          guard let self, generation == token, !Task.isCancelled else { return }
          let result = await AppControl.quit(app,hidden:{ settings.blockedIDs })
          guard generation == token, !Task.isCancelled else { return }
          if result.status == .done { cancel() }
          else { finish(result.text ?? "Couldn’t quit " + title + ".") }
        }
      }
    }
  }

  private static func resolver(_ settings:SettingsStore) -> (@MainActor ([SearchSelection.Option]) async -> Int?)? {
    guard settings.keys.sarvam?.isEmpty == false else { return nil }
    return { options in
      guard !Task.isCancelled, let key = settings.keys.sarvam, !key.isEmpty,
            var request = try? SearchSelection.request(options:options,model:settings.model) else { return nil }
      request.setValue(key,forHTTPHeaderField:"api-subscription-key")
      let config = URLSessionConfiguration.ephemeral
      config.urlCache = nil
      config.httpCookieStorage = nil
      config.timeoutIntervalForResource = 6
      let client = URLSession(configuration:config)
      defer { client.invalidateAndCancel() }
      guard let (data,response) = try? await client.data(for:request,delegate:NoMitraRedirect()),
            (response as? HTTPURLResponse)?.statusCode == 200 else { return nil }
      return SearchSelection.selected(data,count:options.count)
    }
  }

  func selectControl(_ request:NamedControl,settings:SettingsStore) {
    guard !active else { return }
    guard AXIsProcessTrusted() else {
      display("Allow Mitra to control apps",button:"Open Accessibility") { [weak self] in
        self?.cancel()
        Permissions.requestAccessibility()
      }
      return
    }
    let token = display("Checking the app…")
    job = Task { [weak self] in
      let apps = await AppControl.installed()
      guard let self, generation == token, !Task.isCancelled else { return }
      guard case .found(let url) = AppControl.findInstalled(request.app,in:apps),
            let bundle = Bundle(url:url)?.bundleIdentifier, !isTerminal(bundleID:bundle),
            bundle != Bundle.main.bundleIdentifier,
            AppCatalog.permits(bundle,excluding:settings.blockedIDs) else { return finish("Check the app name and hidden apps in Settings.") }
      let title = url.deletingPathExtension().lastPathComponent
      display("Select “\(request.destination)” in \(title)?",button:"Open and select") { [weak self] in
        guard let self else { return }
        let id = self.display("Finding “\(request.destination)” in \(title)…")
        self.job = Task { [weak self] in
          guard let self, generation == id, !Task.isCancelled else { return }
          let message = await NamedControlTarget.select(request,in:url,settings:settings,hidden:{settings.blockedIDs})
          guard generation == id, !Task.isCancelled else { return }
          if let message { finish(message) }
          else { job = nil; cancel() }
        }
      }
    }
  }

  func searchApp(_ name:String, query:String, settings:SettingsStore) {
    guard !active else { return }
    let token = display("Finding the app…")
    job = Task { [weak self] in
      let apps = await AppControl.installed()
      guard let self, generation == token, !Task.isCancelled else { return }
      guard case .found(let url) = AppControl.findInstalled(name,in:apps),
            let bundle = Bundle(url:url)?.bundleIdentifier else { return finish("Check the app name and try again.") }
      guard AppCatalog.permits(bundle,excluding:settings.blockedIDs), !isTerminal(bundleID:bundle),
            bundle != Bundle.main.bundleIdentifier else { return finish("This app is unavailable for search.") }
      let title = url.deletingPathExtension().lastPathComponent
      let web = AppSurface.browser(url)
      guard AXIsProcessTrusted() else {
        display("Allow Mitra to control apps",button:"Open Accessibility") { [weak self] in
          self?.cancel()
          Permissions.requestAccessibility()
        }
        return
      }
      let run = { [weak self] in
        guard let self else { return }
        let id = self.display("Opening " + title)
        self.job = Task { [weak self] in
          guard let self, generation == id, !Task.isCancelled else { return }
          let message = await AppSurface.search(query,in:url,web:web,settings:settings,hidden:{settings.blockedIDs},resolve:Self.resolver(settings)) { status in
            guard self.generation == id else { return }
            self.presentation?.title = status
            self.changed()
          }
          guard generation == id, !Task.isCancelled else { return }
          if let message { finish(message) }
          else { job = nil; cancel() }
        }
      }
      if web && settings.macApproval == .full { run() }
      else { display(web ? "Search DuckDuckGo in " + title + "?" : "Fill the search field in " + title + "?",
                     detail:query,button:web ? "Search" : "Fill search",confirm:run) }
    }
  }

  private struct StepTarget {
    let url:URL
    let bundle:String
    let action:WorkspaceSequence.Step.Action
    let web:Bool
    var title:String { url.deletingPathExtension().lastPathComponent }
  }

  var startFocus: ((Int) -> Bool)?

  func sequence(_ plan:WorkspaceSequence, settings:SettingsStore, completed:@escaping ([String])->Void) {
    guard !active else { return }
    guard AXIsProcessTrusted() else {
      display("Allow Mitra to control apps",button:"Open Accessibility") { [weak self] in
        self?.cancel()
        Permissions.requestAccessibility()
      }
      return
    }
    let token = display("Checking the apps…")
    job = Task { [weak self] in
      let catalog = await AppControl.installed()
      guard let self, generation == token, !Task.isCancelled else { return }
      var targets = [StepTarget]()
      var identifiers = Set<String>()
      for step in plan.steps {
        guard case .found(let url) = AppControl.findInstalled(step.app,in:catalog),
              let bundle = Bundle(url:url)?.bundleIdentifier,
              bundle != Bundle.main.bundleIdentifier, !isTerminal(bundleID:bundle),
              AppCatalog.permits(bundle,excluding:settings.blockedIDs),
              identifiers.insert(bundle.lowercased()).inserted else {
          return finish("Check that each app is installed, available and named only once.")
        }
        let web = AppSurface.browser(url)
        if case .select = step.action, web || !NamedControl.permits(bundleID:bundle) {
          return finish("This app doesn’t support tab selection.")
        }
        targets.append(.init(url:url,bundle:bundle,action:step.action,web:web))
      }
      self.review(plan,targets:targets,settings:settings,reviewMode:.standard,completed:completed)
    }
  }

  private enum ReviewMode { case standard, local, offline }
  private struct LocalReview { let choose: () -> Void }

  private func review(_ plan:WorkspaceSequence, targets:[StepTarget], settings:SettingsStore,
                      reviewMode:ReviewMode, completed:@escaping ([String])->Void) {
    let check = reviewMode == .standard && settings.keys.sarvam?.isEmpty == false
    let rows = targets.map { target in
      let action: String
      switch target.action {
      case .open: action = "Open app"
      case .select(let control): action = "Select “" + control.destination + "”"
      case .search(let text): action = (target.web ? "Search DuckDuckGo for “" : "Search for “") + text + "”"
      }
      return MacTaskView.StepRow(app:target.title, action:action,
                            icon:NSWorkspace.shared.icon(forFile:target.url.path))
    }
    let title = switch reviewMode {
    case .offline: "Sarvam is unavailable. Run without Sarvam?"
    case .local: "Run these steps without Sarvam?"
    case .standard: check ? "Share this request with Sarvam and run it?" : "Run these steps?"
    }
    // Choose local review before sending anything. A rejected remote check
    // ends its task and cannot transition to local execution.
    var localReview: LocalReview?
    if check {
      localReview = LocalReview { [weak self] in
        self?.review(plan,targets:targets,settings:settings,reviewMode:.local,completed:completed)
      }
    }
    display(title,button:check ? "Check and run" : "Run steps",rows:rows,arrangeWindows:plan.tile,
            focusMinutes:plan.focusMinutes,localReview:localReview) { [weak self] in
      guard let self else { return }
      let id = self.display(check ? "Checking the steps with Sarvam…" : "Starting steps…")
      self.job = Task { [weak self] in
        guard let self, generation == id, !Task.isCancelled else { return }
        let start = ContinuousClock.now
        if check {
          guard let key = settings.keys.sarvam, !key.isEmpty else { return finish("Check your Sarvam account.") }
          do {
            var request = try plan.request(model:settings.model)
            request.setValue(key,forHTTPHeaderField:"api-subscription-key")
            let config = URLSessionConfiguration.ephemeral
            config.urlCache = nil
            config.httpCookieStorage = nil
            config.timeoutIntervalForResource = 15
            let client = URLSession(configuration:config)
            defer { client.invalidateAndCancel() }
            let (data,response) = try await client.data(for:request,delegate:NoMitraRedirect())
            guard generation == id, !Task.isCancelled else { return }
            guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
            let verdict = plan.verification(data)
            timing.cowork(0,action:"sequence_" + verdict.rawValue,since:start)
            switch verdict {
            case .verified: break
            case .declined, .mismatch:
              return finish("Sarvam didn’t confirm the plan. No steps ran. Try one app at a time.")
            case .incomplete, .malformed:
              return finish("Sarvam returned an incomplete answer. No steps ran. Try again.")
            }
          } catch {
            guard generation == id, !Task.isCancelled else { return }
            timing.cowork(0,action:"sequence_unavailable",since:start)
            return review(plan,targets:targets,settings:settings,reviewMode:.offline,completed:completed)
          }
        }
        @MainActor func available(_ target: StepTarget) -> Bool {
          AXIsProcessTrusted() && Bundle(url:target.url)?.bundleIdentifier == target.bundle &&
            AppCatalog.permits(target.bundle,excluding:settings.blockedIDs)
        }
        let unavailable = "App access changed. Stopped the remaining steps."
        guard targets.allSatisfy({ available($0) }) else { return finish(unavailable) }
        for (index,target) in targets.enumerated() {
          guard generation == id, !Task.isCancelled else { return }
          guard available(target) else { return finish(unavailable) }
          let update:(String)->Void = { status in
            guard self.generation == id else { return }
            self.presentation?.title = status
            self.presentation?.progress = .init(index:index+1,total:plan.count,row:rows[index])
            self.changed()
          }
          update("Opening " + target.title + "…")
          let error: String?
          switch target.action {
          case .search(let query):
            error = await AppSurface.search(query,in:target.url,web:target.web,settings:settings,hidden:{settings.blockedIDs},
                                            resolve:check ? Self.resolver(settings) : nil,progress:update)
          case .open:
            let result = await AppControl.open(target.url,hidden:{settings.blockedIDs})
            error = result.status == .done ? nil : result.text ?? "Couldn’t open the app."
          case .select(let control):
            update("Selecting “" + control.destination + "”…")
            error = await NamedControlTarget.select(control,in:target.url,settings:settings,hidden:{settings.blockedIDs})
          }
          guard generation == id, !Task.isCancelled else { return }
          if let error { return finish("Step \(index + 1) of \(plan.count) in \(target.title). " + error) }
        }
        if plan.tile {
          guard targets.allSatisfy({ available($0) }) else { return finish(unavailable) }
          presentation?.title = "Arranging windows…"
          presentation?.progress = .init(index:targets.count+1,total:plan.count)
          changed()
          let result = await WindowMover.arrangePair(targets.map(\.url),hiddenApps:{settings.blockedIDs})
          guard generation == id, !Task.isCancelled else { return }
          guard result.status == .done else { return finish(result.text ?? "Couldn’t arrange both windows.") }
        }
        if let minutes = plan.focusMinutes {
          guard targets.allSatisfy({ available($0) }) else { return finish(unavailable) }
          presentation?.title = "Starting the focus timer…"
          presentation?.progress = .init(index:plan.count,total:plan.count)
          changed()
          guard generation == id, !Task.isCancelled else { return }
          guard startFocus?(minutes) == true else { return finish("The apps are ready. A focus timer is already running.") }
        }
        timing.cowork(targets.count,action:"sequence_finished",since:start)
        completed(targets.map(\.title))
        job = nil
        cancel()
      }
    }
  }

  /// A direct menu request needs neither a screenshot nor an uploaded control list.
  func navigate(_ name:String, command:AppNavigation, settings:SettingsStore) {
    guard !active else { return }
    let id = display("Finding the app…")
    job = Task { [weak self] in
      let apps = await AppControl.installed()
      guard let self, generation == id, !Task.isCancelled else { return }
      guard case .found(let url) = AppControl.findInstalled(name,in:apps),
            let bundle = Bundle(url:url)?.bundleIdentifier else { return finish("Check the app name and try again.") }
      guard !settings.blockedIDs.contains(where:{ $0.caseInsensitiveCompare(bundle) == .orderedSame }),
            !isTerminal(bundleID:bundle) else { return finish("This app is unavailable for menu control.") }
      guard AXIsProcessTrusted() else {
        display("Allow Mitra to control apps",button:"Open Accessibility") { [weak self] in
          self?.cancel()
          Permissions.requestAccessibility()
        }
        return
      }
      let title = url.deletingPathExtension().lastPathComponent
      let run: () -> Void = { [weak self] in
        guard let self else { return }
        let token = self.display("Opening " + title)
        self.job = Task { [weak self] in
          guard let self, generation == token, !Task.isCancelled,
                !settings.blockedIDs.contains(where:{ $0.caseInsensitiveCompare(bundle) == .orderedSame }) else { return }
          let app = try? await NSWorkspace.shared.openApplication(at:url,configuration:.init())
          guard generation == token, !Task.isCancelled else { return }
          guard let app else { return finish("Couldn’t open " + title + ".") }
          let accepted = await NativeMenu.select(command,in:app,url:url,hidden:{settings.blockedIDs})
          guard generation == token, !Task.isCancelled else { return }
          if accepted { cancel() }
          else { finish("Couldn’t select " + command.rawValue + " in " + title + ".") }
        }
      }
      if settings.macApproval == .full { run() }
      else { display(title,detail:command.rawValue,button:"Open and select",confirm:run) }
    }
  }

  func cancel() {
    if job != nil { MitraPointer.shared.hide() }
    generation = UUID()
    approval = nil
    job?.cancel()
    job = nil
    timeout?.cancel()
    timeout = nil
    presentation = nil
    settings = nil
    plan = MacPlan(goal:"")
    changed()
  }

  private func finish(_ message: String) {
    display(message,closing:true)
    plan = MacPlan(goal:"")
    settings = nil
  }

  private func next() {
    guard let settings, let key = settings.keys.sarvam, !key.isEmpty, AXIsProcessTrusted() else {
      return finish("Check Sarvam and Accessibility access.")
    }
    let number = plan.completed.count + 1
    let id = display("Checking the next step…")
    guard let snapshot = MacControls.snapshot(goal:plan.goal, blocked:settings.blockedIDs) else {
      return finish("Couldn’t find a supported window. Open the app and try again.")
    }
    if let tab = plan.clockTab, snapshot.app == "Clock" {
      guard snapshot.choices == [.init(.press,tab)] else {
        return finish("Couldn’t find the \(tab) tab in Clock.")
      }
      if snapshot.clockSelection == true {
        timing.cowork(plan.completed.count, action:"verified", since:began)
        return finish("\(tab) is open in Clock.")
      }
    }
    job = Task { [weak self] in
      guard let self, id == generation, !Task.isCancelled else { return }
      do {
        var request = try plan.request(app:snapshot.app,choices:snapshot.choices,model:settings.model)
        request.setValue("Bearer " + key,forHTTPHeaderField:"Authorization")
        let config = URLSessionConfiguration.ephemeral
        config.urlCache = nil
        config.httpCookieStorage = nil
        config.timeoutIntervalForResource = 20
        let client = URLSession(configuration:config)
        defer { client.invalidateAndCancel() }
        let (data,response) = try await client.data(for:request,delegate:NoMitraRedirect())
        guard id == generation, !Task.isCancelled else { return }
        switch (response as? HTTPURLResponse)?.statusCode {
        case 200: break
        case 401, 403: return finish("Check your Sarvam access in Settings → Accounts.")
        case 402: return finish("Your Sarvam account needs more credits.")
        case 429: return finish("Sarvam is busy. Try again shortly.")
        default: return finish("Sarvam couldn’t plan this step. Try again.")
        }
        switch try plan.decide(response:data,app:snapshot.app,choices:snapshot.choices) {
        case .finish:
          guard plan.clockTab == nil else { return finish("Clock hasn’t switched tabs.") }
          timing.cowork(plan.completed.count, action: "finished", since: began)
          finish("Check the result in \(snapshot.app).")
        case .stop: finish("Mitra couldn’t identify a safe next step.")
        case .perform(let index, let action):
          guard NSWorkspace.shared.frontmostApplication?.processIdentifier == snapshot.pid else {
            return finish("The active app changed. Start again in the intended app.")
          }
          // The named navigation pair was approved together. MacPlan.decide
          // accepts only opening Clock and pressing this exact toolbar tab.
          if plan.clockTab != nil {
            run(action,index:index,in:snapshot)
            return
          }
          if settings.macApproval.automatic(action) {
            let current = display("Step \(number)\n" + action.preview,detail:action.text)
            try? await Task.sleep(for:.milliseconds(850))
            guard current == generation, !Task.isCancelled, settings.macApproval.automatic(action) else { return }
            run(action,index:index,in:snapshot)
            return
          }
          let label = switch action.choice.kind {
          case .type: "Type text"
          case .press: "Click button"
          case .open: "Open " + action.choice.label
          }
          display(action.choice.kind == .open ? plan.goal : action.preview, detail:action.text, button:label) { [weak self] in
            self?.run(action,index:index,in:snapshot)
          }
        }
      } catch {
        guard id == generation, !Task.isCancelled else { return }
        if error as? MacPlan.Issue == .limit { finish("Stopped after eight steps. Check the result before continuing.") }
        else { finish("Couldn’t verify the next step. Try a more specific request.") }
      }
    }
  }

  private func run(_ action: MacPlan.Step, index: Int, in snapshot: MacControls) {
    // Rendering invalidates the previous approval. Bind work to the new panel.
    let id = display(action.preview)
    job = Task { [weak self] in
      guard let self, id == generation, let settings, !Task.isCancelled else { return }
      let ok = await snapshot.perform(index,step:action,goal:plan.goal,blocked:{settings.blockedIDs})
      guard id == generation, !Task.isCancelled else { return }
      guard ok else { return finish("Couldn’t verify this step. Check the app before trying again.") }
      plan.record(action)
      timing.cowork(plan.completed.count, action: action.choice.kind.rawValue, since: began)
      if let tab = plan.clockTab {
        // Cold launches may need time to populate the toolbar. Warm launches
        // can continue immediately. Never issue a second press while waiting.
        let deadline = ContinuousClock.now + .seconds(2)
        while id == generation, !Task.isCancelled {
          guard let foreground = NSWorkspace.shared.frontmostApplication,
                let bundle = foreground.bundleIdentifier,
                MacPlan.allowed(bundle,excluding:settings.blockedIDs) == "Clock",
                action.choice.kind == .open || foreground.processIdentifier == snapshot.pid
          else { return finish("The active app changed. Mitra stopped.") }
          if let current = MacControls.snapshot(goal:plan.goal,blocked:settings.blockedIDs),
             current.pid == foreground.processIdentifier, current.app == "Clock" {
            if current.clockSelection == true {
              timing.cowork(plan.completed.count,action:"verified",since:began)
              return finish("\(tab) is open in Clock.")
            }
            if action.choice.kind == .open, current.choices == [.init(.press,tab)] {
              // Opening Clock and displaying this exact tab are one approved
              // operation. Re-read the window and bind the tab locally.
              guard let selection = plan.approvedClockSelection(choices:current.choices) else {
                return finish("Clock hasn’t switched tabs.")
              }
              run(selection,index:0,in:current)
              return
            }
          }
          guard ContinuousClock.now < deadline else {
            timing.cowork(plan.completed.count,action:action.choice.kind == .open ? "missing_tab" : "unverified",since:began)
            return finish("Couldn’t verify the \(tab) tab in Clock.")
          }
          try? await Task.sleep(for:.milliseconds(75))
        }
        return
      }
      try? await Task.sleep(for:.milliseconds(450))
      guard id == generation, !Task.isCancelled else { return }
      let foreground = NSWorkspace.shared.frontmostApplication
      if action.choice.kind == .open {
        guard let bundle = foreground?.bundleIdentifier, MacPlan.allowed(bundle,excluding:settings.blockedIDs) == action.choice.label
        else { return finish("The active app changed. Mitra stopped.") }
      } else if foreground?.processIdentifier != snapshot.pid {
        return finish("The active app changed. Mitra stopped.")
      }
      next()
    }
  }

  @discardableResult
  private func display(_ title: String, detail: String? = nil, button: String? = nil, closing: Bool = false,
                       rows: [MacTaskView.StepRow] = [], arrangeWindows: Bool = false, focusMinutes: Int? = nil,
                       localReview: LocalReview? = nil, confirm: (() -> Void)? = nil) -> UUID {
    timeout?.cancel()
    generation = UUID()
    let id = generation
    approval = confirm
    let localChoice: (() -> Void)? = localReview.map { option in
      { [weak self] in
        guard let self, generation == id, approval != nil else { return }
        approval = nil
        option.choose()
      }
    }
    presentation = MacTaskView(title:title,detail:detail,button:button,closing:closing,
      rows:rows,arrangeWindows:arrangeWindows,focusMinutes:focusMinutes,chooseLocal:localChoice,
      stop:{ [weak self] in
        guard self?.generation == id else { return }
        self?.cancel()
      },
      approve:{ [weak self] in
        guard let self, generation == id, let action = approval else { return }
        approval = nil
        action()
      })
    changed()
    timeout = Task { [weak self] in
      try? await Task.sleep(for:.seconds(closing ? 10 : 45))
      if !Task.isCancelled, self?.generation == id { self?.cancel() }
    }
    return id
  }
}

struct MacTaskView: View {
  struct StepRow {
    let app: String
    let action: String
    let icon: NSImage
  }
  struct ProgressStep {
    let index: Int
    let total: Int
    var row: StepRow? = nil
  }

  var title: String
  var detail: String?
  var button: String?
  var closing = false
  var rows: [StepRow] = []
  var arrangeWindows = false
  var focusMinutes: Int?
  var chooseLocal: (() -> Void)?
  var progress: ProgressStep?
  var stop: () -> Void = {}
  var approve: () -> Void = {}
  var enabled: () -> Bool = { true }

  var body: some View {
    Group {
      if !rows.isEmpty {
        review
      } else if let progress {
        running(progress)
      } else {
        HStack(spacing: 16) {
          bounded { message }
          action
        }
      }
    }
    .foregroundStyle(.white)
    .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 18)
    .frame(maxWidth: .infinity, minHeight: 82, alignment: .leading)
    .preferredColorScheme(.dark)
  }

  @ViewBuilder private var action: some View {
    if let button {
      Button(action: approve) {
        Text(verbatim:button).font(.system(size: 14, weight: .medium)).foregroundStyle(MitraMark.surface)
          .padding(.horizontal, 15).frame(minHeight: 36)
          .background(MitraMark.accent, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
          .contentShape(Rectangle())
      }.buttonStyle(.plain).fixedSize().disabled(!enabled()).opacity(enabled() ? 1 : 0.55)
    }
  }

  // Keep confirmation and Stop within reach even when a long query wraps.
  private func bounded<Content: View>(@ViewBuilder content: () -> Content) -> some View {
    ViewThatFits(in: .vertical) {
      content().fixedSize(horizontal:false,vertical:true)
      ScrollView { content() }.frame(height:185).scrollIndicators(.visible)
    }
    .frame(maxWidth:.infinity,maxHeight:185,alignment:.leading)
    .fixedSize(horizontal:false,vertical:true)
  }

  private var review: some View {
    VStack(alignment:.leading,spacing:14) {
      ViewThatFits(in:.horizontal) {
        HStack(spacing:16) { heading.fixedSize(); Spacer(minLength:0); action }
        VStack(alignment:.leading,spacing:10) { heading; action }
      }
      bounded {
        VStack(alignment:.leading,spacing:12) {
          ForEach(rows.indices,id:\.self) { index in
            let row = rows[index]
            HStack(alignment:.top,spacing:10) {
              appIcon(row)
              VStack(alignment:.leading,spacing:2) {
                Text(verbatim:row.app).font(.system(size:13,weight:.medium))
                  .foregroundStyle(.white.opacity(0.78))
                Text(verbatim:row.action).font(.system(size:15))
                  .fixedSize(horizontal:false,vertical:true)
              }
            }
            .frame(maxWidth:.infinity,alignment:.leading)
            .accessibilityElement(children:.combine)
          }
        }
      }
      if arrangeWindows || focusMinutes != nil {
        VStack(alignment:.leading,spacing:4) {
          if arrangeWindows { Text("Arrange both windows side by side") }
          if let minutes = focusMinutes { Text("Start a \(minutes)-minute focus timer") }
        }.font(.system(size:14))
      }
      if let chooseLocal {
        Button("Review without Sarvam",action:chooseLocal)
          .buttonStyle(.plain).foregroundStyle(MitraMark.accent)
          .font(.system(size:14,weight:.medium))
      }
    }
  }

  private func appIcon(_ row:StepRow) -> some View {
    Image(nsImage:row.icon).resizable().scaledToFit().frame(width:36,height:36)
      .accessibilityHidden(true)
  }

  private func running(_ step:ProgressStep) -> some View {
    HStack(spacing:10) {
      if let row = step.row { appIcon(row) }
      VStack(alignment:.leading,spacing:3) {
        heading
        if let row = step.row, !title.contains(row.app) {
          Text(verbatim:row.app).font(.system(size:13)).foregroundStyle(.white.opacity(0.78))
        }
      }
      Spacer(minLength:0)
      Text("Step \(step.index) of \(step.total)")
        .font(.system(size:13,weight:.medium)).monospacedDigit().foregroundStyle(MitraMark.accent)
        .fixedSize()
    }
    .frame(minHeight:44,alignment:.leading)
    .accessibilityElement(children:.combine)
  }

  private var heading: some View {
    Text(verbatim:title).font(.system(size:17,weight:.medium))
      .fixedSize(horizontal:false,vertical:true).accessibilityAddTraits(.isHeader)
  }

  private var message: some View {
    VStack(alignment:.leading,spacing:5) {
      heading
      if let detail { Text(verbatim:detail).font(.system(size:13)).foregroundStyle(.white.opacity(0.77)) }
    }.frame(maxWidth:.infinity,alignment:.leading).fixedSize(horizontal:false,vertical:true)
  }
}
