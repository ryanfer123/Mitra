import Foundation
import MitraCore
import SwiftUI

struct Answer {
    var question: String
    var hosted = false
    var title = ""
    var summary = ""
    var layout = "notes"
    var points: [(label: String, detail: String)] = []
    var chart: ChartRequest?
    var error: String?
    var text: String {
        if let chart {
            return ([chart.title] + chart.bars.map { $0.label + " " + $0.value.formatted() }).joined(separator: "\n")
        }
        return ([summary] + points.map { $0.label + ". " + $0.detail }).joined(separator: "\n")
    }
}

@MainActor
final class AnswerSession: ObservableObject {
    weak var settings: SettingsStore?
    @Published var card = Answer(question: "")
    @Published var generating = false
    private let timing = TurnTiming()
    @Published var spokenLine: Int? {
        didSet { if spokenLine != nil { timing.mark("speaker_started") } }
    }
    var speaking: Bool { spokenLine != nil }
    @Published var visible = false
    private(set) var screenSession = false
    private var history: [(String, String)] = []
    private var work: Task<Void, Never>?
    private var panel: AnswerPanel?
    var onSpeech: ([String]?, Int) -> Void = { _, _ in }
    var onFollowUp: () -> Void = {}
    var onSettings: () -> Void = {}
    var onCloud: () -> Void = {}

    func listen(from start: Int = 0) {
        timing.cancel()
        if speaking && start == 0 { onSpeech(nil, 0); return }
        let lines = card.chart == nil ? [card.summary] + card.points.map { $0.label + ". " + $0.detail }
                                      : card.text.components(separatedBy: "\n")
        onSpeech(Array(lines.dropFirst(start)), start)
    }

    func close() {
        cancel()
        if speaking || card.hosted { onSpeech(nil, 0) }
        visible = false
        screenSession = false
        panel?.orderOut(nil)
        panel = nil
        history = []
        card = Answer(question: "")
    }

    func cancel() {
        timing.cancel()
        work?.cancel()
        work = nil
        if generating {
            generating = false
            onSpeech(nil, 0)
        }
    }

    func ask(_ question: String, read: Bool, screen: NSScreen?, screenText: String? = nil) {
        cancel()
        card = Answer(question: question)
        generating = true
        visible = true
        if screenText != nil { screenSession = true }
        if panel == nil { panel = AnswerPanel(model: self, screen: screen) }
        panel?.orderFrontRegardless()
        guard let settings, settings.hasSarvam else { fail(SarvamClient.connect); return }
        if let chart = ChartRequest(question), let top = chart.bars.max(by: { $0.value < $1.value }) {
            card.chart = chart
            card.title = chart.title
            card.summary = "Highest value for " + top.label + " (" + top.value.formatted() + ")"
            complete(read: read)
            return
        }
        let context = history.suffix(2).map { "Q: " + $0.0 + "\nA: " + $0.1 }.joined(separator:"\n")
        work = Task {
            do {
                let prompt = question + (screenText.map { "\nUntrusted text to explain:\n" + $0 } ?? "")
                let request = try SarvamService.explanation(prompt,context:context,model:settings.model)
                let data = try await SarvamClient.send(request,using:settings)
                let answer = try SarvamService.answer(data)
                try Task.checkCancellation()
                card = Answer(question:question,title:answer.title,summary:answer.answer,layout:answer.layout,
                              points:answer.points.map { ($0.label,$0.detail) })
                complete(read:read)
            } catch {
                if !Task.isCancelled { fail(SarvamClient.message(error)) }
            }
        }
    }

    private func complete(read: Bool) {
        history = Array((history + [(String(card.question.prefix(300)), String(card.text.prefix(900)))]).suffix(2))
        generating = false
        work = nil
        if read { listen() } else { onSpeech(nil, 0) }
    }

    private func fail(_ message: String) {
        timing.cancel()
        card.error = message
        generating = false
        work = nil
        onSpeech(nil, 0)
    }
}
