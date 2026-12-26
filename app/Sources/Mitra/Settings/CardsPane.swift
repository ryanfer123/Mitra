import MitraCore
import SwiftUI

struct CardsPane: View {
  @Bindable var store: SettingsStore
  @Environment(\.accessibilityReduceMotion) private var reduceMotion

  var body: some View {
    Form {
      Section("Toolbar position") {
        HStack(alignment: .top, spacing: 10) {
          ForEach(CardToolbarLayout.allCases, id: \.self) { layout in
            let selected = store.cardToolbar == layout
            Button {
              store.cardToolbar = layout
            } label: {
              VStack(spacing: 10) {
                ToolbarPreview(layout: layout)
                  .aspectRatio(1.24, contentMode: .fit)
                  .frame(maxWidth: .infinity)
                  .accessibilityHidden(true)
                HStack(spacing: 6) {
                  Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selected ? Color.settingsAccent : .secondary)
                    .accessibilityHidden(true)
                  Text(layout.title)
                }.font(.body.weight(.medium))
              }
              .padding(.vertical, 6)
              .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(layout.title)
            .accessibilityAddTraits(selected ? .isSelected : [])
            .help(layout.hint)
          }
        }
        .padding(.vertical, 6)
        Toggle("Automatically hide the toolbar", isOn: $store.autoHideToolbar)
          .help(store.cardToolbar == .side ? "Move to the right edge of a card to show its tools." : "Move to the top edge of a card to show its tools.")
      }
    }.animation(reduceMotion ? nil : .easeOut(duration: 0.14), value: store.cardToolbar)
  }
}

private extension CardToolbarLayout {
  var title: String {
    switch self {
    case .top: "Top"
    case .compact: "Compact"
    case .side: "Side"
    }
  }
  var hint: String {
    switch self {
    case .top: "Show all tools above the card."
    case .compact: "Keep Annotate visible. Open the menu to arrange or fit the card."
    case .side: "Show all tools along the right edge."
    }
  }
}

/// The miniature uses the same geometry in each choice, so only the tools move.
private struct ToolbarPreview: View {
  let layout: CardToolbarLayout
  private let ink = Color(red: 0.13, green: 0.16, blue: 0.22)

  var body: some View {
    GeometryReader { area in
      let scale = min(area.size.width / 184, area.size.height / 148)
      ZStack(alignment: .topLeading) {
        forecast.offset(x:layout == .side ? 2 : 16, y: 32)
        if layout == .side {
          VStack(spacing: 0) { tools }
            .background(ink, in: RoundedRectangle(cornerRadius: 7))
            .offset(x: 158, y: 37)
          handle.foregroundStyle(.secondary).offset(x: 60, y: 21)
        } else {
          HStack(spacing: 0) { tools }
            .frame(width: 152)
            .background(ink, in: RoundedRectangle(cornerRadius: 7))
            .offset(x: 16, y: 2)
        }
      }
      .frame(width: 184, height: 148, alignment: .topLeading)
      .scaleEffect(scale, anchor: .topLeading)
      .frame(width: 184 * scale, height: 148 * scale, alignment: .topLeading)
      .position(x:area.size.width/2,y:area.size.height/2)
    }
  }

  private var handle: some View { Capsule().frame(width: 34, height: 4) }
  @ViewBuilder private var tools: some View {
    symbol("xmark")
    if layout != .side {
      Spacer(minLength: 0)
      handle.foregroundStyle(.white.opacity(0.65))
      Spacer(minLength: 0)
    }
    if layout != .compact { symbol("rectangle.split.2x1") }
    symbol("pencil.and.scribble")
    symbol(layout == .compact ? "ellipsis.circle" : "arrow.up.left.and.arrow.down.right")
  }

  private func symbol(_ name: String) -> some View {
    Image(systemName: name).font(.system(size: 13, weight: .medium))
      .foregroundStyle(.white).frame(width: 26,height: 26)
  }

  private var forecast: some View {
    VStack(alignment: .leading, spacing: 4) {
      HStack {
        VStack(alignment: .leading, spacing: 1) {
          Text("Mumbai").font(.system(size: 13, weight: .medium))
          Text("28°").font(.system(size: 24, weight: .medium)).monospacedDigit()
        }
        Spacer()
        Image(systemName: "cloud.sun.fill").font(.system(size: 24)).symbolRenderingMode(.palette).foregroundStyle(.white,.yellow)
      }
      Canvas { context, _ in
        let marks:[CGPoint] = [.init(x:3,y:21),.init(x:28,y:19),.init(x:53,y:10),.init(x:78,y:6),.init(x:103,y:15),.init(x:127,y:17)]
        var path=Path()
        path.addLines(marks)
        context.stroke(path,with:.color(.white),lineWidth:1.5)
        for point in marks {
          context.fill(Path(CGRect(x:point.x-2,y:point.y-2,width:4,height:4)),with:.color(.white))
        }
      }.frame(width:130,height:26)
    }
    .foregroundStyle(.white)
    .padding(.horizontal,11)
    .frame(width:152,height:108)
    .background(Color(red:0.16,green:0.33,blue:0.48),in: RoundedRectangle(cornerRadius:11))
  }
}
