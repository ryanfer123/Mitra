import AppKit
import SwiftUI
import MitraCore

@MainActor @Observable final class FocusTimer {
  private(set) var session = FocusSession.idle
  @ObservationIgnored private var alarm: Task<Void,Never>?
  @ObservationIgnored private var defaults: UserDefaults?
  var changed: () -> Void = {}
  private static let key = "MitraFocusSession"
  func restore() {
    defaults = .standard
    if let data = defaults?.data(forKey: Self.key), let value = try? JSONDecoder().decode(FocusSession.self,from:data) {
      session = value
      if case .running(let end) = value, end.timeIntervalSinceNow < -60 { session = .idle }
      apply(nil)
    }
  }

  func apply(_ command: DesktopRequest?) {
    let old = session
    session.update(command,at:Date())
    if old != session {
      defaults?.set(try? JSONEncoder().encode(session),forKey:Self.key)
      changed()
    }
    alarm?.cancel()
    guard case .running = session else { return }
    let seconds = session.seconds(at:Date())
    alarm = Task { [weak self] in
      try? await Task.sleep(for:.seconds(seconds))
      guard !Task.isCancelled else { return }
      self?.apply(nil)
    }
  }
}

struct FocusIndicator: View {
  let session: FocusSession
  let date: Date
  var body: some View {
    let left = session.seconds(at: date)
    HStack(spacing: 5) {
      if session == .finished {
        Text("Done")
      } else {
        if case .paused = session { Image(systemName: "pause.fill").imageScale(.small) }
        Text(String(format:"%d:%02d",left / 60,left % 60)).monospacedDigit()
      }
    }
    .font(.system(size:13,weight:.medium))
    .foregroundStyle(.white)
    .frame(maxWidth:.infinity,maxHeight:.infinity)
    .background(.black)
    .accessibilityLabel(session == .finished ? "Focus complete" : "Focus timer, \(left) seconds remaining")
  }
}

@MainActor final class FocusPanel: NSPanel {
  private let timer: FocusTimer
  init(timer: FocusTimer) {
    self.timer = timer
    super.init(contentRect:.zero,styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
    isReleasedWhenClosed = false
    isOpaque = false
    backgroundColor = .clear
    hidesOnDeactivate = false
    hasShadow = false
    level = NSWindow.Level(rawValue:NSWindow.Level.mainMenu.rawValue + 3)
    collectionBehavior = [.canJoinAllSpaces,.fullScreenAuxiliary,.ignoresCycle]
    contentView = FirstClickHostingView(rootView:
      Button { [weak self] in self?.menuForTimer() } label: {
        TimelineView(.periodic(from: Date(), by: 1)) { tick in
          FocusIndicator(session:timer.session,date:tick.date)
        }
      }.buttonStyle(.plain).clipShape(UnevenRoundedRectangle(bottomLeadingRadius:8,bottomTrailingRadius:10))
        .help("Focus timer controls"))
  }
  override func constrainFrameRect(_ frameRect: NSRect, to screen: NSScreen?) -> NSRect { frameRect }
  func refresh(place: CGRect, visible: Bool, hasNotch: Bool) {
    guard visible, timer.session != .idle else { orderOut(nil); return }
    let x = hasNotch ? place.maxX - 4 : place.midX - 40
    let y = hasNotch ? place.minY : place.minY - 29
    let frame = CGRect(x:x,y:y,width:80,height:hasNotch ? place.height : 29)
    if self.frame != frame { setFrame(frame,display:true) }
    if !isVisible { orderFrontRegardless() }
  }
  private func menuForTimer() {
    let menu = NSMenu()
    if timer.session != .finished {
      menu.addItem(withTitle:timer.session.concentrating ? "Pause focus" : "Resume focus",
                   action:#selector(toggle),keyEquivalent:"").target = self
    }
    menu.addItem(withTitle:timer.session == .finished ? "Dismiss" : "End focus",action:#selector(stopTimer),keyEquivalent:"").target = self
    menu.popUp(positioning:nil,at:NSPoint(x:0,y:0),in:contentView)
  }
  @objc private func toggle() { timer.apply(timer.session.concentrating ? .pause : .resume) }
  @objc private func stopTimer() { timer.apply(.stop) }
}
