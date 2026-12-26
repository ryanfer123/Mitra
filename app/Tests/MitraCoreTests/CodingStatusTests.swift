import MitraCore
import Testing

struct CodingStatusTests {
  @Test(arguments: [
    ("com.openai.codex", "Codex"), ("com.microsoft.VSCode", "VS Code"),
    ("com.apple.dt.Xcode", "Xcode"), ("com.todesktop.230313mzl4w4u92", "Cursor"),
    ("com.jetbrains.PyCharm", "PyCharm"), ("dev.zed.Zed", "Zed"),
    ("com.exafunction.windsurf", "Windsurf"), ("com.google.android.studio", "Android Studio"),
  ])
  func exactBundleOnly(id: String, name: String) {
    #expect(CodingStatus.appName(bundleID: id, excluding: []) == name)
    #expect(CodingStatus.appName(bundleID: id + ".helper", excluding: []) == nil)
    #expect(CodingStatus.appName(bundleID: id, excluding: [id.uppercased()]) == nil)
  }

  @Test func privacy() {
    #expect(CodingStatus.appName(bundleID: nil, excluding: []) == nil)
    #expect(CodingStatus.appName(bundleID: "com.apple.Terminal", excluding: []) == nil)
    #expect(CodingStatus.appName(bundleID: "com.jetbrains.Goland", excluding: ["com.JetBrains"]) == nil)
    #expect(CodingStatus.appName(bundleID: "com.openai.Codex", excluding: ["com.open"]) == "Codex")
    #expect(CodingStatus.appName(bundleID: "Codex", excluding: []) == nil)
  }

  private func jobs(_ states: [JobState]) -> [JobView] {
    states.enumerated().map { index, state in
      JobView(id: String(index), robot: "Mochi", name: "Build", kind: .coding, state: state, color: 2, line: "")
    }
  }

  @Test func noInferredActivity() {
    #expect(CodingStatus.summary(jobs([.done,.stopped])) == "")
    #expect(CodingStatus.summary(jobs([.queued])) == "1 queued")
    let list = jobs([.queued,.running,.question,.failed,.running,.done])
    #expect(CodingStatus.summary(list) == "1 waiting for you, 1 failed, 2 running, 1 queued")
  }

  @Test func reachActiveJobs() {
    let list = jobs([.question,.failed,.done,.done,.done,.running,.queued,.stopped])
    #expect(CodingStatus.visible(list, selected: nil, limit: 4).map(\.id) == ["0","1","5","6"])
    #expect(CodingStatus.visible(list, selected: "2", limit: 4).map(\.id) == ["0","1","5","2"])
    #expect(CodingStatus.visible(list, selected: "stale", limit: 0).isEmpty)
    #expect(CodingStatus.visible(list, selected: nil, limit: 9) == list)
  }
}
