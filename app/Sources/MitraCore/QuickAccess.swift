public enum QuickAction: String, CaseIterable, Sendable {
    case folder, capture, clipboard, mac, document, timer, downloads, image, window, screen, translate, guide, weather
}

/// Persist all three positions together so the launcher never observes a half-finished swap.
public struct QuickAccess: RawRepresentable, Equatable, Sendable {
    public static let key = "Mitra.quickAccess"
    public private(set) var actions: [QuickAction] = [.folder, .capture, .clipboard]

    public init() {}

    public init?(rawValue: String) {
        let ids = rawValue.components(separatedBy: ",")
        let parsed = ids.compactMap(QuickAction.init(rawValue:))
        guard ids.count == actions.count, Set(parsed).count == actions.count else { return nil }
        actions = parsed
    }

    public var rawValue: String { actions.map(\.rawValue).joined(separator: ",") }

    public mutating func assign(_ action: QuickAction, to index: Int) {
        guard actions.indices.contains(index) else { return }
        if let other = actions.firstIndex(of: action) {
            actions.swapAt(index, other)
        } else {
            actions[index] = action
        }
    }
}
