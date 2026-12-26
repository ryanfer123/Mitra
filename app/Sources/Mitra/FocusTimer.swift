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
  var compact = true
  var body: some View {
    let left = session.seconds(at: date)
    HStack(spacing: 5) {
      if session == .finished {
        Text(compact ? "Done" : "Focus complete")
      } else {
        if compact, case .paused = session { Image(systemName:"pause.fill").imageScale(.small) }
        Text(String(format:"%d:%02d",left / 60,left % 60)).monospacedDigit()
      }
    }
    .font(.system(size:compact ? 13 : 21, weight:.medium))
    .foregroundStyle(.white)
    .accessibilityLabel(session == .finished ? "Focus complete" : "\(left / 60) minutes, \(left % 60) seconds remaining")
  }
}

struct FocusControls: View {
  let timer: FocusTimer
  var body: some View {
    let running = timer.session.concentrating
    HStack(spacing: 12) {
      TimelineView(.periodic(from: Date(), by: 1)) { tick in
        FocusIndicator(session: timer.session, date: tick.date, compact: false)
      }
      if timer.session != .finished {
        Text(running ? "Focus" : "Focus paused").foregroundStyle(.white.opacity(0.75))
      }
      Spacer()
      if timer.session != .finished {
        Button(running ? "Pause" : "Resume") { timer.apply(running ? .pause : .resume) }
          .foregroundStyle(MitraMark.accent).frame(minWidth: 70, minHeight: 32)
      }
      Button(timer.session == .finished ? "Dismiss" : "End focus") { timer.apply(.stop) }
        .foregroundStyle(.white).frame(minWidth: 70, minHeight: 32)
    }
    .padding(.horizontal, 3)
    .font(.system(size: 14, weight: .medium)).buttonStyle(.plain)
  }
}
