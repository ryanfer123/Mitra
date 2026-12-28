import AppKit
import MitraCore

/// Use an offscreen AppKit toolbar item. No window access, system events,
/// credentials, network requests or screen recording.
@MainActor func verifyField(_ fixture:FieldLab) async throws {
  fixture.applicationDidFinishLaunching(Notification(name:NSApplication.didFinishLaunchingNotification))
  let target = NamedControl("Open Field Lab and click Search")!
  let button = fixture.win.toolbar!.items.first { $0.itemIdentifier == fixture.icon }!.view as! NSButton
  guard fixture.search.isHidden,
        target.evidence(title:button.title,description:"",linkedLabel:"",help:button.toolTip ?? "") == .named,
        target.evidence(title:button.title,description:"",linkedLabel:"",help:"Delete") == .conflict
    else { fatalError("Incorrect tooltip decision") }
  print("PASS alternate glyph, tooltip and conflicting action")
  button.performClick(nil)
  guard !fixture.search.isHidden, fixture.search.stringValue == "old query" else { fatalError("Search unavailable") }
  var count = 0
  for term in ["rainfall","rainfall","मुंबई","C++ & café"] {
    let field = fixture.search
    let original = field.stringValue
    let state = VisibleInput.searchField(original,query:term,web:false)
    if state == .alreadyRequested {
      guard original == term else { fatalError("Wrong query reused") }
      print("PASS reused",term)
      continue
    }
    guard state == .replaceNative else { fatalError("Expected a populated native search") }
    let failure = await VisibleInput.write(term,inserting:false,delay:.zero,replacingNativeSearch:original,
      valid:{ !field.isHidden && field.isEnabled },value:{field.stringValue},caret:{nil},
      edit:{ field.stringValue = $0; count += 1; return true })
    guard failure == nil, field.stringValue.utf16.elementsEqual(term.utf16) else { fatalError("Bad replacement") }
    print("PASS replaced",original,"with",term)
  }
  guard count == 3 else { fatalError("Unexpected duplicate or partial edit") }
}
