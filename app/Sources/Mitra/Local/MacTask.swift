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
          let accepted = await NativeMenu.select(command,in:app,url:url)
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
      let ok = await snapshot.perform(index,step:action,goal:plan.goal,blocked:settings.blockedIDs)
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
                       confirm: (() -> Void)? = nil) -> UUID {
    timeout?.cancel()
    generation = UUID()
    let id = generation
    approval = confirm
    presentation = MacTaskView(title:title,detail:detail,button:button,closing:closing,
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
  let title: String
  var detail: String?
  var button: String?
  var closing = false
  var stop: () -> Void = {}
  var approve: () -> Void = {}
  var enabled: () -> Bool = { true }
  var body: some View {
    HStack(spacing: 16) {
      ViewThatFits(in: .vertical) {
        message
        ScrollView { message }.frame(height: 185)
      }.frame(maxHeight: 185, alignment: .leading).fixedSize(horizontal: false, vertical: true)
      if let button {
        Button(action: approve) {
          Text(button).font(.system(size: 14, weight: .medium)).foregroundStyle(MitraMark.surface)
            .padding(.horizontal, 15).frame(height: 36)
            .background(MitraMark.accent, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .contentShape(Rectangle())
        }.buttonStyle(.plain).fixedSize().disabled(!enabled()).opacity(enabled() ? 1 : 0.55)
      }
    }
    .foregroundStyle(.white)
    .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 18)
    .frame(maxWidth: .infinity, minHeight: 82, alignment: .leading)
    .preferredColorScheme(.dark)
  }
  private var message: some View {
    VStack(alignment:.leading,spacing:5) {
      Text(verbatim:title).font(.system(size:17,weight:.medium))
      if let detail { Text(verbatim:detail).font(.system(size:13)).foregroundStyle(.white.opacity(0.77)) }
    }.frame(maxWidth:.infinity,alignment:.leading).fixedSize(horizontal:false,vertical:true)
  }
}
