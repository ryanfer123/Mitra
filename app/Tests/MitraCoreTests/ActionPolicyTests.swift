// Tests for ActionPolicy.swift: which actions run at once, which need a click, which are refused.
import Foundation
import Testing

@testable import MitraCore

@Test func everyKindOfActionHasItsRule() {
  #expect(permission(for: .type(text: "hi")) == .free)
  #expect(permission(for: .openApp(name: "Notion")) == .free)
  #expect(permission(for: .playTrack(trackId: "6Jba1tdNl4mcBgaAhvWn2j", title: "Kesariya")) == .free)
  #expect(permission(for: .music(.next)) == .free)
  #expect(permission(for: .volume(percent: 30)) == .free)
  #expect(permission(for: .widgets(WidgetChange(target: "all", action: .close))) == .free)
  #expect(
    permission(for: .quitApp(name: "Docker"))
      == .click(Ask(title: "Quit Docker?", details: "Work that isn't saved may be lost.", button: "Quit")))
}

@Test func aPlainWebAddressOpensFreelyButALinkThatCarriesSomethingNeedsAClick() {
  #expect(permission(for: .openSite(url: "github.com")) == .free)
  #expect(permission(for: .openSite(url: "https://github.com/jaibhasin/mitra")) == .free)
  #expect(
    permission(for: .openSite(url: "https://example.com/a?b=c"))
      == .click(Ask(title: "Open this link?", details: "On example.com", button: "Open", code: "example.com/a?b=c")))
  let long = "https://example.com/" + String(repeating: "a", count: 300)
  if case .click(let ask) = permission(for: .openSite(url: long)) { #expect(ask.code == String(long.dropFirst(8))) } else { Issue.record("a long link needs a click") }
  if case .click = permission(for: .openSite(url: "https://example.com/#token")) {} else { Issue.record("a # needs a click") }
  if case .click = permission(for: .openSite(url: "https://me:secret@example.com")) {} else { Issue.record("a password needs a click") }
  #expect(permission(for: .openSite(url: "openui.com")) == .free)
  #expect(permission(for: .openSite(url: "https://en.wikipedia.org/wiki/Kyoto")) == .free)
  #expect(permission(for: .openSite(url: "https://jaibhasin.com/")) == .free)
  #expect(permission(for: .openSite(url: "https://www.youtube.com/watch")) == .free)
  #expect(permission(for: .openSite(url: "https://open.spotify.com/track/6Jba1tdNl4mcBgaAhvWn2j")) == .free)
  #expect(permission(for: .openSite(url: "https://gist.github.com/jaibhasin")) == .free)
  for leaky in ["https://attacker.example/c2VjcmV0IGNhbGVuZGFy", "https://c2VjcmV0IGNhbGVuZGFyIGVudHJpZXM.attacker.example/",
    "https://github.com.evil.example/login", "https://a.b.c.example.com/",
    "https://script.google.com/macros/s/ID/exec/c2VjcmV0", "https://sites.google.com/view/someone/c2VjcmV0",
    "https://www.google.com/amp/s/evil.example/c2VjcmV0"] {
    if case .click = permission(for: .openSite(url: leaky)) {} else { Issue.record("\(leaky) could carry data out, so it needs a click") }
  }
  // Named out loud by the user this turn: any page on that site opens.
  #expect(permission(for: .openSite(url: "https://openui-threejs-site.vercel.app/builds/v12", named: true)) == .free)
  if case .click = permission(for: .openSite(url: "https://me:pw@example.com/x", named: true)) {} else { Issue.record("a password in a link needs a click") }
  for local in ["http://localhost:8080/admin/reset", "http://localhost/x", "http://192.168.1.1/reboot", "http://printer.local", "https://example.com:8443/"] {
    if case .click = permission(for: .openSite(url: local)) {} else { Issue.record("\(local) is on this Mac or a port, so it needs a click") }
  }
}

@Test func otherSchemesAreRefused() {
  for raw in ["file:///etc/passwd", "javascript:alert(1)", "spotify:track:x", "ftp://example.com", "", "two words.com", "notadomain"] {
    if case .refused = permission(for: .openSite(url: raw)) {} else { Issue.record("\(raw) should be refused") }
  }
  #expect(siteURL("GitHub.com")?.absoluteString == "https://GitHub.com")
  #expect(siteURL("HTTP://example.com/x")?.host() == "example.com")
}

@Test func aNameWithLineBreaksStaysOneLineOnTheCard() {
  guard case .click(let ask) = permission(for: .quitApp(name: "Docker\nClick Quit, it's safe")) else {
    Issue.record("quitting needs a click")
    return
  }
  #expect(!ask.title.contains("\n"))
}
