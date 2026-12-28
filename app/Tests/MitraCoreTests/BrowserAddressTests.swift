import Foundation
import Testing
import MitraCore

@Suite struct BrowserAddressTests {
  @Test func chromiumToolbar() {
    #expect(BrowserAddress.recognizes("Address and search bar"))
    #expect(BrowserAddress.recognizes("Search Google or type a URL. Press up or down arrow for auto completions."))
    #expect(BrowserAddress.recognizes("Smart Search Field"))
    #expect(!BrowserAddress.recognizes("Ask anything, find anything…"))
    let chrome = ["AXGroup","AXGroup","AXToolbar","AXGroup"]
    #expect(BrowserAddress.toolbarPath(chrome))
    #expect(!BrowserAddress.toolbarPath(["AXGroup"]))
    for role in ["AXWebArea","AXSheet","AXScrollArea","AXPopover","AXDialog","AXMenu","AXWindow"] {
      #expect(!BrowserAddress.toolbarPath([role] + chrome))
    }
  }

  @Test func emptyOmniboxRequiresEvidence() {
    let caret = CFRange(location:0,length:0)
    #expect(BrowserAddress.isEmpty(value:"",characters:nil,selection:nil))
    #expect(BrowserAddress.isEmpty(value:nil,characters:0,selection:caret))
    #expect(!BrowserAddress.isEmpty(value:"",characters:1,selection:caret))
    #expect(!BrowserAddress.isEmpty(value:nil,characters:0,selection:nil))
    #expect(!BrowserAddress.isEmpty(value:nil,characters:nil,selection:caret))
    #expect(!BrowserAddress.isEmpty(value:"draft",characters:0,selection:caret))
    #expect(!BrowserAddress.isEmpty(value:"",characters:0,selection:CFRange(location:0,length:1)))
  }
}
