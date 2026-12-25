import SwiftUI

/// Shown once on installation and available from the menu bar afterwards.
struct WelcomeView: View {
  let start: () -> Void
  let accounts: () -> Void
  let demo: () -> Void
  private let peach = Color(red: 1, green: 0.74, blue: 0.52)
  var body: some View {
    VStack(alignment: .leading, spacing: 0) {
      HStack(spacing: 15) {
        MitraMark(size: 54).frame(width: 68, height: 68).accessibilityHidden(true)
        VStack(alignment: .leading, spacing: 4) {
          Text("Meet Mitra").font(.system(size: 30, weight: .semibold)).tracking(-0.8)
          Text("Ask in your own words. Explore the answer.").foregroundStyle(.secondary)
        }
      }.padding(.bottom, 24)
      shortcut("Ask a question", "Type from any app.", "keyboard", "⌥ Space", "Option Space")
      Divider().padding(.vertical, 14)
      shortcut("Hold to talk", "Release to send. Hold again to interrupt.", "waveform", "⌃ ⌥", "Control Option")
      Divider().padding(.vertical, 14)
      HStack(spacing: 13) {
        Image(systemName: "cube").foregroundStyle(peach).font(.title3).frame(width: 26)
        VStack(alignment: .leading, spacing: 3) {
          Text("Try a lesson offline").fontWeight(.semibold)
          Text("Rotate Saturn, then switch to Hindi.").font(.callout).foregroundStyle(.secondary)
        }
        Spacer()
        Button("Try Saturn", action: demo).controlSize(.regular)
      }
      VStack(alignment: .leading, spacing: 7) {
        Text("Ask Mitra by voice").fontWeight(.semibold)
        Text("Connect Sarvam for voice questions and live visuals. Sarvam receives your audio and requests. For a free lesson, open Visuals and try the water cycle quiz.")
          .font(.callout).foregroundStyle(.secondary).lineSpacing(2).fixedSize(horizontal: false, vertical: true)
        Button(action: accounts) {
          Label("Set up Sarvam", systemImage: "arrow.up.right.circle")
        }.buttonStyle(.plain).foregroundStyle(peach)
      }
      .padding(16).frame(maxWidth: .infinity, alignment: .leading)
      .background(.white.opacity(0.055), in: RoundedRectangle(cornerRadius: 15))
      .padding(.vertical, 24)
      HStack {
        Text("Esc dismisses an answer").font(.callout).foregroundStyle(.secondary)
        Spacer()
        Button(action: start) {
          Label("Open Mitra", systemImage: "arrow.right.circle.fill")
            .font(.body.weight(.semibold)).padding(.horizontal, 16).frame(height: 36)
            .foregroundStyle(.black).background(peach, in: Capsule())
        }.buttonStyle(.plain).keyboardShortcut(.defaultAction)
      }
    }
    .foregroundStyle(.white).padding(.horizontal, 30).padding(.bottom, 26).padding(.top, 34)
    .frame(width: 486)
    .background(RadialGradient(colors: [Color(red: 0.25, green: 0.18, blue: 0.16),
      Color(red: 0.10, green: 0.10, blue: 0.115)], center: .topLeading, startRadius: 0, endRadius: 360))
    .environment(\.colorScheme, .dark)
  }

  private func shortcut(_ title: String, _ hint: String, _ icon: String, _ keys: String, _ spoken: String) -> some View {
    HStack(spacing: 13) {
      Image(systemName: icon).foregroundStyle(peach).font(.title3).frame(width: 26).accessibilityHidden(true)
      VStack(alignment: .leading, spacing: 3) {
        Text(title).fontWeight(.semibold)
        Text(hint).font(.callout).foregroundStyle(.secondary)
      }
      Spacer()
      Text(keys).font(.system(size: 14, weight: .medium)).padding(.horizontal, 10).padding(.vertical, 6)
        .background(.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 8))
        .accessibilityLabel(spoken)
    }.accessibilityElement(children: .combine)
  }
}
