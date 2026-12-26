import AppKit
import MitraCore
import SwiftUI
import UniformTypeIdentifiers

/// A document is never part of an assistant turn. Only the file approved in
/// the system picker can leave this Mac. Results are selectable plain text.
@MainActor
final class DocumentReader: NSObject, NSWindowDelegate {
  private var task: Task<Void, Never>?
  private var picker: NSOpenPanel?
  private var window: NSWindow?

  func open(settings: SettingsStore) {
    if let active = picker ?? window {
      NSApp.activate()
      active.makeKeyAndOrderFront(nil)
      return
    }
    NSApp.activate()
    guard settings.keys.sarvam?.isEmpty == false else {
      return show(.error("Connect Sarvam in Settings → Accounts to read documents."))
    }
    let panel = NSOpenPanel()
    picker = panel
    panel.allowedContentTypes = [.pdf, .png, .jpeg]
    panel.canChooseDirectories = false
    panel.allowsMultipleSelection = false
    panel.prompt = "Send to Sarvam"
    panel.message = "Sarvam Document AI will process the entire file. Charges may apply. Choose a PDF of up to 20 pages or a PNG or JPEG image, up to 10 MB."
    let languages = NSPopUpButton()
    languages.addItems(withTitles: DocumentParse.languages.map(\.0))
    languages.setAccessibilityLabel("Document language")
    let row = NSStackView(views: [NSTextField(labelWithString: "Document language"), languages])
    row.orientation = .horizontal
    row.edgeInsets = NSEdgeInsets(top: 8, left: 0, bottom: 8, right: 0)
    row.setFrameSize(row.fittingSize)
    panel.accessoryView = row
    panel.isAccessoryViewDisclosed = true
    task = Task { [weak self] in
      guard !Task.isCancelled else { return }
      let choice = await panel.begin()
      guard let self, !Task.isCancelled, self.picker === panel else { return }
      self.picker = nil
      guard choice == .OK, let file = panel.url,
            DocumentParse.languages.indices.contains(languages.indexOfSelectedItem) else {
        return self.cancel()
      }
      let language = DocumentParse.languages[languages.indexOfSelectedItem].1
      guard let key = settings.keys.sarvam, !key.isEmpty else { return self.show(.error(Self.message(.access))) }
      let scoped = file.startAccessingSecurityScopedResource()
      defer { if scoped { file.stopAccessingSecurityScopedResource() } }
      self.show(.working)
      let config = URLSessionConfiguration.ephemeral
      config.urlCache = nil
      config.httpCookieStorage = nil
      config.urlCredentialStorage = nil
      config.timeoutIntervalForRequest = 15
      config.timeoutIntervalForResource = 25
      let session = URLSession(configuration: config)
      defer { session.invalidateAndCancel() }
      do {
        let result = try await DocumentParse.read(file, language: language) { request in
          var request = request
          request.setValue(key, forHTTPHeaderField: "api-subscription-key")
          let (bytes, response) = try await session.bytes(for: request, delegate: DocumentTransport())
          switch (response as? HTTPURLResponse)?.statusCode {
          case 200, 201, 202: break
          case 401, 403: throw DocumentParse.Failure.access
          case 402: throw DocumentParse.Failure.credits
          case 429: throw DocumentParse.Failure.busy
          default: throw DocumentParse.Failure.failed
          }
          // URLSession decodes gzip. Bound decoded bytes, not just Content-Length.
          let limit = request.url?.lastPathComponent == "results" ? DocumentParse.resultLimit : 256 * 1024
          var data = Data()
          for try await byte in bytes {
            guard data.count < limit else { throw DocumentParse.Failure.resultTooLarge }
            data.append(byte)
          }
          return data
        }
        if !Task.isCancelled { self.show(.finished(result)) }
      } catch {
        guard !Task.isCancelled else { return }
        self.show(.error(Self.message(error as? DocumentParse.Failure ?? .failed)))
      }
    }
  }

