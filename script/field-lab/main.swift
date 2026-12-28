import AppKit

@MainActor final class FieldLab:NSObject,NSApplicationDelegate,NSToolbarDelegate {
  let win = NSWindow(contentRect:NSRect(x:0,y:0,width:580,height:200),styleMask:[.titled,.closable,.miniaturizable,.resizable],backing:.buffered,defer:false)
  let search = NSSearchField(frame:NSRect(x:35,y:100,width:510,height:36))
  let status = NSTextField(labelWithString:"Search hidden")
  let icon = NSToolbarItem.Identifier("Find")
  func applicationDidFinishLaunching(_ n:Notification) {
    win.isReleasedWhenClosed = false
    win.title = "Field Lab"
    let bar = NSToolbar(identifier:"FieldLab")
    bar.delegate = self
    bar.displayMode = .iconOnly
    win.toolbar = bar
    search.stringValue = "old query"
    search.isHidden = true
    status.frame = NSRect(x:38,y:48,width:490,height:30)
    win.contentView!.addSubview(search)
    win.contentView!.addSubview(status)
    #if !VERIFY_FIELD
    win.center()
    win.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps:true)
    #endif
  }
  func toolbarDefaultItemIdentifiers(_ toolbar:NSToolbar)->[NSToolbarItem.Identifier] { [.flexibleSpace,icon] }
  func toolbarAllowedItemIdentifiers(_ toolbar:NSToolbar)->[NSToolbarItem.Identifier] { toolbarDefaultItemIdentifiers(toolbar) }
  func toolbar(_ toolbar:NSToolbar,itemForItemIdentifier id:NSToolbarItem.Identifier,willBeInsertedIntoToolbar flag:Bool)->NSToolbarItem? {
    let item = NSToolbarItem(itemIdentifier:id)
    let button = NSButton(title:"🔎",target:self,action:#selector(reveal))
    button.setAccessibilityLabel("🔎")
    button.toolTip = "Show search field (⌘F)"
    button.sizeToFit()
    item.view = button
    return item
  }
  @objc func reveal() {
    search.isHidden = false
    win.makeFirstResponder(search)
    status.stringValue = "Search revealed using the alternate icon"
  }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication)->Bool {true}
}
let app=NSApplication.shared
let delegate=FieldLab()
#if VERIFY_FIELD
app.setActivationPolicy(.prohibited)
try await verifyField(delegate)
#else
app.setActivationPolicy(.regular)
app.delegate=delegate
app.run()
#endif
