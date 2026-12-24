// Waits for several jobs, but never longer than a limit.
//
// Where it fits: one question can have five screen captures running at once. If macOS never finishes
// one of them, the other four should still reach the AI.

/// Each job's result, in the same order as `tasks`. A job that isn't done within `limit` gives nil.
/// It isn't stopped: cancel it yourself if you no longer want it.
public func results<Value: Sendable>(of tasks: [Task<Value, Never>], within limit: Duration) async -> [Value?] {
  var found = [Value?](repeating: nil, count: tasks.count)
  guard !tasks.isEmpty else { return found }

  // Think of a letterbox: every job posts its result with its number, and when the time is up the
  // letterbox is closed. (Swift's task groups can't do this, because they always wait for every job.)
  let (letterbox, post) = AsyncStream.makeStream(of: (Int, Value).self)
  for (number, task) in tasks.enumerated() {
    Task { post.yield((number, await task.value)) }
  }
  let closing = Task {
    try? await Task.sleep(for: limit)
    post.finish()
  }

  var missing = tasks.count
  for await (number, value) in letterbox {
    found[number] = value
    missing -= 1
    if missing == 0 { break }
  }
  closing.cancel()
  return found
}
