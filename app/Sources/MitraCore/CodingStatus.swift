/// Only a running, recognized desktop app counts. No inference about its projects, windows or work.
public enum CodingStatus {
  public static func appName(bundleID: String?, excluding blocked: Set<String>) -> String? {
    guard let id = bundleID?.lowercased(),
      !blocked.contains(where: { id == $0.lowercased() || id.hasPrefix($0.lowercased() + ".") })
    else { return nil }
    switch id {
    case "com.openai.codex": return "Codex"
    case "com.todesktop.230313mzl4w4u92": return "Cursor"
    case "com.microsoft.vscode": return "VS Code"
    case "com.microsoft.vscodeinsiders": return "VS Code Insiders"
    case "com.apple.dt.xcode": return "Xcode"
    case "dev.zed.zed": return "Zed"
    case "com.exafunction.windsurf": return "Windsurf"
    case "com.google.android.studio": return "Android Studio"
    case "com.jetbrains.intellij": return "IntelliJ IDEA"
    case "com.jetbrains.pycharm": return "PyCharm"
    case "com.jetbrains.webstorm": return "WebStorm"
    case "com.jetbrains.goland": return "GoLand"
    case "com.jetbrains.rider": return "Rider"
    case "com.jetbrains.rustrover": return "RustRover"
    default: return nil
    }
  }

  /// A queue entry isn't a running task. Only Mitra jobs provide these events.
  public static func summary(_ jobs: [JobView]) -> String {
    let states: [(JobState, String)] = [
      (.question, "waiting for you"), (.failed, "failed"), (.running, "running"), (.queued, "queued")
    ]
    return states.compactMap { state, label in
      let count = jobs.count { $0.state == state }
      return count == 0 ? nil : "\(count) \(label)"
    }.joined(separator: ", ")
  }

  /// Keep a selected card and active work reachable even after several other jobs finish.
  public static func visible(_ jobs: [JobView], selected: String?, limit: Int) -> [JobView] {
    guard limit > 0 else { return [] }
    guard jobs.count > limit else { return jobs }
    let pending = jobs.filter { $0.state == .question || $0.isWorking || $0.state == .failed }
    var ids = Set(pending.prefix(limit).map(\.id))
    for job in jobs where ids.count < limit { ids.insert(job.id) }
    var visible = jobs.filter { ids.contains($0.id) }
    if let selected, !ids.contains(selected), let picked = jobs.first(where: { $0.id == selected }) {
      visible[visible.count - 1] = picked
    }
    return visible
  }
}
