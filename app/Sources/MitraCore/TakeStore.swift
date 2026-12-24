// Where takes are kept: one small folder for each 3D answer, beside the saved conversation.
//
//   ~/Library/Application Support/Mitra/conversations/drawings/
//     3F2A…/take.json     what was drawn and said
//     3F2A…/voice.m4a     Mitra's own voice, about 6 KB a second
//     3F2A…/thumb.jpg     the little picture in the notch
//
// Only the user's own account can read them, and nothing here is ever sent anywhere. Clear in the
// notch's home deletes them all. Finished videos are not kept here: they are made again when needed.

import Foundation

public struct TakeStore: Sendable {
  /// Older 3D answers than this lose their thumbnail and can't be exported any more. A take is about a
  /// quarter of a megabyte, so all of them together stay around 25 MB.
  public static let most = 100

  public let folder: URL

  public init(folder: URL = TakeStore.home) {
    self.folder = folder
  }

  public static var home: URL {
    let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
    return support.appending(path: "Mitra/conversations/drawings", directoryHint: .isDirectory)
  }

  public func voice(of id: String) -> URL { place(id).appending(path: "voice.m4a") }
  public func thumbnail(of id: String) -> URL { place(id).appending(path: "thumb.jpg") }

  /// Make the take's folder and write take.json. The voice and the thumbnail are added by the app.
  public func save(_ take: Take) throws {
    guard isSafe(take.id) else { throw CocoaError(.fileWriteInvalidFileName) }
    try FileManager.default.createDirectory(
      at: place(take.id), withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    try JSONEncoder().encode(take).write(to: place(take.id).appending(path: "take.json"), options: .atomic)
  }

  public func take(_ id: String) -> Take? {
    guard isSafe(id), let data = try? Data(contentsOf: place(id).appending(path: "take.json")) else { return nil }
    return try? JSONDecoder().decode(Take.self, from: data)
  }

  /// Every take that is whole, the newest first. One whose voice is missing was cut off while saving.
  public func ids() -> [String] {
    let folders = (try? FileManager.default.contentsOfDirectory(
      at: folder, includingPropertiesForKeys: [.creationDateKey], options: .skipsHiddenFiles)) ?? []
    return folders
      .filter { FileManager.default.fileExists(atPath: $0.appending(path: "voice.m4a").path(percentEncoded: false)) }
      .map { ($0.lastPathComponent, (try? $0.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? .distantPast) }
      .sorted { $0.1 > $1.1 }
      .map(\.0)
  }

  /// Delete the oldest ones over the limit. Returns their IDs.
  @discardableResult
  public func prune(keeping count: Int = TakeStore.most) -> [String] {
    let old = Array(ids().dropFirst(count))
    for id in old { remove(id) }
    return old
  }

  public func remove(_ id: String) {
    guard isSafe(id) else { return }
    try? FileManager.default.removeItem(at: place(id))
  }

  public func clear() {
    try? FileManager.default.removeItem(at: folder)
  }

  private func place(_ id: String) -> URL { folder.appending(path: id, directoryHint: .isDirectory) }

  /// A turn's ID is letters, digits and dashes. Anything else could point outside the folder.
  private func isSafe(_ id: String) -> Bool {
    !id.isEmpty && id.count <= 64 && id.allSatisfy { ($0.isASCII && ($0.isLetter || $0.isNumber)) || $0 == "-" }
  }
}

/// A file name for a clip from its title: "Rocket engine.mp4". Slashes and colons can't be in one.
public func clipFileName(_ title: String) -> String {
  let kept = title.map { "/:\\\n\r\t\0".contains($0) ? " " : $0 }
  let words = String(kept).split(separator: " ").joined(separator: " ")
  let name = String(words.drop(while: { $0 == "." }).prefix(80)).trimmingCharacters(in: .whitespaces)
  return (name.isEmpty ? "Mitra clip" : name) + ".mp4"
}

/// The first free name in `folder`: "Rocket engine.mp4", then "Rocket engine 2.mp4".
public func freeURL(_ name: String, in folder: URL) -> URL {
  let plain = folder.appending(path: name)
  let base = plain.deletingPathExtension().lastPathComponent
  var url = plain
  var number = 2
  while FileManager.default.fileExists(atPath: url.path(percentEncoded: false)) {
    url = folder.appending(path: "\(base) \(number).\(plain.pathExtension)")
    number += 1
  }
  return url
}
