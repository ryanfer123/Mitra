import Foundation
import MitraCore

@MainActor final class VisualSession {
  private static let declined = "Sarvam advised stopping before this step."
  private var plan:VisualPlan
  private var deadline = ContinuousClock.now + .seconds(20)
  private(set) var detailed = false
  private(set) var failure:String?
  init(_ goal:VisualPlan.Goal) { plan = VisualPlan(goal) }

  /// The field opened by a press gets its own time budget.
  func dispatched() {
    plan.dispatched()
    deadline = .now + .seconds(20)
  }

  func next(_ state:VisualPlan.Observation, settings:SettingsStore) async -> VisualPlan.Action {
    let start = ContinuousClock.now
    guard !Task.isCancelled, settings.coworkWindowRecognition, !plan.choices(state).isEmpty else { return .stop }
    guard start < deadline else {
      failure = "Sarvam took too long. Try again."
      return .stop
    }
    do {
      // Callers rebuild and verify the target after every answer, so one
      // that arrives late is still safe to use.
      let response = try await SarvamClient.send(plan.request(state),using:settings)
      guard settings.coworkWindowRecognition, !Task.isCancelled else { return .stop }
      let action = try plan.decide(state,response:response)
      TurnTiming().cowork(plan.history.count,action:"replan_" + state.rawValue + "_" + action.rawValue,since:start)
      if action == .stop, state == .uniqueIcon || state == .uniqueLabel { failure = Self.declined }
      if action == .inspectCloser { detailed = true }
      if action == .wait { try await Task.sleep(for:.milliseconds(320)) }
      return action
    } catch {
      failure = SarvamClient.message(error)
      return .stop
    }
  }

  /// Ask before typing into a field already verified on this Mac. A service
  /// that is unreachable or busy can't end the approved search. A stop, or a
  /// rejected key or balance, does.
  func permits(_ state:VisualPlan.Observation, settings:SettingsStore) async -> Bool {
    let start = ContinuousClock.now
    var response:Data?
    if settings.coworkWindowRecognition, let request = try? plan.request(state) {
      do { response = try await SarvamClient.send(request,using:settings) }
      catch SarvamClient.Failure.busy {}
      catch let error as SarvamClient.Failure {
        failure = SarvamClient.message(error)
        return false
      } catch {}
    }
    guard !Task.isCancelled else { return false }
    let allowed = plan.permits(state,response:response)
    TurnTiming().cowork(plan.history.count,action:"replan_" + state.rawValue + (response == nil ? "_local" : allowed ? "_go" : "_stop"),since:start)
    if !allowed { failure = Self.declined }
    return allowed
  }
}
