import AppKit
import Testing
@testable import MitraCore

@MainActor @Suite struct NavigationIconTests {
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

  @Test(arguments:["Home":"house","Search":"magnifyingglass","Library":"books.vertical","Bookmarks":"bookmark",
                  "Recents":"clock","History":"clock.arrow.circlepath","Inbox":"tray","Downloads":"arrow.down.circle",
                  "Favorites":"heart","Photos":"photo","Songs":"music.note"])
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
    for label in ["Recents","Downloads","History","Search","Home","Library","Inbox","Favorites"] {
      let request = try #require(NamedControl("Open Sample Reader and select " + label))
      for symbol in ["trash","trash.fill","ellipsis.circle","plus.circle","minus.circle","power","square.and.arrow.up","xmark.circle","lock","stop.circle"] {
        let image = try rendered([symbol])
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
