import Foundation
import Testing
@testable import MitraCore

@Suite struct VisibleInputTests {
  @Test(arguments:["café","👩🏽‍🔬","मुंबई","mix + C++"]) func insertOnlyAfterConfirmedPrefix(_ term:String) {
    let end = term.utf16.count
    let caret = CFRange(location:end,length:0)
    #expect(VisibleInput.insertion(previous:term,next:term + " test",caret:caret) == " test")
    #expect(VisibleInput.insertion(previous:term,next:term,caret:caret) == nil)
    #expect(VisibleInput.insertion(previous:term,next:"other",caret:caret) == nil)
    #expect(VisibleInput.insertion(previous:term,next:term + "\n",caret:caret) == nil)
    #expect(VisibleInput.insertion(previous:term,next:term + " test",caret:CFRange(location:end-1,length:0)) == nil)
    #expect(VisibleInput.insertion(previous:term,next:term + " test",caret:CFRange(location:end,length:1)) == nil)
  }

  @Test func unicodeTyping() {
    for line in ["café hotels","日本語","मुंबई","👩🏽‍🔬 lab","C++ & a+b","a\u{301}","\u{915}\u{94D}\u{937}"] {
      let keys = VisibleInput.prefixes(line)
      #expect(keys.last == line)
      #expect(keys.count == line.count)
      for (index,key) in keys.enumerated() { #expect(key == String(line.prefix(index+1))) }
    }
    #expect(VisibleInput.prefixes(String(repeating:"a",count:499)).count <= 80)
    for invalid in ["", " ", "tab\tkey", "x\nsubmit", "\u{202e}abc",String(repeating:"x",count:501)] {
      #expect(VisibleInput.prefixes(invalid).isEmpty)
    }
  }
  @Test func validatedOriginAndQuery() {
    #expect(VisibleInput.trusted(VisibleInput.home))
    #expect(VisibleInput.trusted(URL(string:"https://duckduckgo.com/?t=brave&origin=funnel_home_website")))
    #expect(!VisibleInput.trusted(URL(string:"https://duckduckgo.com/?redirect=abc")))
    for other in ["http://duckduckgo.com","https://duckduckgo.com.evil.test/","https://duckduckgo.com@other.test","https://duckduckgo.com:456","https://duckduckgo.com/settings","https://duckduckgo.com/?q=x","https://duckduckgo.com/#a"] {
      #expect(!VisibleInput.trusted(URL(string:other)))
    }
    #expect(VisibleInput.trusted(URL(string:"https://duckduckgo.com/?ia=web&q=Mumbai+hotels"),result:"Mumbai hotels"))
    #expect(VisibleInput.trusted(URL(string:"https://duckduckgo.com/?q=C%2B%2B"),result:"C++"))
    #expect(!VisibleInput.trusted(URL(string:"https://duckduckgo.com/?q=x&q=z"),result:"x"))
    #expect(!VisibleInput.trusted(URL(string:"https://duckduckgo.com/?q=old"),result:"new"))
  }
}
