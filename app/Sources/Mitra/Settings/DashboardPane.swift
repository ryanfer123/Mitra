import AppKit
import MitraCore
import SwiftUI

/// Keep laptop adjustments separate from the top edge used with the lid closed.
@MainActor
struct DashboardDisplay {
  static let changed = Notification.Name("MitraDashboardPlacementChanged")
  let frame: CGRect
  let camera: NotchPlace

  init(screen: NSScreen) {
    frame = screen.frame
    camera = NotchHotspot.notch(of: screen)
  }

  var key: String { camera.hasNotch ? "Mitra.dashboard.camera" : "Mitra.dashboard.edge" }

  func layout(x: Double, y: Double) -> DashboardPlacement {
    DashboardPlacement(screen: frame, camera: camera, horizontal: x, vertical: y)
  }

  var placement: DashboardPlacement {
    layout(x: UserDefaults.standard.double(forKey: key + ".x"),
           y: UserDefaults.standard.double(forKey: key + ".y"))
  }
}

struct DashboardPane: View {
  @State private var screen = NotchHotspot.home()

  var body: some View {
    Form {
      if let screen {
        let display = DashboardDisplay(screen: screen)
        PlacementEditor(display: display).id(display.key)
      }
      QuickAccessSettings()
    }
    .onReceive(NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)) { _ in
      screen = NotchHotspot.home()
    }
  }
}

private struct PlacementEditor: View {
  let display: DashboardDisplay
  @AppStorage private var x: Double
  @AppStorage private var y: Double
  @State private var start: CGPoint?

  init(display: DashboardDisplay) {
    self.display = display
    _x = AppStorage(wrappedValue: 0, display.key + ".x")
    _y = AppStorage(wrappedValue: 0, display.key + ".y")
  }

  var body: some View {
    Section {
      GeometryReader { area in
        let scale = min(area.size.width / 832, area.size.height / 238)
        let placement = display.layout(x: x, y: y)
        let camera = display.camera
        ZStack(alignment: .top) {
          Color.secondary.opacity(0.11)
          Color.secondary.opacity(0.12).frame(height: camera.rect.height * scale)
          miniature(placement)
            .scaleEffect(scale, anchor: .top)
            .offset(x: (placement.centerX - display.frame.midX) * scale, y: placement.drop * scale)
          if camera.hasNotch {
            UnevenRoundedRectangle(bottomLeadingRadius: 6, bottomTrailingRadius: 6)
              .fill(.black).frame(width: camera.rect.width * scale, height: camera.rect.height * scale)
              .offset(x: (camera.rect.midX - display.frame.midX) * scale)
          }
        }
        .frame(width: area.size.width, height: area.size.height, alignment: .top)
        .clipShape(RoundedRectangle(cornerRadius: 9))
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 1).onChanged { value in
          guard scale > 0 else { return }
          let origin = start ?? CGPoint(x: x, y: y)
          start = origin
          x = min(96, max(-96, (origin.x + value.translation.width / scale).rounded()))
          y = min(64, max(0, (origin.y + value.translation.height / scale).rounded()))
        }.onEnded { _ in start = nil })
        .help("Drag to move the dashboard. The opening shortcut stays in place.")
        .accessibilityHidden(true)
      }
      .frame(height: 158)
      .padding(.vertical, 4)
      adjustment("Horizontal position", $x, DashboardPlacement.horizontal)
      adjustment("Distance from top", $y, DashboardPlacement.vertical)
    } header: {
      HStack {
        Text(display.camera.hasNotch ? "Position at the notch" : "Position at the top edge")
        Spacer()
        Button("Reset position") { x = 0; y = 0 }
          .buttonStyle(.link).disabled(x == 0 && y == 0)
      }
    }
    .onChange(of: x) { notify() }
    .onChange(of: y) { notify() }
  }

  private func notify() {
    NotificationCenter.default.post(name: DashboardDisplay.changed, object: nil)
  }

  private func adjustment(_ title: String, _ value: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
    HStack(spacing: 12) {
      Text(title).frame(width: 130, alignment: .leading)
      Slider(value: Binding(get: { value.wrappedValue }, set: { value.wrappedValue = $0.rounded() }), in: range)
        .accessibilityLabel(title)
        .accessibilityValue("\(Int(value.wrappedValue)) points")
      Text("\(Int(value.wrappedValue)) pt").monospacedDigit().foregroundStyle(.secondary)
        .frame(width: 52, alignment: .trailing)
    }
  }

  private func miniature(_ placement: DashboardPlacement) -> some View {
    let top: CGFloat = placement.drop > 0 ? 18 : 0
    return VStack(spacing: 6) {
      HStack(spacing: 7) {
        MitraMark(size: 23)
        Text("Mitra").font(.system(size: 15, weight: .semibold))
        Spacer()
        ForEach(["speaker.wave.2", "gearshape", "chevron.up"], id: \.self) { icon in
          Image(systemName: icon).frame(width: 28)
        }
      }
      .frame(height: max(36, display.camera.rect.height))
      .padding(.top, placement.headerInset)
      HStack {
        Text("Ask anything…").font(.system(size: 17)).foregroundStyle(.white.opacity(0.75))
        Spacer()
        Image(systemName: "mic.fill").foregroundStyle(MitraMark.surface)
          .frame(width: 36, height: 36).background(MitraMark.accent, in: Circle())
      }
      .padding(.horizontal, 12).frame(height: 56)
      .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 13))
      QuickAccessPreview()
    }
    .foregroundStyle(.white)
    .padding(.horizontal, 20).padding(.bottom, 10)
    .frame(width: DashboardPlacement.width)
    .background(MitraMark.surface, in: UnevenRoundedRectangle(topLeadingRadius: top,
        bottomLeadingRadius: 22, bottomTrailingRadius: 22, topTrailingRadius: top))
    .environment(\.colorScheme, .dark)
  }
}
