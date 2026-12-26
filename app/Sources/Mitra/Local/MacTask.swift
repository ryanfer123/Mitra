import AppKit
import MitraCore
import SwiftUI

@MainActor final class MacTask {
  private var panel: DraftPanel?
  private var job: Task<Void,Never>?
  private var timeout: Task<Void,Never>?
  private var approval: (() -> Void)?
  private var generation = UUID()
  private var plan = MacPlan(goal:"")
  private var settings: SettingsStore?
  var changed: () -> Void = {}
  var active: Bool { panel != nil }

  func start(_ goal: String, settings: SettingsStore) {
    guard !active else { return }
    plan = MacPlan(goal:goal)
    self.settings = settings
    panel = DraftPanel(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
    changed()
    let names = MacPlan.apps.keys.filter { goal.range(of:"(?i)\\b"+$0+"\\b",options:.regularExpression) != nil }.sorted()
    guard !names.isEmpty else {
      return finish("Name an app in your request. Try Calculator, Calendar, Clock, Maps, Notes, Reminders or TextEdit.")
    }
    guard names.allSatisfy({ MacPlan.allowed(MacPlan.apps[$0]!,excluding:settings.blockedIDs) != nil }) else {
      return finish("One of those apps is hidden from Mitra.")
    }
    guard settings.keys.sarvam?.isEmpty == false else { return finish("Connect Sarvam in Settings → Accounts to use Mac controls.") }
    guard AXIsProcessTrusted() else {
      return finish("Enable Mitra in System Settings → Privacy & Security → Accessibility, then try again.")
    }
    if settings.macApproval == .full {
      next()
      return
    }
    let reminder = settings.macApproval == .ask ? "Review each action before it runs." : "Mitra can open apps and navigate views."
    display(goal,detail:"Share this request and visible control labels from \(names.joined(separator:", ")) with Sarvam? \(reminder)",
      button:"Share and plan") { [weak self] in self?.next() }
  }

  func cancel() {
    generation = UUID()
    approval = nil
    job?.cancel()
    job = nil
    timeout?.cancel()
    timeout = nil
    panel?.orderOut(nil)
    panel = nil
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
    display("Checking the next step…")
    guard let snapshot = MacControls.snapshot(goal:plan.goal, blocked:settings.blockedIDs) else {
      return finish("Couldn’t find a supported window. Open the app and try again.")
    }
    let id = generation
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
        guard (response as? HTTPURLResponse)?.statusCode == 200 else {
          return finish("Sarvam couldn’t plan the next step. Check your access and try again.")
        }
        switch try plan.decide(response:data,app:snapshot.app,choices:snapshot.choices) {
        case .finish: finish("No more steps. Check the result in \(snapshot.app).")
        case .stop: finish("Mitra couldn’t identify a safe next step.")
        case .perform(let index, let action):
          guard NSWorkspace.shared.frontmostApplication?.processIdentifier == snapshot.pid else {
            return finish("The active app changed. Start again in the intended app.")
          }
          if settings.macApproval.automatic(action) {
            display("Step \(number)\n" + action.preview,detail:action.text)
            let current = generation
            try? await Task.sleep(for:.milliseconds(850))
            guard current == generation, !Task.isCancelled, settings.macApproval.automatic(action) else { return }
            run(action,index:index,in:snapshot)
            return
          }
          let label = switch action.choice.kind { case .type: "Type text"; case .press: "Click button"; case .open: "Open app" }
          display("Step \(number)\n" + action.preview,detail:action.text,button:label) { [weak self] in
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
    let id = generation
    display(action.preview)
    job = Task { [weak self] in
      guard let self, id == generation, let settings, !Task.isCancelled else { return }
      let ok = await snapshot.perform(index,step:action,goal:plan.goal,blocked:settings.blockedIDs)
      guard id == generation, !Task.isCancelled else { return }
      guard ok else { return finish("Couldn’t verify this step. Check the app before trying again.") }
      plan.record(action)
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

  private func display(_ title: String, detail: String? = nil, button: String? = nil, closing: Bool = false,
                       confirm: (() -> Void)? = nil) {
    timeout?.cancel()
    generation = UUID()
    let id = generation
    approval = confirm
    panel?.showAtNotch(title:"Mitra Mac controls") { width in
      MacTaskView(title:title,detail:detail,button:button,closing:closing,width:width,
        stop:{ [weak self] in self?.cancel() },
        approve:{ [weak self] in
          guard let self, generation == id, let action = approval else { return }
          approval = nil
          action()
        })
    }
    timeout = Task { [weak self] in
      try? await Task.sleep(for:.seconds(closing ? 10 : 45))
      if !Task.isCancelled, self?.generation == id { self?.cancel() }
    }
  }
}

struct MacTaskView: View {
  let title: String
  var detail: String?
  var button: String?
  var closing = false
  var width: CGFloat = 490
  var stop: () -> Void = {}
  var approve: () -> Void = {}
  var body: some View {
    VStack(alignment:.leading,spacing:12) {
      ViewThatFits(in:.vertical) {
        message
        ScrollView { message }.frame(height:185)
      }.frame(maxHeight:185,alignment:.leading).fixedSize(horizontal:false,vertical:true)
      HStack(spacing:16) {
        Button(closing ? "Close" : "Stop",action:stop).frame(minHeight:34)
        Spacer()
        if let button {
          Button(action:approve) {
            Text(button).fontWeight(.medium).foregroundStyle(.black)
              .padding(.horizontal,14).frame(height:34)
              .background(Color(red:0.73,green:0.82,blue:1),in:RoundedRectangle(cornerRadius:9))
              .contentShape(Rectangle())
          }
        }
      }
    }
    .buttonStyle(.plain).font(.system(size:15))
    .padding(.horizontal,20).padding(.vertical,14)
    .frame(width:width,alignment:.leading)
    .foregroundStyle(.white)
    .background(.black,in:UnevenRoundedRectangle(bottomLeadingRadius:17,bottomTrailingRadius:17))
    .preferredColorScheme(.dark)
  }
  private var message: some View {
    VStack(alignment:.leading,spacing:8) {
      Text(verbatim:title).font(.system(size:17,weight:.medium))
      if let detail { Text(verbatim:detail).foregroundStyle(.white.opacity(0.85)) }
    }.frame(maxWidth:.infinity,alignment:.leading).fixedSize(horizontal:false,vertical:true)
  }
}
