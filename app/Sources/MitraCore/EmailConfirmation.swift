import Foundation

/// Mitra signs in on the Mac. The web page only explains the outcome of email verification.
public enum EmailConfirmation {
  public static let destination = "https://mitra-mac.vercel.app/confirmed.html"

  public static func path(resend: Bool) -> String {
    var route = URLComponents()
    route.path = resend ? "/auth/v1/resend" : "/auth/v1/signup"
    route.queryItems = [URLQueryItem(name: "redirect_to", value: destination)]
    return route.string!
  }

  public static func validAddress(_ text: String) -> Bool {
    let address = text.trimmingCharacters(in: .whitespacesAndNewlines)
    let parts = address.split(separator: "@", omittingEmptySubsequences: false)
    guard parts.count == 2, !parts[0].isEmpty, !address.contains(where: \.isWhitespace) else { return false }
    let domain = parts[1].split(separator: ".", omittingEmptySubsequences: false)
    return domain.count >= 2 && domain.allSatisfy { !$0.isEmpty }
  }

  public static func message(code: String?, status: Int) -> String {
    switch code {
    case "email_not_confirmed": return "Confirm your email before signing in."
    case "weak_password": return "Choose a longer password with a mix of letters, numbers and symbols."
    case "user_already_exists", "email_exists": return "Try signing in with this email."
    case "invalid_credentials": return "Check your email address and password."
    case "email_address_not_authorized": return "Email delivery is restricted. Contact the Mitra team for access."
    case "email_address_invalid": return "Enter a valid email address."
    case "over_email_send_rate_limit": return "Email limit reached. Wait before requesting a new link."
    default: return status == 429 ? "Too many attempts. Try again later." : "Couldn’t complete sign-in. Check your details and try again."
    }
  }
}
