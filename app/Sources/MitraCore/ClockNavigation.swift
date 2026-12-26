import Foundation

/// Only these four native Clock views can be selected under a tab approval.
/// Keep View Digital Stopwatch and View Analog Stopwatch out of this list.
public enum ClockNavigation: String, CaseIterable, Sendable {
  case stopwatch = "Stopwatch", alarms = "Alarms", timers = "Timers", worldClock = "World Clock"

  public var command: String {
    switch self {
    case .stopwatch: "stopwatch"
    case .alarms: "alarms"
    case .timers: "timers"
    case .worldClock: "world_clock"
    }
  }

  public func matchesRadio(description: String?, title: String?) -> Bool {
    [description, title].compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
      .filter { !$0.isEmpty }.first == rawValue
  }

  public static func selected(_ value: Any?) -> Bool? {
    if let number = value as? NSNumber {
      if number == 1 { return true }
      if number == 0 { return false }
      return nil
    }
    switch value as? String {
    case "1", "true": return true
    case "0", "false": return false
    default: return nil
    }
  }
}
