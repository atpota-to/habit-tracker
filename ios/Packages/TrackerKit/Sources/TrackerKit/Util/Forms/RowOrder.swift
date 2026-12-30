// A list's order being changed (`src/screens/shared/OrderList.jsx`): where a
// dragged row goes, and the words for a row that moved. The app's `OrderList`
// draws it.

public enum RowOrder {
    /// The slot a row takes when it is dropped before `next`, or last without
    /// one: its place in the list once it is there. nil when that is where it
    /// was, or it isn't in the list.
    public static func slot<ID: Equatable>(of id: ID, before next: ID?, in ids: [ID]) -> Int? {
        guard id != next, let from = ids.firstIndex(of: id) else { return nil }
        var others = ids
        others.remove(at: from)
        let to = next.flatMap(others.firstIndex(of:)) ?? others.count
        return to == from ? nil : to
    }

    /// "Tiles moved to 2 of 4."
    public static func moved(_ title: String, to slot: Int, of total: Int) -> String {
        "\(title) moved to \(slot + 1) of \(total)."
    }
}

extension Array {
    /// The row at `from` taken out and put back at `to`, those between shifting
    /// by one; as it was when either isn't in the list.
    func moving(from: Int, to: Int) -> Self {
        guard from != to, indices.contains(from), indices.contains(to) else { return self }
        var out = self
        out.insert(out.remove(at: from), at: to)
        return out
    }
}