  func cancel() {
    task?.cancel()
    task = nil
    picker?.cancel(nil)
    picker = nil
    window?.delegate = nil
    window?.close()
    window = nil
  }

  func windowWillClose(_ notification: Notification) {
    window = nil
    cancel()
  }

  private func show(_ phase: DocumentView.Phase) {
    let panel = window ?? NSWindow(contentRect: NSRect(x: 0, y: 0, width: 540, height: 350),
                                   styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
    panel.title = "Document text"
    panel.isReleasedWhenClosed = false
    panel.isRestorable = false
    panel.delegate = self
    panel.contentMinSize = NSSize(width: 340, height: 220)
    panel.contentView = NSHostingView(rootView: DocumentView(phase: phase) { [weak self] in self?.cancel() })
    if window == nil {
      window = panel
      panel.center()
      panel.makeKeyAndOrderFront(nil)
    }
  }

  private static func message(_ issue: DocumentParse.Failure) -> String {
    switch issue {
    case .access: "Check your Sarvam access in Settings → Accounts."
    case .credits: "Check your Sarvam balance before sending another document."
    case .busy: "Sarvam is busy. Try again later."
    case .unreadable: "Choose a readable image or an unlocked PDF."
    case .unsupported: "Choose a PDF, PNG or JPEG file."
    case .tooLarge: "Choose a file up to 10 MB and an image up to 40 megapixels."
    case .tooManyPages: "Choose a PDF with up to 20 pages."
    case .timedOut: "Stopped waiting for text. Sarvam may still be processing the file."
    case .noText: "No text found. Check the document language or try a clearer scan."
    case .resultTooLarge: "The result is too large to display. Try fewer pages."
    case .failed, .invalidResponse: "Couldn’t read the document. Check your connection and file."
    }
  }
}

private final class DocumentTransport: NSObject, URLSessionTaskDelegate {
  func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                  newRequest request: URLRequest, completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
    completionHandler(nil)
  }
}

private struct DocumentView: View {
  enum Phase {
    case working, error(String), finished(DocumentParse.Result)
  }
  let phase: Phase
  let close: () -> Void
  @State private var copied: Bool?

  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      switch phase {
      case .working:
        HStack {
          ProgressView().controlSize(.small)
          Text("Reading document…")
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        HStack {
          Text("Stopping here won’t cancel processing at Sarvam.").foregroundStyle(.secondary)
          Spacer()
          Button("Stop waiting", action: close).keyboardShortcut(.cancelAction)
        }
      case .error(let message):
        Text(message).frame(maxWidth: .infinity, maxHeight: .infinity)
        Button("Close", action: close).keyboardShortcut(.cancelAction).frame(maxWidth: .infinity, alignment: .trailing)
      case .finished(let result):
        if result.partial {
          Label("Some pages couldn’t be read.", systemImage: "exclamationmark.triangle")
        }
        DocumentText(text: result.text)
        HStack {
          if let copied {
            Text(copied ? "Copied" : "Couldn’t copy text").foregroundStyle(.secondary)
          }
          Spacer()
          Button("Close", action: close).keyboardShortcut(.cancelAction)
          Button("Copy text") {
            let board = NSPasteboard.general
            board.clearContents()
            copied = board.setString(result.text, forType: .string)
          }.buttonStyle(.borderedProminent)
        }
      }
    }
    .padding(20)
    .frame(maxWidth: .infinity, maxHeight: .infinity)
  }
}

private struct DocumentText: NSViewRepresentable {
  let text: String

  func makeNSView(context: Context) -> NSScrollView {
    let scroll = NSTextView.scrollableTextView()
    scroll.borderType = .noBorder
    if let view = scroll.documentView as? NSTextView {
      view.isEditable = false
      view.isSelectable = true
      view.isRichText = false
      view.usesFindBar = true
      view.textContainerInset = NSSize(width: 10, height: 10)
      view.font = .systemFont(ofSize: 15)
      view.string = text
      view.setAccessibilityLabel("Document text")
    }
    return scroll
  }

  func updateNSView(_ view: NSScrollView, context: Context) {}
}
