import AppKit
import Testing
@testable import MitraCore

@MainActor @Suite(.serialized) struct NavigationIconTests {
  let window = CGRect(x:-250,y:180,width:240,height:120)
  let left = CGRect(x:-230,y:200,width:80,height:80)
  let right = CGRect(x:-110,y:200,width:80,height:80)
  private func rendered(_ symbols:[String],size:CGFloat = 32, dark:Bool = false) throws -> CGImage {
    let canvas = NSImage(size:window.size)
    canvas.lockFocus()
    NSColor.white.setFill()
    CGRect(origin:.zero,size:window.size).fill()
    for (index,name) in symbols.enumerated() {
      let symbol = try #require(NSImage(systemSymbolName:name,accessibilityDescription:nil)?
        .withSymbolConfiguration(.init(pointSize:size,weight:.regular)))
      let point = CGPoint(x:60+120*CGFloat(index)-symbol.size.width/2,y:60-symbol.size.height/2)
      symbol.draw(at:point,from:.zero,operation:.sourceOver,fraction:1)
    }
    if dark {
      NSColor.white.setFill()
      CGRect(origin:.zero,size:window.size).fill(using:.difference)
    }
    canvas.unlockFocus()
    return try #require(canvas.cgImage(forProposedRect:nil,context:nil,hints:nil))
  }

  @Test(arguments: NavigationVocabulary.symbols.filter { !$0.key.isEmpty }.flatMap { label, symbols in
    symbols.map { (label,$0) }
  })
  func positions(label:String, symbol:String) throws {
    let request = try #require(NamedControl("Open Sample Reader and select " + label))
    let matcher = NavigationIcon.shared
    let first = try rendered([symbol,"trash"],size:32)
    let second = try rendered(["gearshape",symbol],size:38,dark:true)
    #expect(matcher.locate(request,image:first,window:window,candidates:[right,left]) == left)
    #expect(matcher.locate(request,image:second,window:window,candidates:[left,right]) == right)
    #expect(matcher.locate(request,image:first,window:window,candidates:[right]) == nil)
    #expect(matcher.locate(request,image:try rendered([symbol,symbol]),window:window,candidates:[left,right]) == nil)
  }
  @Test func verifiesIconThroughWindowRecognition() async throws {
    let request = try #require(NamedControl("Open Sample Reader and select Home"))
    let image = try rendered(["trash","house"],size:36)
    let match = try await CoworkWindowText.find(request,image:image,window:window,
      candidates:[left,right],icons:.shared)
    #expect(match == right)
    let wrong = try await CoworkWindowText.find(request,image:image,window:window,
      candidates:[left],icons:.shared)
    #expect(wrong == nil)
    let duplicate = try await CoworkWindowText.find(request,image:rendered(["house","house"]),window:window,
      candidates:[left,right],icons:.shared)
    #expect(duplicate == nil)
  }

  /// The fast recognizer covers few languages. An accented label must not
  /// depend on it once the accurate recognizer has read the whole window.
  @Test(arguments:["Téléchargements","Musique récente","Übersicht"],[CGFloat(15),22])
  func readsAccentedLabelInsideControl(_ label:String, size:CGFloat) async throws {
    let bounds = CGRect(x:0,y:0,width:900,height:200)
    let control = CGRect(x:40,y:60,width:420,height:80)
    let canvas = NSImage(size:bounds.size)
    canvas.lockFocus()
    NSColor.white.setFill()
    bounds.fill()
    let attrs:[NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:size),.foregroundColor:NSColor.black]
    (label as NSString).draw(at:CGPoint(x:70,y:82),withAttributes:attrs)
    canvas.unlockFocus()
    let image = try #require(canvas.cgImage(forProposedRect:nil,context:nil,hints:nil))
    let request = try #require(NamedControl("Open Sample Reader and select the " + label + " tab"))
    let found = try await CoworkWindowText.find(request,image:image,window:bounds,candidates:[control])
    #expect(found.map(control.contains) == true)
  }

  @Test func offCenterControlOnSecondaryDisplay() async throws {
    // A non-centered row catches swapped x/y scales and inverted crop origins.
    let bounds = CGRect(x:-940,y:45,width:620,height:358)
    let first = CGRect(x:-890,y:93,width:210,height:74)
    let second = first.offsetBy(dx:310,dy:0)
    let canvas = NSImage(size:bounds.size)
    let icon = try #require(NSImage(systemSymbolName:"house",accessibilityDescription:nil)?
      .withSymbolConfiguration(.init(pointSize:36,weight:.regular)))
    canvas.lockFocus()
    NSColor.white.setFill()
    CGRect(origin:.zero,size:bounds.size).fill()
    icon.draw(at:CGPoint(x:155-icon.size.width/2,y:273-icon.size.height/2),
              from:.zero,operation:.sourceOver,fraction:1)
    let attrs:[NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:26),.foregroundColor:NSColor.black]
    ("Library" as NSString).draw(at:CGPoint(x:419,y:257),withAttributes:attrs)
    canvas.unlockFocus()
    let image = try #require(canvas.cgImage(forProposedRect:nil,context:nil,hints:nil))
    let home = try #require(NamedControl("Open Sample Reader and select Home"))
    let library = try #require(NamedControl("Open Sample Reader and select Library"))
    let found = try await CoworkWindowText.find(home,image:image,window:bounds,
      candidates:[second,first],icons:.shared)
    #expect(found == first)
    let text = try await CoworkWindowText.find(library,image:image,window:bounds,
      candidates:[second,first],icons:.shared)
    #expect(second.contains(try #require(text)))
    #expect(try await CoworkWindowText.find(home,image:image,window:bounds,
      candidates:[second,first.offsetBy(dx:0,dy:120)],icons:.shared) == nil)
  }

  @Test func refusesSimilarAndSensitiveControls() throws {
    let rejected = try #require(NavigationVocabulary.symbols[""])
    for symbol in rejected {
      let image = try rendered([symbol])
      for label in NavigationVocabulary.symbols.keys where !label.isEmpty {
        let request = try #require(NamedControl("Open Sample Reader and select " + label))
        #expect(NavigationIcon.shared.locate(request,image:image,window:window,candidates:[left]) == nil, "Unexpected \(symbol) as \(label)")
      }
    }
  }

  @Test func refusesUnrelatedIcons() throws {
    let search = try #require(NamedControl("Open Sample Reader and select Search"))
    for symbol in ["trash","xmark","plus","magnifyingglass.circle","gearshape","lock","person","power"] {
      let image = try rendered([symbol])
      #expect(NavigationIcon.shared.locate(search,image:image,window:window,candidates:[left,right]) == nil)
    }
  }
}

