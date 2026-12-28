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

  @Test func existingSearchMatchesOnlyExactNativeRequest() {
    #expect(VisibleInput.searchField("",query:"rain",web:true) == .empty)
    #expect(VisibleInput.searchField("",query:"rain",web:false) == .empty)
    #expect(VisibleInput.searchField("rain",query:"rain",web:false) == .alreadyRequested)
    #expect(VisibleInput.searchField("rain",query:"rain",web:true) == .unavailable)
    #expect(VisibleInput.searchField(nil,query:"rain",web:false) == .unavailable)
    #expect(VisibleInput.searchField("old",query:"",web:false) == .unavailable)
    for value in ["rainfall", "Rain", "rain ", " rain", "different", "raïn", " ", "मुंबई"] {
      #expect(VisibleInput.searchField(value,query:"rain",web:false) == .replaceNative)
      #expect(VisibleInput.searchField(value,query:"rain",web:true) == .unavailable)
    }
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
  @Test func browserSearch() {
    for query in ["Mumbai hotels","C++","मुंबई","photosynthesis"] { #expect(VisibleInput.webQuery(query)) }
    for query in ["https://example.org","javascript:alert(1)","example.com","file:///tmp","127.0.0.1","~/Downloads","data:text/html,test","a\nb","!g rain"] {
      #expect(!VisibleInput.webQuery(query))
    }
    #expect(VisibleInput.searchResult(URL(string:"https://search.brave.com/search?q=Mumbai+hotels"),query:"Mumbai hotels"))
    #expect(VisibleInput.searchResult(URL(string:"https://www.google.com/search?q=C%2B%2B"),query:"C++"))
    for other in ["http://search.test/?q=x","https://user@search.test/?q=x","https://search.test:456/?q=x","https://search.test/?q=x&q=z","https://search.test/?q=old"] {
      #expect(!VisibleInput.searchResult(URL(string:other),query:"x"))
    }
  }
}

@MainActor @Suite struct FieldUpdateTests {
  @Test(arguments:["monsoon", "virtual memory", "v", "👨‍👧", "किताब", " "])
  func replaceOldSearch(_ original:String) async {
    var field = original
    var edits = [String]()
    let result = await VisibleInput.write("virtual",inserting:false,delay:.zero,replacingNativeSearch:original,
      valid:{true},value:{field},caret:{nil},edit:{ field = $0; edits.append($0); return true })
    #expect(result == nil)
    #expect(field == "virtual")
    #expect(edits == ["virtual"])
  }

  @Test func redrawAfterReplacementNeverLeavesAPartialWord() async {
    var field = "virtual memory"
    var edits = 0
    let result = await VisibleInput.write("monsoon",inserting:false,delay:.zero,replacingNativeSearch:field,
      valid:{edits == 0},value:{field},caret:{nil},edit:{ field = $0; edits += 1; return true })
    #expect(result == .target)
    #expect(edits == 1)
    #expect(field == "monsoon")
  }

  @Test func delayedReplacementIsReadBackWithoutRetryingTheEdit() async {
    var edits = 0
    var reads = 0
    let result = await VisibleInput.write("मुंबई",inserting:false,delay:.zero,replacingNativeSearch:"orbit",
      valid:{true},value:{
        if edits == 0 { return "orbit" }
        reads += 1
        return reads == 1 ? "orbit" : "मुंबई"
      },caret:{nil},edit:{ _ in edits += 1; return true })
    #expect(result == nil)
    #expect(edits == 1)
    #expect(reads == 2)
  }

  @Test func neverEraseUnexpectedText() async {
    for (old,current,inserting) in [("old","user edit",false), ("","draft",false),
                                   ("café","cafe\u{301}",false), ("old","old",true)] {
      var wrote = false
      let result = await VisibleInput.write("new",inserting:inserting,delay:.zero,replacingNativeSearch:old,
        valid:{true},value:{current},caret:{nil},edit:{ _ in wrote = true; return true })
      #expect(result == .text)
      #expect(!wrote)
    }
  }

  @Test(arguments:["rainfall in Pune", "👩🏽‍🔬 मुंबई", "C++ & café"])
  func delayedCursor(_ query:String) async {
    var field = "", cursor = 0, lag = false
    var writes = 0
    let result = await VisibleInput.write(query,inserting:true,delay:.zero,
      valid:{true},value:{field},caret:{
        defer { cursor = field.utf16.count; lag = false }
        return CFRange(location:lag ? cursor : field.utf16.count,length:0)
      },edit:{ chunk in
        cursor = field.utf16.count
        lag = writes == 0
        field += chunk
        writes += 1
        return true
      })
    #expect(result == nil)
    #expect(field == query && writes == query.filter { !$0.isWhitespace }.count)
  }

  @Test(arguments:["rainfall in Pune", "red fox", "rain  forecast", "tea 🍵", "आज का मौसम"])
  func safariWhitespace(_ query:String) async {
    var field = ""
    var inserted: [String] = []
    let result = await VisibleInput.write(query,inserting:true,delay:.zero,valid:{true},
      value:{ field.last == " " ? String(field.dropLast()) + "\u{a0}" : field },
      caret:{ CFRange(location:field.utf16.count,length:0) },
      edit:{ field += $0; inserted.append($0); return true })
    #expect(result == nil)
    #expect(field.utf16.elementsEqual(query.utf16))
    #expect(inserted.allSatisfy { $0.last?.isWhitespace == false })
  }

  @Test func delayedNativeReadback() async {
    var field = "", lag = false
    var edits = [String]()
    let result = await VisibleInput.write("abc",inserting:false,delay:.zero,
      valid:{true},value:{
        defer { lag = false }
        return lag ? String(field.dropLast()) : field
      },caret:{nil},edit:{ field = $0; edits.append($0); lag = true; return true })
    #expect(result == nil)
    #expect(edits == ["a","ab","abc"])
  }

  @Test(arguments:[VisibleInput.Stop.target, .text, .selection, .timeout, .rejected])
  func stopsWithoutReplay(_ mode:VisibleInput.Stop) async {
    var field = "", writes = 0
    let result = await VisibleInput.write("abc",inserting:true,delay:.zero,
      valid:{ mode != .target || writes == 0 }, value:{field},
      caret:{CFRange(location:field.utf16.count,length:writes == 1 && mode == .selection ? 1 : 0)},
      edit:{ chunk in
        writes += 1
        if mode != .timeout { field += mode == .text ? "foreign" : chunk }
        return mode != .rejected
      })
    #expect(result == mode)
    #expect(writes == 1)
  }
}
