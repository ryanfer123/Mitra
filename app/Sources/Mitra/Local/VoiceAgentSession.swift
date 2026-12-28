import AVFoundation
import MitraCore

/// One user-started test in Settings. No dialling, tool execution, history or automatic reconnect.
@MainActor final class VoiceAgentSession {
  private let mic = MicRecorder()
  private let player = VoicePlayer(sampleRate:16000)
  private var socket:URLSessionWebSocketTask?
  private var state:AsyncThrowingStream<Data,Error>.Continuation?
  private var sender:Task<Void,Never>?
  private var limit:Task<Void,Never>?

  func stop() {
    mic.stop()
    player.stop()
    state?.finish()
    state = nil
    limit?.cancel()
    sender?.cancel()
    socket?.cancel(with:.normalClosure,reason:nil)
    socket = nil
  }

  func run(_ url:URL, connected:()->Void) async throws {
    try Task.checkCancellation()
    let client = URLSession(configuration:.ephemeral,delegate:NoMitraRedirect(),delegateQueue:nil)
    defer { stop(); client.invalidateAndCancel() }
    let channel = client.webSocketTask(with:url)
    socket = channel
    channel.maximumMessageSize = 512_000
    channel.resume()
    limit = Task { [weak self] in
      do { try await Task.sleep(for:.seconds(90)); self?.stop() } catch {}
    }
    try await channel.send(.string(AgentConversation.Outbound.start.json()))
    try Task.checkCancellation()
    let (stream,continuation) = AsyncThrowingStream<Data,Error>.makeStream(bufferingPolicy:.bufferingOldest(10))
    state = continuation
    mic.onAudio = { [weak self] pcm in
      if case .dropped = continuation.yield(pcm) { self?.stop() }
    }
    mic.onFailed = { [weak self] _ in self?.stop() }
    player.onFailed = { [weak self] _ in self?.stop() }
    sender = Task { [weak self] in
      do {
        for try await bytes in stream {
          try Task.checkCancellation()
          try await channel.send(.string(AgentConversation.Outbound.audio(bytes).json()))
        }
      } catch { self?.stop() }
    }
    connected()
    mic.start()
    var line = 0
    while !Task.isCancelled {
      let frame = try await channel.receive()
      try Task.checkCancellation()
      let data:Data
      switch frame {
      case .data(let bytes): data = bytes
      case .string(let text): data = Data(text.utf8)
      @unknown default: throw SarvamClient.Failure.response
      }
      let event = try JSONDecoder().decode(AgentConversation.Event.self,from:data)
      switch event.type {
      case "server.media.audio_chunk":
        if let bytes = event.audio_base64, !bytes.isEmpty, bytes.count.isMultiple(of:2) {
          player.play(line:line,pcm:bytes)
        }
        if event.status == "completed" { player.endLine(line); line += 1 }
      case "server.event.user_interrupt": player.stop(); line += 1
      case "server.system.ping":
        if let id = event.event_id { try await channel.send(.string(AgentConversation.Outbound.pong(id).json())) }
      case "server.action.interaction_end": return
      case "server.event.tool_call","server.system.error": throw SarvamClient.Failure.response
      default: break
      }
    }
  }
}
