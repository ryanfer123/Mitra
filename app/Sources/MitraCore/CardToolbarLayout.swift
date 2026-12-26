import Foundation

public enum CardToolbarLayout: String, CaseIterable, Sendable {
  case top, compact, side

  public static let key = "MitraCardToolbarLayout"
  public static let autoHideKey = "MitraCardToolbarAutoHide"
  public static var autoHide: Bool { shouldHide(in: .standard) }
  public static func shouldHide(in defaults: UserDefaults) -> Bool {
    defaults.object(forKey: autoHideKey) as? Bool ?? true
  }
  public static func setAutoHide(_ hide: Bool, in defaults: UserDefaults) {
    defaults.set(hide, forKey: autoHideKey)
    if defaults === UserDefaults.standard {
      NotificationCenter.default.post(name: .mitraCardToolbarChanged, object: nil)
    }
  }
  public static var current: Self { read(from: .standard) }

  public static func read(from defaults: UserDefaults) -> Self {
    Self(rawValue: defaults.string(forKey: key) ?? "") ?? .side
  }

  public func save(to defaults: UserDefaults) {
    defaults.set(rawValue, forKey: Self.key)
    if defaults === UserDefaults.standard {
      NotificationCenter.default.post(name: .mitraCardToolbarChanged, object: nil)
    }
  }
}

public extension Notification.Name {
  static let mitraCardToolbarChanged = Notification.Name("MitraCardToolbarChanged")
}
