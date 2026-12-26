import Foundation
import Testing
@testable import MitraCore

@Suite struct AppRequestTests {
  @Test func checksResolvedAppIdentity() {
    let hidden: Set<String> = ["com.microsoft.VSCode"]
    #expect(!AppCatalog.permits("com.microsoft.vscode", excluding:hidden))
    #expect(!AppCatalog.permits(nil, excluding:hidden))
    #expect(!AppCatalog.permits("", excluding:hidden))
    #expect(AppCatalog.permits("com.apple.Clock", excluding:hidden))
  }

  @Test(arguments:[
    "open my calender app and add new year celebration at 11 pm on 31 december",
    "Open Calendar and add dinner at six on Friday",
    "Could you open my Calendar app, then schedule a design review tomorrow at noon?",
    "Launch Apple Calendar and book Friday at 10 for research, remind me 20 minutes before",
    "Please launch Notes and save my ideas",
    "Open Notes and write a packing list",
    "Open my Reminders app and add buy milk tomorrow at noon",
    "Use my Mac to open Apple Mail and compose an email about lunch",
    "Open Mail and draft a message saying I am late",
    "Open Calendar to create an event on Saturday at 6 pm",
  ]) func plannerWins(_ text:String) {
    #expect(AppRequest.needsPlanner(text))
    #expect(DesktopRequest(text) == nil)
    #expect(Command(text) == .unknown)
  }

  @Test func launchRouting() {
    #expect(Command("Open my calender app") == .open("calendar"))
    #expect(Command("Could you please open my calendar?") == .open("calendar"))
    #expect(Command("Open Safari and find train times") == .unknown)
    #expect(Command("Open my Notes app and create a note") == .unknown)
    #expect(DesktopRequest("open Calculator and Clock") == .launchApps(["Calculator","Clock"]))
    #expect(DesktopRequest("Open Calculator, Calendar and then open Maps") == .launchApps(["Calculator","Calendar","Maps"]))
    #expect(DesktopRequest("Open Chrome and Visual Studio Code") == .launchApps(["chrome","visual studio code"]))
    #expect(DesktopRequest("Cowork, launch Notes and Reminders") == .launchApps(["Notes","Reminders"]))
    #expect(DesktopRequest("Open my Clock app and show the stopwatch") == .operate("Open Clock and show the stopwatch"))
    #expect(DesktopRequest("Don't open Notes and Mail") == nil)
    #expect(DesktopRequest("Open Clock and start a timer") == .operate("Open Clock and start a timer"))
    #expect(DesktopRequest("Open Calculator and add two and two") == .operate("Open Calculator and add two and two"))
    #expect(AppRequest.launches("Open Calculator and Clock and Maps and Calendar and Mail") == nil)
  }

  @Test func installationLayouts() throws {
    let root = FileManager.default.temporaryDirectory.appending(path:UUID().uuidString)
    let files = ["System/Calendar","Local/Vendor/Visual Studio Code","Local/Vendor/Visual Studio Code.app/Contents/Helper",
                 "Local/Google Chrome","User/Notes","External/Android Studio","External/CLion 2026.2.1",
                 "External/.old/Mitra","User/Editor","External/Editor","Local/Google Chrome Canary","User/मित्र"]
    defer { try? FileManager.default.removeItem(at:root) }
    for file in files { try FileManager.default.createDirectory(at:root.appending(path:file + ".app"),withIntermediateDirectories:true) }
    let urls = AppCatalog.bundles(in:["System","User","Local","External"].map { root.appending(path:$0) })
    for name in ["calender","my calendar app","VS Code","visual-studio code","Chrome","Notes","android studio","CLion","मित्र","google chrome canary"] {
      #expect(AppCatalog.candidates(name,among:urls).count == 1)
    }
    #expect(AppCatalog.candidates("Editor",among:urls).count == 2)
    for name in ["Go","Google","Helper","Mitra","../Notes","Notes and send","chrome://",""] {
      #expect(AppCatalog.candidates(name,among:urls).isEmpty)
    }
  }
}

@Test func directMenusAndTiling() {
  #expect(DesktopRequest("open Calculator and Clock side by side") == .tile(["Calculator","Clock"]))
  #expect(DesktopRequest("Open VS Code and Chrome side by side") == .tile(["vs code","chrome"]))
  #expect(DesktopRequest("Open Preview and show its settings") == .navigate("Preview",.settings))
  #expect(DesktopRequest("Open TextEdit and show About") == .navigate("TextEdit",.about))
  #expect(AppNavigation.parse("Open Notes and delete everything") == nil)
  #expect(AppNavigation.parse("Open Notes and show Settings and then click Delete") == nil)
  #expect(AppNavigation.settings.matches(title:"Preferences…",appName:"Example"))
  #expect(!AppNavigation.settings.matches(title:"Reset Settings…",appName:"Example"))
  #expect(!AppNavigation.about.matches(title:"About Another",appName:"Example"))
  #expect(AppNavigation.about.matches(title:"About Example",appName:"Example"))
}

@Suite struct ConversationGroupingTests {
  @Test func editsStayWithOriginalInOrder() throws {
    let root = ConversationEntry(id: "a", at: "", question: "Schedule a review", reply: "", threadId: "a")
    let change = ConversationEntry(id: "b", at: "", question: "Make it 4", reply: "", threadId: "a")
    let extra = ConversationEntry(id: "c", at: "", question: "Add an alert", reply: "", threadId: "a")
    let old = try JSONDecoder().decode(ConversationEntry.self, from:
      Data(#"{"id":"d","at":"","question":"Other","reply":"Answer"}"#.utf8))
    let rows = ConversationEntry.grouped([extra, old, change, root])
    #expect(rows.map(\.id) == ["a", "d"])
    #expect(rows.first?.updates == [change, extra])
    #expect(rows.first?.latest == extra)
    #expect(rows.last?.latest == old)
  }
}

@Test func navigationChecksMenuTitlesWithoutIdentifiers() {
  #expect(AppNavigation.about.matchesMenu(identifier: nil, title: "Calculator", appName: "Calculator"))
  #expect(AppNavigation.settings.matchesMenu(identifier: "custom", title: "Notes", appName: "Notes"))
  #expect(AppNavigation.zoomIn.matchesMenu(identifier: nil, title: "View", appName: "Preview"))
  #expect(!AppNavigation.about.matchesMenu(identifier: nil, title: "Help", appName: "Calculator"))
  #expect(!AppNavigation.about.matchesMenu(identifier: "com.apple.menu.application", title: "File", appName: "Calculator"))
  #expect(!AppNavigation.settings.matchesMenu(identifier: nil, title: nil, appName: "Notes"))
}
