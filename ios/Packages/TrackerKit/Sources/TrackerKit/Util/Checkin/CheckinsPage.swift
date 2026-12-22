// The page of check-ins (docs/ios/port/11-screens-home-checkin.md §6;
// `src/screens/checkins/Checkins.jsx`): what it shows while the account loads
// and after, the rows, and what a move in their order makes of it. The words of
// a row are `CheckinSetup.checkinRow`'s.

import Foundation

public struct CheckinsPage: Sendable, Equatable {
    public enum Stage: String, Sendable, CaseIterable {
        case loading
        /// The check-ins record couldn't be read yet: never told as none.
        case unloaded
        case empty
        case list
    }

    public struct Row: Sendable, Hashable, Identifiable {
        public var id: String
        /// "Evening".
        public var title: String
        /// "Every day at 20:30 · 6 trackers", after "Paused · " when it is.
        public var subtitle: String

        public init(id: String, title: String, subtitle: String) {
            self.id = id
            self.title = title
            self.subtitle = subtitle
        }
    }

    /// Where a row went, and the words that say so.
    public struct Move: Sendable, Hashable {
        /// Every check-in in its new order, for `reorderCheckins`.
        public var ids: [String]
        /// "Evening moved up, 1 of 3."
        public var said: String
    }

    public var stage: Stage
    /// In the record's order.
    public var rows: [Row]

    /// No room for another.
    public var isFull: Bool { rows.count >= CheckinSetup.maxCheckins }
    /// There is an order to change.
    public var canReorder: Bool { rows.count > 1 }

    /// - Parameters:
    ///   - known: The check-ins record was read, or confirmed absent.
    ///   - settled: A load came back this session, or none will: offline.
    ///   - health: `HealthDeviceStore`'s entries, by tracker URI.
    ///   - device: This device's settings for a check-in.
    public init(checkins: CheckinsValue?, known: Bool, settled: Bool, trackers: [TrackerRef], health: [String: HealthDeviceEntry],
                device: (String) -> CheckinDevice) {
        let byUri = Dictionary(trackers.map { ($0.uri, $0) }) { $1 }
        rows = (checkins?.checkins ?? []).compactMap { checkin in
            guard let id = checkin.id else { return nil }
            let row = CheckinSetup.checkinRow(checkin, device: device(id), byUri: byUri, health: health)
            return Row(id: id, title: row.title, subtitle: row.paused ? "Paused · \(row.subtitle)" : row.subtitle)
        }
        stage = if checkins == nil, !known { settled ? .unloaded : .loading } else { rows.isEmpty ? .empty : .list }
    }

    /// One place up (-1) or down (1); nil at that end.
    public func moving(_ id: String, by delta: Int) -> Move? {
        guard let row = rows.first(where: { JSText.utf8Equal($0.id, id) }),
              let to = CheckinSetup.moveIn(rows.map(\.id), uri: id, delta: delta) else { return nil }
        return Move(ids: to.list, said: CheckinSetup.movedWords(row.title, delta: delta, index: to.index, total: to.total))
    }

    /// Dragged to stand before `next`, or last; nil when it is there already.
    public func dropping(_ id: String, before next: String?) -> Move? {
        guard let from = rows.firstIndex(where: { JSText.utf8Equal($0.id, id) }), next.map({ !JSText.utf8Equal($0, id) }) ?? true else { return nil }
        var ids = rows.map(\.id)
        ids.remove(at: from)
        let to = next.flatMap { next in ids.firstIndex { JSText.utf8Equal($0, next) } } ?? ids.count
        guard to != from else { return nil }
        ids.insert(id, at: to)
        return Move(ids: ids, said: CheckinSetup.movedWords(rows[from].title, delta: to < from ? -1 : 1, index: to, total: ids.count))
    }
}
