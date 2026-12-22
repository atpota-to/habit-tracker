// The writes the host turned down for good (docs/ios/port/02-store.md §1.18,
// vectors §5.23; `src/state/trackerStore.js#noteRefused` to `#claimRefused`,
// `#sayDropped`): which trackers they were, and the one toast that says so.
//
// The drain drops a put refused for good and the reload puts the host's copy
// back, so a new tracker is simply gone: `refused` lets its page say it wasn't
// saved, not that it may have been deleted. A page that says so claims the
// refusal, and the toast then leaves it out.

import Foundation

public struct RefusedWrites: Sendable {
    /// The refused puts of trackers still standing: op key and tracker URI, in
    /// the order each was first refused.
    private var standing: [(key: String, uri: String)] = []
    private var claimed: Set<String> = []
    /// Deleted this session. A put of one refused afterwards stands for
    /// nothing, the tracker being gone either way.
    private var deleted: Set<String> = []
    /// The toast last shown: the changes it counts, and the trackers among
    /// them.
    private var toast: (id: Int, count: Int, uris: [String])?

    public init() {}

    /// The trackers refused this session, each once (`state.refused`).
    public private(set) var uris: [String] = []

    public func wasRefused(_ uri: String?) -> Bool {
        uri.map(uris.contains) == true
    }

    // MARK: From the drain

    /// The drain dropped `op` for good. → the tracker it wrote, nil when it
    /// wrote none, or one deleted since.
    @discardableResult
    public mutating func note(_ op: OutboxOp) -> String? {
        guard op.type == .put, Substrate(collection: op.collection) != nil, let uri = op.uri,
              !deleted.contains(uri) else { return nil }
        if let i = standing.firstIndex(where: { $0.key == op.key }) {
            standing[i].uri = uri
        } else {
            standing.append((op.key, uri))
        }
        claimed.remove(uri)
        relist()
        return uri
    }

    /// The drain wrote `op`: a refusal of that record no longer stands.
    public mutating func clear(_ op: OutboxOp) {
        guard let i = standing.firstIndex(where: { $0.key == op.key }) else { return }
        claimed.remove(standing.remove(at: i).uri)
        relist()
    }

    /// The tracker was deleted: its page says it is gone.
    public mutating func forget(_ uri: String) {
        deleted.insert(uri)
        guard standing.contains(where: { $0.uri == uri }) else { return }
        standing.removeAll { $0.uri == uri }
        claimed.remove(uri)
        relist()
    }

    private mutating func relist() {
        var seen: Set<String> = []
        uris = standing.map(\.uri).filter { seen.insert($0).inserted }
    }

    // MARK: The toast

    /// A pass ends: says once how many puts it dropped, less those a page has
    /// claimed. With the last such toast still up, one takes its place with
    /// the running count.
    ///
    /// - Parameter dropped: what `note` answered for each.
    @MainActor public mutating func say(_ dropped: [String?], in toasts: ToastCenter) {
        let said = dropped.filter { uri in uri.map { !claimed.contains($0) } ?? true }
        guard !said.isEmpty else { return }
        let last = toast.flatMap { toasts.isShowing($0.id) ? $0 : nil }
        if let last { toasts.dismiss(last.id) }
        show((last?.count ?? 0) + said.count, (last?.uris ?? []) + said.compactMap(\.self), in: toasts)
    }

    /// A page that says itself that this tracker wasn't saved: the toast up
    /// counts one change fewer, and goes when that was the only one. → whether
    /// `uri` stands refused.
    @discardableResult
    @MainActor public mutating func claim(_ uri: String, in toasts: ToastCenter) -> Bool {
        guard wasRefused(uri) else { return false }
        claimed.insert(uri)
        guard let up = toast, let i = up.uris.firstIndex(of: uri) else { return true }
        toast = nil
        guard toasts.isShowing(up.id) else { return true }
        toasts.dismiss(up.id)
        var left = up.uris
        left.remove(at: i)
        if up.count > 1 { show(up.count - 1, left, in: toasts) }
        return true
    }

    @MainActor private mutating func show(_ count: Int, _ uris: [String], in toasts: ToastCenter) {
        toast = (toasts.push(Self.droppedWords(count), .error), count, uris)
    }

    /// `droppedWords`.
    public static func droppedWords(_ count: Int) -> String {
        count == 1 ? "A change couldn’t be saved and was reverted."
            : "\(count) changes couldn’t be saved and were reverted."
    }
}
