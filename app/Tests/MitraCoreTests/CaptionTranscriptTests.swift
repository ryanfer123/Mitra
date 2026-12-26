import Testing
import MitraCore

@Suite struct CaptionTranscriptTests {
    @Test func preparedSpeechIsHiddenUntilPlayback() {
        var captions = CaptionTranscript()
        captions.receive(2, "Not spoken yet")
        captions.receive(0, "First")
        #expect(captions.current == nil)
        #expect(captions.transcript.isEmpty)
        captions.start(0)
        #expect(captions.current == "First")
        #expect(captions.transcript == "First")
        captions.start(2)
        #expect(captions.transcript == "First\nNot spoken yet")
    }

    @Test func lateWordsAndCorrectionsKeepPlaybackOrder() {
        var captions = CaptionTranscript()
        captions.start(5)
        captions.start(9)
        captions.receive(9, "Second")
        captions.receive(5, "First")
        captions.receive(9, "Second sentence")
        captions.start(9)
        #expect(captions.current == "Second sentence")
        #expect(captions.transcript == "First\nSecond sentence")
    }

    @Test func blankFinalPacketDoesNotEraseSpeech() {
        var captions = CaptionTranscript()
        captions.start(1)
        captions.receive(1, "হ্যালো")
        captions.receive(1, "  \n")
        #expect(captions.current == "হ্যালো")
    }

    @Test(arguments: ["कैसे हैं आप?", "नमस्कार", "প্রথম ট্রেন কখন?", "നമസ്കാരം", "ಹಲೋ", "வணக்கம்", "తెలుగు", "ਸਤ ਸ੍ਰੀ ਅਕਾਲ", "કેમ છો?", "Go 👩🏽‍🚀!"])
    func fullTextSurvivesCompactPresentation(_ sample: String) {
        var captions = CaptionTranscript()
        let long = String(repeating: sample + "\n", count: 60)
        captions.start(0)
        captions.receive(0, long)
        #expect(captions.current == long)
        #expect(captions.transcript == long)
    }
}
