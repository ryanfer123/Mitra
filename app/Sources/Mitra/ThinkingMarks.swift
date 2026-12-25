import SwiftUI

/// The time shown belongs to this request only. Wall time avoids drifting when frames are skipped.
struct ThinkingProgress: View {
  let now: Date
  let still: Bool
  @State private var started = Date()

  var body: some View {
    let elapsed = max(0, Int(now.timeIntervalSince(started)))
    HStack(spacing: 5) {
      if elapsed >= 4 && !still {
        Text("\(elapsed)s")
          .font(.system(size: 11, weight: .medium).monospacedDigit())
          .foregroundStyle(.white.opacity(0.82))
      }
      ZStack {
        Circle().stroke(.white.opacity(0.22), lineWidth: 2)
        Circle().trim(from: 0, to: 0.35)
          .stroke(MitraMark.teal, style: StrokeStyle(lineWidth: 2, lineCap: .round))
          .rotationEffect(.degrees(still ? -90 : now.timeIntervalSince(started) * 320))
      }.frame(width: 12, height: 12)
    }
    .frame(height: 18)
    .accessibilityHidden(true)
  }
}
