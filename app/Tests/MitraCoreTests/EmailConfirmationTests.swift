import Testing
import Foundation
import MitraCore

@Test func confirmationReturnsToMitra() throws {
  for resend in [true, false] {
    let route = try #require(URLComponents(string: EmailConfirmation.path(resend: resend)))
    #expect(route.path == (resend ? "/auth/v1/resend" : "/auth/v1/signup"))
    #expect(route.queryItems == [URLQueryItem(name:"redirect_to",value:"https://mitra-mac.vercel.app/confirmed.html")])
  }
}

@Test func confirmationAddressesAndErrors() {
  for input in ["", "a@", "@example.org", "a@@example.com", "a@ex ample.com", "a@.com", "a@site.", "a@b..c"] {
    #expect(!EmailConfirmation.validAddress(input))
  }
  #expect(EmailConfirmation.validAddress(" hello+mac@example.org "))
  #expect(EmailConfirmation.validAddress("a@b.co.in"))
  #expect(EmailConfirmation.message(code:"email_not_confirmed",status:400).contains("Confirm"))
  #expect(EmailConfirmation.message(code:nil,status:429).contains("later"))
  #expect(!EmailConfirmation.message(code:"unknown server data",status:422).contains("unknown"))
}
