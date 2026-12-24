// Tests for TabMatch.swift: reading what the browsers print, and finding the tab the user means.
import Foundation
import Testing

@testable import MitraCore

private let printed = """
  101\t1\tPull requests · jaibhasin/mitra\thttps://github.com/jaibhasin/mitra/pulls
  101\t2\tKesariya - YouTube\thttps://www.youtube.com/watch?v=abc&secret=1
  102\t7\tA title\twith a tab\thttps://example.com/x

  junk line
  """

@Test func readsTabsAndKeepsOnlyTheSite() {
  let tabs = readTabs(printed, browser: "Chrome")
  #expect(tabs.count == 3)
  #expect(tabs[0] == BrowserTab(browser: "Chrome", window: 101, tab: 1, title: "Pull requests · jaibhasin/mitra", site: "github.com"))
  #expect(tabs[1].site == "youtube.com")
  #expect(tabs[2].title == "A title with a tab")
  #expect(!tabList(tabs).contains("secret"))
}

@Test func findsTheTabTheUserMeans() {
  let tabs = readTabs(printed, browser: "Chrome")
  #expect(bestTab("my GitHub tab", in: tabs) == .one(tabs[0]))
  #expect(bestTab("kesariya", in: tabs) == .one(tabs[1]))
  #expect(bestTab("netflix", in: tabs) == .none)
  #expect(bestTab("the tab", in: tabs) == .none)
  let bank = BrowserTab(browser: "Safari", window: 1, tab: 2, title: "Digital banking", site: "mybank.example")
  #expect(bestTab("git", in: [bank, tabs[0]]) == .one(tabs[0]))  // a word's start, not anywhere inside
  let two = tabs + [BrowserTab(browser: "Safari", window: 1, tab: 1, title: "GitHub issues", site: "github.com")]
  if case .several(let some) = bestTab("github", in: two) { #expect(some.count == 2) } else { Issue.record("two GitHub tabs") }
}

@Test func aSafariTabIsFoundAgainAfterTabsMoved() {
  let docs = BrowserTab(browser: "Safari", window: 1, tab: 2, title: "Docs", site: "openui.com")
  let news = BrowserTab(browser: "Safari", window: 1, tab: 1, title: "News", site: "bbc.com")
  #expect(sameSafariTab(docs, in: [news, docs]) == docs)
  let moved = BrowserTab(browser: "Safari", window: 1, tab: 3, title: "Docs", site: "openui.com")
  #expect(sameSafariTab(docs, in: [news, BrowserTab(browser: "Safari", window: 1, tab: 2, title: "Mail", site: "gmail.com"), moved]) == moved)
  #expect(sameSafariTab(docs, in: [news]) == nil)
  #expect(sameSafariTab(docs, in: [moved, BrowserTab(browser: "Safari", window: 1, tab: 4, title: "Docs", site: "openui.com")]) == nil)
}
