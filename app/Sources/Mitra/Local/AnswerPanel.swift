import SwiftUI
import MitraCore

@MainActor final class AnswerPanel: NSPanel {
    init(model: AnswerSession, screen: NSScreen?) {
        let bounds = (screen ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1280, height: 720)
        let width = min(446, bounds.width - 24)
        let frame = NSRect(x: bounds.maxX - width - 12, y: bounds.maxY - 198, width: width, height: 186)
        super.init(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        title = "Mitra answer"
        isReleasedWhenClosed = false
        level = .floating
        isOpaque = false
        backgroundColor = .clear
        hidesOnDeactivate = false
        isMovableByWindowBackground = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        let view = AnswerView(model: model, limit: min(510, max(44, bounds.height - 180))) { [weak self] height in
            guard let self else { return }
            let area = self.screen?.visibleFrame ?? bounds
            let top = min(area.maxY, max(self.frame.maxY, area.minY + height))
            self.setFrame(NSRect(x: self.frame.minX, y: top - height, width: width, height: height), display: true)
        }
        contentView = FirstClickHostingView(rootView: view)
    }
    override var canBecomeKey: Bool { true }
}

struct AnswerView: View {
    @ObservedObject var model: AnswerSession
    let limit: CGFloat
    let resize: (CGFloat) -> Void
    @State private var measured: CGFloat = 70
    @State private var copied = false
    @Environment(\.accessibilityReduceMotion) private var reduce
    private let accent = Color(red: 1, green: 0.72, blue: 0.46)
    private var card: Answer { model.card }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                MitraMark(size: 13).accessibilityHidden(true)
                Text("Mitra").fontWeight(.semibold)
                Spacer()
                Label(model.generating ? "Thinking…" : model.speaking ? "Speaking" : model.screenSession ? "Screen text" : card.hosted ? "Hosted Sarvam" : "On this Mac",
                      systemImage: model.speaking ? "waveform" : model.screenSession ? "text.viewfinder" : card.hosted ? "cloud" : "desktopcomputer")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(model.speaking ? accent : .white.opacity(0.74))
                if model.generating { ProgressView().controlSize(.small) }
                CornerButton(symbol: "xmark", label: "Close answer", action: model.close)
            }
            .overlay {
                Capsule().fill(.white.opacity(0.3)).frame(width: 32, height: 3)
                    .frame(width: 80, height: 22).overlay(PanelDragHandle()).accessibilityHidden(true)
            }
            ScrollViewReader { reader in
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    if card.chart == nil {
                        Text(card.question).font(.system(size: 13, weight: .medium)).lineSpacing(2)
                            .foregroundStyle(.white.opacity(0.76))
                            .padding(.leading, 10)
                            .overlay(alignment: .leading) { Capsule().fill(accent.opacity(0.65)).frame(width: 2) }
                    }
                    if let error = card.error {
                        Text(error)
                        Button(card.hosted ? "Open Cloud settings" : "Open Accounts", action: card.hosted ? model.onCloud : model.onSettings).foregroundStyle(accent)
                    } else {
                        if !card.title.isEmpty {
                            Text(card.title).font(.system(size: 23, weight: .semibold, design: .rounded))
                        }
                        if !card.summary.isEmpty {
                            Text(card.summary).font(.system(size: 16)).lineSpacing(4)
                                .foregroundStyle(model.spokenLine == 0 ? accent : .white).id(0)
                        }
                        if let chart = card.chart { bars(chart) }
                        if card.layout == "sequence" && !card.points.isEmpty { flow }
                        ForEach(card.points.indices, id: \.self) { index in
                            point(index).id(index + 1).transition(reduce ? .identity : .opacity.combined(with: .move(edge: .bottom)))
                        }
                    }
                }
                .font(.system(size: 15))
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .fixedSize(horizontal: false, vertical: true)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { measured = $0 }
            }
            .frame(height: min(limit, max(44, measured + 2)))
            .scrollBounceBehavior(.basedOnSize)
            .id(card.question)
            .onChange(of: model.spokenLine) { _, line in
                guard let line else { return }
                withAnimation(reduce ? nil : .easeOut(duration: 0.22)) {
                    reader.scrollTo(line, anchor: .center)
                }
            }
            }
            Divider().overlay(.white.opacity(0.09))
            HStack(spacing: 14) {
                if model.generating {
                    Button("Stop", systemImage: "stop.fill", action: model.cancel)
                } else {
                    Button(card.error == nil ? (card.hosted ? "New question" : "Follow up") : "Edit question", systemImage: "arrow.turn.down.right", action: model.onFollowUp)
                        .fontWeight(.semibold).foregroundStyle(Color(white: 0.1))
                        .padding(.horizontal, 13).frame(height: 31)
                        .background(accent, in: Capsule())
                        .contentShape(Capsule())
                    Spacer()
                    if !card.text.isEmpty && card.error == nil {
                        Button(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(card.text, forType: .string)
                            copied = true
                        }
                        Button(model.speaking ? "Stop" : "Listen", systemImage: model.speaking ? "stop.fill" : "speaker.wave.2") {
                            model.listen()
                        }
                    }
                }
            }.frame(height: 32)
        }
        .padding(.horizontal, 19).padding(.vertical, 14)
        .font(.system(size: 13)).foregroundStyle(.white)
        .buttonStyle(.plain).colorScheme(.dark)
        .background(LinearGradient(colors: [Color(white: 0.145), Color(white: 0.066)], startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 23))
        .overlay(RoundedRectangle(cornerRadius: 23).strokeBorder(.white.opacity(0.16)))
        .padding(7)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { resize($0) }
        .onChange(of: card.question) { copied = false }
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(1.6))
            if !Task.isCancelled { copied = false }
        }
        .animation(reduce ? nil : .easeOut(duration: 0.18), value: card.points.count)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private var tones: [Color] {
        card.layout == "comparison" ? [accent, .mint, .cyan, Color(red: 0.83, green: 0.72, blue: 1)] : [accent]
    }
    private var flow: some View {
        HStack(spacing: 8) {
            ForEach(card.points.indices, id: \.self) { i in
                let lit = model.spokenLine == i + 1
                if i > 0 {
                    Image(systemName: "arrow.right").foregroundStyle(.white.opacity(0.55))
                }
                let tone = tones[i % tones.count]
                Button { model.listen(from: i + 1) } label: {
                    VStack(spacing: 5) {
                        if lit {
                            Image(systemName: "waveform").frame(height: 14)
                        } else {
                            Text("0" + String(i + 1)).monospacedDigit().frame(height: 14)
                        }
                        Text(card.points[i].label).multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .font(.system(size: 12, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .padding(.vertical, 6)
                    .foregroundStyle(tone)
                    .background(tone.opacity(lit ? 0.24 : 0.10), in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(lit ? tone : .clear))
                    .contentShape(Rectangle())
                }
                .disabled(model.generating)
                .help("Listen from this step")
                .accessibilityLabel("Listen from step " + String(i + 1) + ", " + card.points[i].label)
            }
        }
    }

    private func point(_ i: Int) -> some View {
        let item = card.points[i]
        let color = tones[i % tones.count]
        return HStack(alignment: .top, spacing: 12) {
            if model.spokenLine == i + 1 {
                Image(systemName: "waveform").foregroundStyle(color).frame(width: 25, height: 25)
                    .accessibilityLabel("Speaking")
            } else if card.layout == "sequence" {
                Text(String(i + 1)).font(.system(size: 13, weight: .bold, design: .rounded))
                    .frame(width: 25, height: 25).background(color.opacity(0.16), in: Circle()).foregroundStyle(color)
            } else {
                Capsule().fill(color).frame(width: 3, height: 20).frame(width: 25).accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(item.label).font(.system(size: 15, weight: .semibold)).foregroundStyle(color)
                Text(item.detail).font(.system(size: 14)).lineSpacing(3).foregroundStyle(.white.opacity(0.88))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(card.layout == "comparison" ? 12 : 0)
        .background(.white.opacity(card.layout == "comparison" ? 0.055 : 0), in: RoundedRectangle(cornerRadius: 13))
    }

    private func bars(_ chart: ChartRequest) -> some View {
        let low = min(0, chart.bars.map(\.value).min() ?? 0)
        let high = max(0, chart.bars.map(\.value).max() ?? 0)
        let span = high == low ? 1 : high - low
        return ForEach(chart.bars.indices, id: \.self) { i in
            let bar = chart.bars[i]
            VStack(spacing: 6) {
                HStack { Text(bar.label); Spacer(); Text(bar.value.formatted()).monospacedDigit() }
                GeometryReader { geo in
                    let unit = geo.size.width / span
                    Capsule().fill(.white.opacity(0.09))
                    Capsule().fill(bar.value < 0 ? accent : Color.mint)
                        .frame(width: abs(bar.value) * unit)
                        .offset(x: (min(bar.value, 0) - low) * unit)
                    Rectangle().fill(.white.opacity(0.75)).frame(width: 1).offset(x: -low * unit)
                }.frame(height: 9)
            }
            .padding(6)
            .background(.white.opacity(model.spokenLine == i + 1 ? 0.11 : 0), in: RoundedRectangle(cornerRadius: 9))
            .accessibilityElement(children: .combine).id(i + 1)
        }
    }
}