extension NavigationIconTests {
  @Test func unfamiliarTabInAWindowWithRepeatedHeading() async throws {
    let target = try #require(NamedControl("Open Sample Reader and select the Reading Queue tab"))
    let bounds = CGRect(x:-650,y:100,width:610,height:300)
    let control = CGRect(x:-601,y:130,width:268,height:80)
    let canvas = NSImage(size:bounds.size)
    canvas.lockFocus()
    NSColor.white.setFill()
    CGRect(origin:.zero,size:bounds.size).fill()
    let attributes:[NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:26),.foregroundColor:NSColor.black]
    for y in [213,58] {
      ("Reading Queue" as NSString).draw(at:NSPoint(x:70,y:y),withAttributes:attributes)
    }
    canvas.unlockFocus()
    let image = try #require(canvas.cgImage(forProposedRect:nil,context:nil,hints:nil))
    let result = try await CoworkWindowText.find(target,image:image,window:bounds,candidates:[control],icons:.shared)
    #expect(control.contains(try #require(result)))
    let repeated = control.offsetBy(dx:0,dy:155)
    #expect(try await CoworkWindowText.find(target,image:image,window:bounds,
      candidates:[control,repeated],icons:.shared) == nil)
    #expect(try await CoworkWindowText.find(target,image:image,window:bounds,
      candidates:[control,control.offsetBy(dx:2,dy:0)],icons:.shared) == nil)
  }
}

extension NavigationIconTests {
  @Test func duplicateIconsDoNotBecomeAnOCRMatch() async throws {
    let target = try #require(NamedControl("Open Sample Reader and select Home"))
    let bounds = CGRect(x:0,y:0,width:460,height:120)
    let icons = try rendered(["house","house"])
    let canvas = NSImage(size:bounds.size)
    canvas.lockFocus()
    NSColor.white.setFill()
    bounds.fill()
    NSImage(cgImage:icons,size:window.size).draw(at:.zero,from:.zero,operation:.sourceOver,fraction:1)
    ("Home" as NSString).draw(at:NSPoint(x:285,y:44),withAttributes:[
      .font:NSFont.systemFont(ofSize:26),.foregroundColor:NSColor.black])
    canvas.unlockFocus()
    let image = try #require(canvas.cgImage(forProposedRect:nil,context:nil,hints:nil))
    let controls = [left.offsetBy(dx:250,dy:-180), right.offsetBy(dx:250,dy:-180),
                    CGRect(x:260,y:20,width:180,height:80)]
    let glyphs = NavigationIcon.shared.matches(target,image:image,window:bounds,candidates:controls)
    #expect(glyphs.count == 2)
    #expect(try await CoworkWindowText.find(target,image:image,window:bounds,candidates:controls) != nil)
    #expect(try await CoworkWindowText.find(target,image:image,window:bounds,candidates:controls,icons:.shared) == nil)
  }
}

