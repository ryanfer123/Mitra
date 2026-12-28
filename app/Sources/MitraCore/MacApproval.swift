import Foundation

/// Applies only to a direct "Use my Mac" goal. Never turns a refusal into an approval.
public enum MacApproval: String, CaseIterable, Sendable {
  case ask, assisted, full
  public init(saved: String?) { self = saved.flatMap(Self.init(rawValue:)) ?? .ask }

  public var title: String {
    switch self {
    case .ask: "Ask for approval"
    case .assisted: "Approve for me"
    case .full: "Full access"
    }
  }

  public func automatic(_ step: MacPlan.Step) -> Bool {
    guard self != .ask, MacPlan.safe(step.choice.label) else { return false }
    let label = step.choice.label.lowercased()
    if step.choice.kind == .open { return MacPlan.apps[step.choice.label] != nil }
    guard MacPlan.apps[step.app] != nil else { return false }
    if step.choice.kind == .type {
      return label != "existing search" && self == .full && step.text != nil && ["Maps","TextEdit","Notes"].contains(step.app)
    }
    // A generic button can be a destructive action, including on localized systems.
    // Unknown controls always need a click. Only known app-specific labels run unattended.
    switch step.app {
    case "Clock":
      return ["world clock","alarms","stopwatch","timers"].contains(label) ||
        (self == .full && ["start","pause","resume","lap","stop"].contains(label))
    case "Calendar": return ["day","week","month","year","today","next","previous"].contains(label)
    case "Maps": return ["zoom in","zoom out","show map","directions"].contains(label)
    case "Calculator":
      return self == .full && (label.wholeMatch(of:/[0-9.+−×÷=%+-]/) != nil ||
        ["add","subtract","multiply","divide","equals","decimal","percent","plus","minus"].contains(label))
    case "Notes": return self == .full && ["new note","create a note"].contains(label)
    default: return false
    }
  }
}
