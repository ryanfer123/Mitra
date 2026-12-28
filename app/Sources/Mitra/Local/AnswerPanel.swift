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
    private let accent = MitraMark.accent
    @State private var ranked = false
    @Environment(\.isStill) private var still
    private var card: Answer { model.card }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 8) {
                MitraMark(size: 13).accessibilityHidden(true)
                Text("Mitra").fontWeight(.semibold)
                Spacer()
                Label(model.speaking ? "Speaking" : model.generating ? "Thinking…" : model.screenSession ? "Sarvam · shared text" : card.hosted ? "Hosted Sarvam" : "On this Mac",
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
                            Text(card.title).font(.system(size: 22, weight: .semibold)).tracking(-0.45)
                        }
                        if !card.summary.isEmpty {
                            Text(card.summary).font(.system(size: 16)).lineSpacing(4)
                                .foregroundStyle(model.spokenLine == 0 ? accent : .white).id(0)
                        }
                        if let chart = card.chart { bars(chart) }
                        if !card.points.isEmpty {
                            Divider().overlay(.white.opacity(0.08))
                        }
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
            .frame(height: still ? nil : min(limit, max(44, measured + 2)))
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
        .background(MitraMark.surface,
                    in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(.white.opacity(0.16)))
        .padding(7)
        .fixedSize(horizontal: false, vertical: true)
        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { resize($0) }
        .onChange(of: card.question) { copied = false; ranked = false }
        .task(id: copied) {
            guard copied else { return }
            try? await Task.sleep(for: .seconds(1.6))
            if !Task.isCancelled { copied = false; ranked = false }
        }
        .animation(reduce ? nil : .easeOut(duration: 0.18), value: card.points.count)
        .frame(maxHeight: .infinity, alignment: .top)
    }

    private func point(_ i: Int) -> some View {
        let item = card.points[i]
        let speaking = model.spokenLine == i + 1
        let sequence = card.layout == "sequence"
        let comparison = card.layout == "comparison"
        return HStack(alignment: .top, spacing: 12) {
            if sequence {
                VStack(spacing: 4) {
                    Text(String(i + 1)).font(.system(size: 12, weight: .semibold).monospacedDigit())
                        .frame(width: 23, height: 23)
                        .foregroundStyle(speaking ? MitraMark.surface : accent)
                        .background(accent.opacity(speaking ? 1 : 0.14), in: Circle())
                    if i < card.points.count - 1 {
                        Rectangle().fill(accent.opacity(0.32)).frame(width: 1)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(item.label).font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(speaking || comparison ? accent : .white)
                Text(item.detail).font(.system(size: 14)).lineSpacing(3).foregroundStyle(.white.opacity(0.82))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            listenButton(i, label: item.label)
        }
        .padding(comparison ? 12 : 0)
        .background(.white.opacity(comparison ? 0.055 : 0), in: RoundedRectangle(cornerRadius: 11))
    }

    private func listenButton(_ i: Int, label: String) -> some View {
        let active = model.spokenLine == i + 1
        return Button {
            if active { model.listen() } else { model.listen(from: i + 1) }
        } label: {
            Image(systemName: active ? "stop.fill" : "speaker.wave.2")
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(active ? accent : .white.opacity(0.72))
                .frame(width: 24, height: 24).contentShape(Rectangle())
        }
        .disabled(model.generating)
        .help(active ? "Stop speech" : "Listen from " + label)
        .accessibilityLabel(active ? "Stop speech" : "Listen from " + label)
    }

    private func bars(_ chart: ChartRequest) -> some View {
        let low = min(0, chart.bars.map(\.value).min() ?? 0)
        let high = max(0, chart.bars.map(\.value).max() ?? 0)
        let span = high == low ? 1 : high - low
        let indices = Array(chart.bars.indices)
        let order = ranked ? indices.sorted { chart.bars[$0].value > chart.bars[$1].value } : indices
        return VStack(spacing: 8) {
            HStack {
                Text("\(indices.count) values").foregroundStyle(.secondary)
                Spacer()
                Button(ranked ? "Original order" : "Highest first",
                       systemImage: ranked ? "arrow.uturn.backward" : "arrow.down.to.line") {
                    withAnimation(reduce ? nil : .snappy(duration: 0.23)) { ranked.toggle() }
                }.foregroundStyle(accent)
            }
            .font(.system(size: 12, weight: .medium))
            ForEach(order, id: \.self) { i in
                let bar = chart.bars[i]
                HStack(spacing: 10) {
                    VStack(spacing: 6) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(bar.label)
                            Spacer()
                            Text(bar.value.formatted()).fontWeight(.semibold).monospacedDigit()
                        }
                        GeometryReader { geo in
                            let width = geo.size.width
                            Capsule().fill(.white.opacity(0.075))
                            Capsule().fill(bar.value < 0 ? Color(red: 1, green: 0.62, blue: 0.57) : MitraMark.teal)
                                .frame(width: width * (abs(bar.value) / span))
                                .offset(x: width * ((min(bar.value, 0) - low) / span))
                            if low < 0 && high > 0 {
                                Rectangle().fill(.white.opacity(0.75)).frame(width: 1).offset(x: width * (-low / span))
                            }
                        }.frame(height: 7)
                    }
                    .accessibilityElement(children: .combine)
                    listenButton(i, label: bar.label)
                }
                .padding(.vertical, 5).padding(.horizontal, 7)
                .background(.white.opacity(model.spokenLine == i + 1 ? 0.095 : 0), in: RoundedRectangle(cornerRadius: 8))
                .id(i + 1)
            }
        }
    }
}
