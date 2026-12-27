import Foundation
import Testing
@testable import MitraCore

@Suite struct CoworkWindowTextTests {
  @Test func requiresConsentAndBothPermissions() {
    for bits in 0..<16 {
      let result = CoworkWindowText.permitted(enabled:bits&1 != 0,accessibility:bits&2 != 0,
        recording:bits&4 != 0,secureInput:bits&8 != 0,bundle:"com.example.Player",excluded:[])
      #expect(result == (bits == 7))
    }
  }

  @Test(arguments:["com.example.PRIVATE", "com.example.private.child", "com.apple.Terminal",
    "com.apple.keychainaccess", "com.apple.Passwords", "app.mitra.mac", "com.apple.SecurityAgent", ""])
  func excludesApps(_ id:String) {
    #expect(!CoworkWindowText.permitted(enabled:true,accessibility:true,recording:true,secureInput:false,
                                        bundle:id,excluded:["com.example.private"]))
  }

  @Test func requiresExactControlOverlapAndAnEmptyName() {
    let window = CGRect(x:120,y:100,width:850,height:400)
    let label = CGRect(x:150,y:120,width:58,height:18)
    let tab = label.insetBy(dx:-10,dy:-8)
    func matches(_ rect:CGRect, name:String? = nil, help:String? = nil, role:String = "AXTab", sub:String? = nil) -> Bool {
      CoworkWindowText.identifies(label,control:rect,window:window,title:name,description:help,role:role,subrole:sub)
    }
    #expect(matches(tab))
    #expect(matches(tab,role:"AXRadioButton"))
    #expect(matches(tab,role:"AXButton",sub:"AXSearchButton"))
    #expect(!matches(tab,role:"AXButton"))
    #expect(!matches(tab,role:"AXTextField"))
    #expect(!matches(tab,name:"Delete"))
    #expect(!matches(tab,help:"Send"))
    #expect(!matches(tab.offsetBy(dx:15,dy:0)))
    #expect(!matches(window))
    #expect(!matches(.zero))
  }
}
