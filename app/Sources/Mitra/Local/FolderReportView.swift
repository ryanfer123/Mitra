import AppKit
import MitraCore
import SwiftUI

struct FolderReportView: View {
  let folder: URL
  let groups: [FileGroup]
  let rescan: () -> Void
  let choose: () -> Void
  let dismiss: () -> Void
  var readAloud: (() -> Void)? = nil
  var activeLine: String? = nil

  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @Environment(\.isStill) private var isStill
  @State private var selection: String?
  @State private var byName = false
  @State private var hover: String?
  @State private var sortedFiles: [ScannedFile]?

  private var selected: FileGroup? { groups.first { $0.id == selection } }
  private var count: Int { groups.reduce(0) { $0 + $1.entries.count } }
  private var total: Int64 { groups.reduce(0) { $0 + $1.bytes } }
  private let secondary = Color.white.opacity(0.74)
  private let accent = MitraMark.accent

  var body: some View {
    VStack(alignment: .leading, spacing: 8) {
      header
      if groups.isEmpty {
        VStack(spacing: 5) {
          Image(systemName: "folder").font(.system(size: 24)).foregroundStyle(accent)
          Text("No visible files at the top level").font(.system(size: 14, weight: .medium))
          Text("Choose a subfolder to see what’s inside.").foregroundStyle(secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 92)
      } else {
        proportions
        ScrollView {
          LazyVStack(spacing: 0) {
            if let selected {
              ForEach(byName ? sortedFiles ?? selected.entries : selected.entries) { file in
                fileRow(file, category: selected.id)
              }
            } else {
              ForEach(byName ? groups.sorted { $0.id < $1.id } : groups) { group in
                categoryRow(group)
              }
            }
          }
        }
        .id((selection ?? "") + (byName ? "-name" : "-size"))
        .task(id: byName ? selection : nil) {
          sortedFiles = nil
          guard byName, let selected else { return }
          let files = await Self.alphabetical(selected.entries)
          if !Task.isCancelled { sortedFiles = files }
        }
        .frame(height: CGFloat(min(4, selected?.entries.count ?? groups.count)) * 33)
        .transition(.opacity)
      }
      Rectangle().fill(.white.opacity(0.16)).frame(height: 1)
      actions
    }
    .font(.system(size: 13)).lineLimit(1)
    .buttonStyle(.plain)
    .animation(reduceMotion || isStill ? nil : .easeOut(duration: 0.18), value: selection)
    .animation(reduceMotion || isStill ? nil : .easeOut(duration: 0.14), value: byName)
  }

  private var header: some View {
    HStack(spacing: 9) {
      if let selected {
        Button { sortedFiles = nil; selection = nil } label: {
          Label(folder.lastPathComponent, systemImage: "chevron.left")
            .truncationMode(.middle).frame(maxWidth: 120, alignment: .leading)
        }
        .keyboardShortcut("[", modifiers: .command)
        .foregroundStyle(accent).help("Back to all categories (⌘[)")
        Text(selected.id).font(.system(size: 15, weight: .semibold))
      } else {
        Image(systemName: "folder.fill").foregroundStyle(accent)
        Text(folder.lastPathComponent).font(.system(size: 15, weight: .semibold))
          .truncationMode(.middle).help(folder.path)
      }
      Spacer(minLength: 0)
      let n = selected?.entries.count ?? count
      Text("\(n) \(n == 1 ? "file" : "files")\(selected == nil ? " at top level" : "")")
        .foregroundStyle(secondary).fixedSize()
      if !groups.isEmpty {
        Text(size(selected?.bytes ?? total)).monospacedDigit().fontWeight(.semibold).fixedSize()
        Button { byName.toggle() } label: {
          Label(byName ? "Name" : "Size", systemImage: "arrow.up.arrow.down")
            .fontWeight(.medium).frame(width: 72, height: 28).contentShape(Rectangle())
        }
        .foregroundStyle(accent)
        .help(byName ? "Sort by size, largest first" : "Sort alphabetically")
        .accessibilityLabel(byName ? "Sorted by name. Sort by size" : "Sorted by size. Sort by name")
        .keyboardShortcut("s", modifiers: [.command, .shift])
      }
    }
    .frame(height: 30)
  }

  private var proportions: some View {
    let bytes = total
    return GeometryReader { geo in
      HStack(spacing: 0) {
        if bytes > 0 {
          ForEach(groups) { group in
            Rectangle().fill(style(group.id).color)
              .opacity(selection == nil || selection == group.id ? 1 : 0.24)
              .frame(width: geo.size.width * CGFloat(group.bytes) / CGFloat(bytes))
              .help("\(group.id) · \(size(group.bytes))")
          }
        } else {
          Rectangle().fill(.white.opacity(0.14))
        }
      }
      .clipShape(Capsule())
    }
    .frame(height: 8).accessibilityHidden(true)
  }

  private func categoryRow(_ group: FileGroup) -> some View {
    let visual = style(group.id)
    let share = Double(group.bytes) / Double(max(1, total))
    let percent = share > 0 && share < 0.005 ? "<1%" : share.formatted(.percent.precision(.fractionLength(0)))
    return Button { sortedFiles = nil; selection = group.id } label: {
      HStack(spacing: 10) {
        Image(systemName: visual.symbol).foregroundStyle(visual.color).frame(width: 18)
        Text(group.id).fontWeight(.medium)
        Text("\(group.entries.count)").foregroundStyle(secondary).monospacedDigit()
        Spacer()
        if total > 0 {
          Text(percent)
            .monospacedDigit().foregroundStyle(secondary)
        }
        Text(size(group.bytes)).monospacedDigit().frame(minWidth: 82, alignment: .trailing)
        Image(systemName: "chevron.right").font(.system(size: 11, weight: .semibold)).foregroundStyle(secondary)
      }
      .padding(.horizontal, 9).frame(height: 33).contentShape(Rectangle())
      .background(.white.opacity(hover == group.id || activeLine == group.id ? 0.09 : 0),
                  in: RoundedRectangle(cornerRadius: 7))
    }
    .onHover { inside in hover = inside ? group.id : nil }
    .accessibilityLabel("\(group.id), \(group.entries.count) files, \(size(group.bytes))")
    .accessibilityHint("Show files in this category")
    .help("View \(group.id.lowercased())")
  }

  private func fileRow(_ file: ScannedFile, category: String) -> some View {
    let visual = style(category)
    return Button { NSWorkspace.shared.activateFileViewerSelecting([file.url]) } label: {
      HStack(spacing: 10) {
        Image(systemName: visual.symbol).foregroundStyle(visual.color).frame(width: 18)
        Text(verbatim: file.url.lastPathComponent).truncationMode(.middle)
        Spacer()
        Text(size(file.bytes)).monospacedDigit().fixedSize()
        Image(systemName: "magnifyingglass").foregroundStyle(accent)
      }
      .padding(.horizontal, 9).frame(height: 33).contentShape(Rectangle())
      .background(.white.opacity(hover == file.url.path ? 0.09 : 0), in: RoundedRectangle(cornerRadius: 7))
    }
    .onHover { inside in hover = inside ? file.url.path : nil }
    .help("Show \(file.url.lastPathComponent) in Finder")
    .accessibilityHint("Reveal this file in Finder")
  }

  private var actions: some View {
    HStack(spacing: 17) {
      Button("Choose folder…", systemImage: "folder", action: choose)
      Button("Rescan", systemImage: "arrow.clockwise", action: rescan)
        .keyboardShortcut("r", modifiers: .command)
      Button("Finder", systemImage: "arrow.up.forward.square") {
        NSWorkspace.shared.activateFileViewerSelecting([folder])
      }.help("Reveal this folder in Finder")
      if let readAloud, !groups.isEmpty {
        Button(activeLine == nil ? "Read aloud" : "Stop audio",
               systemImage: activeLine == nil ? "speaker.wave.2" : "stop.fill", action: readAloud)
      }
      Spacer(minLength: 0)
      Button("Done", action: dismiss).fontWeight(.semibold)
    }
    .foregroundStyle(accent).font(.system(size: 13, weight: .medium)).frame(height: 30)
  }

  private func size(_ bytes: Int64) -> String {
    bytes == 0 ? "0 bytes" : ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
  }

  // Avoid sorting an entire Downloads folder during mouse hover or speech updates.
  @concurrent
  private static func alphabetical(_ files: [ScannedFile]) async -> [ScannedFile] {
    files.sorted(by: ScannedFile.byName)
  }

  private func style(_ category: String) -> (symbol: String, color: Color) {
    switch category {
    case "Images": ("photo", MitraMark.teal)
    case "Videos": ("film", accent)
    case "Audio": ("waveform", Color(red: 0.98, green: 0.71, blue: 0.45))
    case "Archives": ("archivebox", Color(red: 0.78, green: 0.64, blue: 1))
    case "PDFs": ("doc.richtext", Color(red: 1, green: 0.58, blue: 0.58))
    case "Text": ("doc.text", Color(red: 0.69, green: 0.86, blue: 0.54))
    default: ("doc", secondary)
    }
  }
}