extension NavigationIconTests {
  @Test func aSideCanNarrowButNeverReplaceAName() async throws {
    let target = try #require(NamedControl("Open Sample Reader and select Home on the right"))
    #expect(target.destination == "Home on the right")
    let both = try rendered(["house","house"])
    #expect(try await CoworkWindowText.find(target,image:both,window:window,
      candidates:[right,left],icons:.shared) == right)
    let wrongSide = try rendered(["house","trash"])
    #expect(try await CoworkWindowText.find(target,image:wrongSide,window:window,
      candidates:[left,right],icons:.shared) == nil)
    #expect(try await CoworkWindowText.find(target,image:both,window:window,
      candidates:[left],icons:.shared) == nil)
    #expect(!target.includes(left.offsetBy(dx:60,dy:0),in:window))
    #expect(NamedControl("Open Sample Reader and click on the right") == nil)
  }

  @Test func conflictingTextWithinOneControl() async throws {
    let target = try #require(NamedControl("Open Sample Reader and select Library"))
    let bounds = CGRect(x:0,y:0,width:400,height:140)
    let canvas = NSImage(size:bounds.size)
    canvas.lockFocus()
    NSColor.white.setFill()
    bounds.fill()
    let attrs:[NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:24),.foregroundColor:NSColor.black]
    ("Delete" as NSString).draw(at:CGPoint(x:157,y:76),withAttributes:attrs)
    ("Library" as NSString).draw(at:CGPoint(x:155,y:37),withAttributes:attrs)
    canvas.unlockFocus()
    let image = try #require(canvas.cgImage(forProposedRect:nil,context:nil,hints:nil))
    #expect(try await CoworkWindowText.find(target,image:image,window:bounds,
      candidates:[CGRect(x:125,y:27,width:155,height:96)],icons:.shared) == nil)
  }
}

extension NavigationIconTests {
  @Test(arguments:["🔍","🔎","🗑️","❌","📤","⚙️","🔒","🎤","⚪","🔘","🟡"], [false,true])
  func alternateToolbarGraphics(_ glyph:String, dark:Bool) async throws {
    let target = try #require(NamedControl("Open Field Lab and click Search"))
    let canvas = NSImage(size:window.size)
    canvas.lockFocus()
    (dark ? NSColor(white:0.24,alpha:1) : NSColor.white).setFill()
    CGRect(origin:.zero,size:window.size).fill()
    (glyph as NSString).draw(at:NSPoint(x:50,y:50),withAttributes:[.font:NSFont.systemFont(ofSize:13)])
    canvas.unlockFocus()
    let image = try #require(canvas.cgImage(forProposedRect:nil,context:nil,hints:nil))
    let result = try await CoworkWindowText.find(target,image:image,window:window,
                                                 candidates:[left,right],icons:.shared)
    #expect(result == (["🔍","🔎"].contains(glyph) ? left : nil))
  }
}

extension NavigationIconTests {
  @Test(arguments:["🔎","🔍","⚪","🗑️","🔒","🔘","📤","⚙️","❌","⚫","🔵","⭕","🎤"], [0.12,0.27,0.34])
  func darkRoundedToolbar(_ glyph:String, shade:CGFloat) async throws {
    let target = try #require(NamedControl("Open Field Lab and click Search"))
    let bounds = CGRect(x:0,y:0,width:580,height:280)
    // AppKit includes one extra point around the visual rim in its AX frame.
    let button = CGRect(x:528,y:7,width:45,height:38)
    let canvas = NSImage(size:bounds.size)
    canvas.lockFocus()
    NSColor(white:0.16,alpha:1).setFill()
    bounds.fill()
    let border = NSBezierPath(roundedRect:CGRect(x:529,y:236,width:43,height:36),xRadius:18,yRadius:18)
    NSColor(white:shade,alpha:1).setFill()
    border.fill()
    NSColor(white:0.45,alpha:1).setStroke()
    border.lineWidth = 0.7
    border.stroke()
    let attrs:[NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:17)]
    let size = (glyph as NSString).size(withAttributes:attrs)
    (glyph as NSString).draw(at:NSPoint(x:550.5-size.width/2,y:254-size.height/2),withAttributes:attrs)
    canvas.unlockFocus()
    let image = try #require(canvas.cgImage(forProposedRect:nil,context:nil,hints:nil))
    let result = try await CoworkWindowText.find(target,image:image,window:bounds,candidates:[button],icons:.shared)
    let detailed = try await CoworkWindowText.find(target,image:image,window:bounds,candidates:[button],icons:.shared,detailed:true)
    #expect(detailed == (["🔎","🔍"].contains(glyph) ? button : nil))
    #expect(result == (["🔎","🔍"].contains(glyph) ? button : nil))
  }

  @Test(arguments:["🔎","🔍","⚪","🔘","🗑️","🎤","🔒","🔵","📤","❌","⚙️"])
  func glassToolbar(_ symbol:String) throws {
    for shade in [0.13,0.24,0.31] {
      let canvas = NSImage(size:NSSize(width:45,height:38))
      canvas.lockFocus()
      NSColor(white:shade,alpha:1).setFill()
      CGRect(origin:.zero,size:canvas.size).fill()
      let attributes:[NSAttributedString.Key:Any] = [.font:NSFont.systemFont(ofSize:14)]
      let size = (symbol as NSString).size(withAttributes:attributes)
      (symbol as NSString).draw(at:CGPoint(x:22.5-size.width/2,y:19-size.height/2),withAttributes:attributes)
      canvas.unlockFocus()
      let image = try #require(canvas.cgImage(forProposedRect:nil,context:nil,hints:nil))
      #expect(ToolbarMagnifier.matches(image) == ["🔍","🔎"].contains(symbol))
    }
  }
}
