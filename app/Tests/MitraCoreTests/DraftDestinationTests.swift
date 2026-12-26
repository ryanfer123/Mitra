import Testing
import MitraCore

struct DraftDestinationTests {
  @Test(arguments: ["com.apple.mail","com.microsoft.Outlook"])
  func email(_ id: String) { #expect(DraftDestination.context(for: id) == .mail) }

  @Test(arguments: ["com.apple.iChat", "com.tinyspeck.slackmacgap","net.whatsapp.WhatsApp"])
  func messages(_ id: String) { #expect(DraftDestination.context(for: id) == .chat) }

  @Test func context() {
    #expect(DraftDestination.context(for: "com.apple.Notes") == .notes)
    #expect(DraftDestination.context(for: nil) == .plain)
    #expect(DraftDestination.context(for: "com.apple.mail.other") == .plain)
  }

  @Test(arguments: ["com.apple.Terminal","com.googlecode.iterm2","com.mitchellh.ghostty","com.microsoft.VSCode","com.jetbrains.pycharm",""])
  func manualOnly(_ bundle: String) {
    #expect(!DraftDestination.permitsInsertion("echo",bundle:bundle,box:TextBox(state:.ready),sameField:true))
  }

  @Test func guardField() {
    let ready = TextBox(state:.ready)
    let notes = "com.apple.Notes"
    #expect(!DraftDestination.permitsInsertion("Test",bundle:nil,box:ready,sameField:true))
    #expect(!DraftDestination.permitsInsertion("Test",bundle:notes,box:ready,sameField:false))
    #expect(!DraftDestination.permitsInsertion("Test",bundle:notes,box:TextBox(state:.password),sameField:true))
    #expect(!DraftDestination.permitsInsertion("Test",bundle:notes,box:nil,sameField:true))
    #expect(!DraftDestination.permitsInsertion("Test\n",bundle:notes,box:ready,sameField:true))
    #expect(DraftDestination.permitsInsertion("नमस्ते\nMeeting at 3.",bundle:notes,box:ready,sameField:true))
  }
}
