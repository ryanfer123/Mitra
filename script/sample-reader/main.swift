import AppKit

// Isolated fixture with no files, external data, network or other app access.
// Names are drawn directly. Accessibility exposes only role, state and press.
final class TabRow: NSView, NSAccessibilityGroup {
  override func isAccessibilityElement() -> Bool { true }
  override func accessibilityRole() -> NSAccessibility.Role? { .tabGroup }
  override func accessibilityChildren() -> [Any]? { subviews }
}
final class PaintedTab: NSButton {
  override func accessibilityRole() -> NSAccessibility.Role? { .radioButton }
  override func accessibilitySubrole() -> NSAccessibility.Subrole? { nil }
  override func accessibilityValue() -> Any? { NSNumber(value:state == .on ? 1 : 0) }
  override func accessibilityChildren() -> [Any]? { [] }
  override func isAccessibilityEnabled() -> Bool { return true }
  override func accessibilityPerformPress() -> Bool { performClick(nil); return true }
  override func isAccessibilitySelectorAllowed(_ selector: Selector) -> Bool {
    if selector == #selector(accessibilityPerformPress) { return true }
    return super.isAccessibilitySelectorAllowed(selector)
  }
  var ink = ""
  override func accessibilityTitle() -> String? { return "" }
  override func accessibilityLabel() -> String? { return "" }
  override func draw(_ dirtyRect:NSRect) {
    if ink == "Home" || ink == "Files" {
      NSColor.white.setFill()
      bounds.fill()
      let icon = NSImage(systemSymbolName:ink == "Home" ? "house" : "folder",accessibilityDescription:nil)!
        .withSymbolConfiguration(.init(pointSize:36,weight:.regular))!
      let box = NSRect(x:(bounds.width-icon.size.width)/2,y:(bounds.height-icon.size.height)/2,
                       width:icon.size.width,height:icon.size.height)
      icon.draw(in:box,from:.zero,operation:.sourceOver,fraction:1,respectFlipped:true,hints:nil)
      return
    }
    (state == .on ? NSColor(calibratedRed:0.10,green:0.23,blue:0.52,alpha:1) : NSColor(white:0.91,alpha:1)).setFill()
    NSBezierPath(roundedRect:bounds,xRadius:10,yRadius:10).fill()
    let attrs:[NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:26,weight:.medium),.foregroundColor:state == .on ? NSColor.white : NSColor.black]
    let size = (ink as NSString).size(withAttributes:attrs)
    (ink as NSString).draw(at:NSPoint(x:(bounds.width-size.width)/2,y:(bounds.height-size.height)/2),withAttributes:attrs)
  }
}

@MainActor final class Fixture: NSObject, NSApplicationDelegate {
  let window = NSWindow(contentRect:NSRect(x:0,y:0,width:840,height:330),styleMask:[.titled,.closable,.miniaturizable],backing:.buffered,defer:false)
  let result = NSTextField(labelWithString:"First section")
  var buttons = [PaintedTab]()
  func applicationDidFinishLaunching(_ note:Notification) {
    window.appearance = NSAppearance(named:.aqua)
    window.title = "Sample Reader"
    window.isReleasedWhenClosed = false
    window.backgroundColor = .white
    let group = TabRow(frame:NSRect(x:40,y:190,width:760,height:108))
    for (i,label) in ["Home","Library","Files","Reading Queue"].enumerated() {
      let button = PaintedTab(frame:NSRect(x:[0,160,370,520][i],y:14,width:[133,180,120,240][i],height:74))
      button.setButtonType(.pushOnPushOff)
      button.title = ""
      button.ink = label
      button.target = self
      button.action = #selector(selectTab(_:))
      group.addSubview(button)
      buttons.append(button)
    }
    window.contentView!.addSubview(group)
    result.frame = NSRect(x:80,y:89,width:680,height:47)
    result.textColor = .black
    result.alignment = .center
    result.font = .systemFont(ofSize:28)
    window.contentView!.addSubview(result)
    selectTab(buttons[0])
    #if !VERIFY_READER
    #if DELAYED_READER
    window.title = "Delayed Reader"
    buttons[2].ink = "Loading"
    DispatchQueue.main.asyncAfter(deadline:.now()+1.35) {
      self.buttons[2].ink = "Files"
      self.buttons[2].needsDisplay = true
    }
    #endif
    window.center()
    window.makeKeyAndOrderFront(nil)
    NSApp.activate(ignoringOtherApps:true)
    #endif
  }
  @objc func selectTab(_ sender:PaintedTab) {
    for button in buttons {button.state = button == sender ? .on : .off;button.needsDisplay = true}
    if let index = buttons.firstIndex(of:sender) {
      result.stringValue = ["First section","Second section","Third section","Fourth section"][index]
    }
  }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication) -> Bool { true }
}
let app = NSApplication.shared
#if VERIFY_READER
app.setActivationPolicy(.prohibited)
try await verifyReader()
#else
app.setActivationPolicy(.regular)
let delegate = Fixture()
app.delegate = delegate
app.run()
#endif
