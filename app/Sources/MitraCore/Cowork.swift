/// Cowork drafts normal requests. Only submitting the draft starts the existing approval flow.
public enum CoworkTask: String, CaseIterable, Sendable {
  case mac, reminder, trip, visual, explain

  public var prompt: String {
    switch self {
    case .mac: "Use my Mac to "
    case .reminder: "Remind me to review my notes tomorrow at 9 am."
    case .trip: "Plan two days in Mumbai. Show me the stops on a map."
    case .visual: "Draw a 3D electric motor"
    case .explain: "Explain visually how a rainbow forms"
    }
  }

  public static let key = "Mitra.coworkTasks"
  public static var defaults: String { allCases.map(\.rawValue).joined(separator: ",") }

  public static func enabled(in selection: String) -> [Self] {
    let names = Set(selection.split(separator: ",").map(String.init))
    let result = allCases.filter { names.contains($0.rawValue) }
    return result.isEmpty ? allCases : result
  }

  public static func toggling(_ task: Self, in selection: String) -> String {
    var active = Set(enabled(in: selection))
    if active.contains(task) {
      if active.count > 1 { active.remove(task) }
    } else {
      active.insert(task)
    }
    return allCases.filter(active.contains).map(\.rawValue).joined(separator: ",")
  }
}
