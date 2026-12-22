// Ids for a list of plain words edited in place
// (docs/ios/port/12-screens-trackers.md §10.5.2, §10.5.3, §13;
// `src/hooks/useStableRowIds.js`): a choice's words, a tracker's categories.
// A word is its row's own input, so it can't be its id: an id that changed on
// every keystroke would rebuild the field under the caret.

import Foundation

public struct StableRowIDs: Sendable, Hashable {
    public private(set) var ids: [Int] = []
    private var last = 0

    public init(count: Int = 0) { fit(count) }

    /// The list has `count` rows now: a list replaced by one of another
    /// length keeps the ids that still line up.
    public mutating func fit(_ count: Int) {
        guard ids.count != count else { return }
        ids = (0 ..< max(0, count)).map { ids.indices.contains($0) ? ids[$0] : next() }
    }

    /// `onAdd`: a row at the end.
    public mutating func add() { ids.append(next()) }

    /// `onRemove(i)`.
    public mutating func remove(at i: Int) {
        if ids.indices.contains(i) { ids.remove(at: i) }
    }

    /// `onMove(from, to)`: the row taken out and put back at `to`.
    public mutating func move(from: Int, to: Int) {
        guard from != to, ids.indices.contains(from), ids.indices.contains(to) else { return }
        ids.insert(ids.remove(at: from), at: to)
    }

    private mutating func next() -> Int {
        last += 1
        return last
    }
}
