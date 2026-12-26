import Testing
import MitraCore

@Test func coworkRoutesDirectRequests() {
  for request in ["Show me the stopwatch", "Cowork, show the stop watch", "Could you please open the stopwatch?",
                  "Switch to stopwatch in Clock", "Please show me the stopwatch."] {
    #expect(DesktopRequest(request) == .operate("Open Clock and show the stopwatch."))
  }
  for request in ["Open Clock and show the stopwatch.", "Launch Calculator", "Could you open Maps and zoom in?",
                  "Switch to Calendar", "Open the Clock app, then show timers"] {
    #expect(DesktopRequest(request) == .operate(request))
    #expect(DesktopRequest("Co work, " + request) == .operate(request))
  }
  #expect(DesktopRequest("Open Calendar") == nil)
  #expect(DesktopRequest("Cowork, open Calendar") == .operate("open Calendar"))
  #expect(DesktopRequest("Cowork, read a PDF") == .document)
  #expect(DesktopRequest("Cowork, focus for 25 minutes") == .focus(25))
  #expect(Command(Cowork.task("Cowork, scan my downloads")) == .downloads)
  #expect(Cowork.task("Co-work: Plan two days in Mumbai.") == "Plan two days in Mumbai.")
  #expect(Cowork.task("Coworking in Mumbai") == "Coworking in Mumbai")
}

@Test func coworkQuestionsAndUnrelatedTasksStayOutOfMacControls() {
  for text in ["How can I open Clock?", "Don't open Clock", "Open Clock and do not start a timer",
               "Show me notes on solar power", "Draw a 3D motor", "Plan two days in Mumbai",
               "Translate open Clock to Hindi", "Explain calendars", "Open Clockwork", "Remind me to open Clock",
               "Open Clock " + String(repeating: "a",count: 520)] {
    #expect(DesktopRequest("Cowork, " + text) == nil)
    #expect(DesktopRequest(text) == nil)
  }
}
