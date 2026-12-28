/// Process-local evidence only. macOS still authorizes each capture.
public struct ScreenAccess: Sendable {
  public enum Check: Sendable, Equatable { case allowed, denied, unavailable }
  public private(set) var preflight = false
  public private(set) var check:Check?
  public init() {}

  public mutating func refresh(_ value:Bool) {
    if value != preflight {
      preflight = value
      check = nil
    }
  }

  public mutating func record(_ result:Check, preflight:Bool) {
    refresh(preflight)
    // A timeout must not erase an actual denial or a successful check.
    if result != .unavailable || check == nil { check = result }
  }

  public var local:Bool { check == .allowed || (preflight && check != .denied) }
  public var passive:Bool { preflight && check != .denied }
}
