import Foundation

/// Derive a format locally. Only the formatting rule is included with the audio.
public enum DraftDestination {
  public static func context(for bundle: String?) -> DictationClip.Context {
    switch bundle?.lowercased() {
    case "com.apple.mail", "com.microsoft.outlook": .mail
    case "com.apple.mobilenotes", "com.apple.notes", "com.apple.textedit": .notes
    case "com.apple.ichat", "com.tinyspeck.slackmacgap", "net.whatsapp.whatsapp", "com.apple.messages": .chat
    default: .plain
    }
  }

  /// Unknown destinations and editors with embedded shells get a manual copy action.
  public static func permitsInsertion(_ text: String, bundle: String?, box: TextBox?, sameField: Bool) -> Bool {
    guard let id = bundle?.lowercased(), !id.isEmpty, sameField else { return false }
    let editors = ["com.microsoft.vscode", "com.todesktop.230313mzl4w4u92", "com.jetbrains.", "dev.zed.", "com.exafunction.windsurf"]
    guard !editors.contains(where: { id.hasPrefix($0) }) else { return false }
    return typingPlan(text, box: box, sameBox: sameField, isTerminal: isTerminal(bundleID: id)) == .paste(text)
  }
}
