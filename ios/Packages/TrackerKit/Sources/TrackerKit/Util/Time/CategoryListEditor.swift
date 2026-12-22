// A time tracker's categories, edited in place
// (docs/ios/port/12-screens-trackers.md §10.5.3, §13;
// `src/screens/tracker/settings/CategoryEditor.jsx`), shared by New tracker
// and a tracker's settings. The words are the draft's own; this holds what
// the editor adds to them: a stable id per row, the line that says where a
// moved row went, and where focus goes. `TimeTracking` has the list edits.

import Foundation

public struct CategoryListEditor: Sendable, Hashable {
    /// One category's field.
    public struct Row: Sendable, Hashable, Identifiable {
        public let id: Int
        public let index: Int
        public let word: String
        /// The word, or "Category 2".
        public let name: String
        /// What Save would drop, `""` when nothing.
        public let issue: String

        public init(id: Int, index: Int, word: String, name: String, issue: String) {
            self.id = id
            self.index = index
            self.word = word
            self.name = name
            self.issue = issue
        }

        /// "Category 2".
        public var label: String { "Category \(index + 1)" }
    }

    /// A category taken out, and what its Undo puts back.
    public struct Removed: Sendable, Hashable {
        public let word: String
        public let index: Int

        public init(word: String, index: Int) {
            self.word = word
            self.index = index
        }

        /// "Removed Fiction"; nil for a blank row, which goes without words.
        public var toast: String? {
            let name = JSText.trim(word)
            return name.isEmpty ? nil : "Removed \(name)"
        }
    }

    public private(set) var rowIDs: StableRowIDs
    /// The live line after a move.
    public private(set) var said = ""

    public init(words: [String]) { rowIDs = StableRowIDs(count: words.count) }

    // MARK: What it draws

    /// `CATEGORY_MAX_CHARS + 20`: the field takes more than a category holds,
    /// so the row can say it is too long.
    public static let fieldMax = TimeTracking.categoryMaxChars + 20
    public static let fullNote = "That's 64, the most a tracker holds."
    public static let renameNote = "Renaming one keeps past sessions under the old name."
    private static let examples = ["Fiction", "Non-fiction", "Practice", "Work"]

    /// The words changed under the editor (another tracker, a reload).
    public mutating func fit(_ words: [String]) { rowIDs.fit(words.count) }

    public func rows(_ words: [String]) -> [Row] {
        let issues = TimeTracking.categoryIssues(words)
        return words.indices.map { i in
            Row(id: rowIDs.ids.indices.contains(i) ? rowIDs.ids[i] : -i - 1, index: i, word: words[i],
                name: Self.name(words[i], at: i), issue: issues[i])
        }
    }

    /// Every row's placeholder: the first example not in the list.
    public static func placeholder(_ words: [String]) -> String {
        let used = Set(words.map { GoalText.jsLowerCase(JSText.trim($0)) })
        return examples.first { !used.contains(GoalText.jsLowerCase($0)) } ?? "A category"
    }

    /// The line over the list: the caller's hint, then, once sessions are
    /// logged, that a rename leaves them. `""` for none.
    public static func note(hint: String?, sessions: Int) -> String {
        [hint ?? "", sessions > 0 ? renameNote : ""].filter { !$0.isEmpty }.joined(separator: " ")
    }

    // MARK: The edits

    /// A blank row at the end; the row to focus, nil when the list is full.
    public mutating func add(to words: inout [String]) -> Int? {
        guard TimeTracking.canAddCategory(words) else { return nil }
        rowIDs.add()
        words.append("")
        return words.count - 1
    }

    /// Return in a row: on the last one, once named, it adds the next.
    public mutating func submit(_ i: Int, in words: inout [String]) -> Int? {
        guard i == words.count - 1, !JSText.trim(words[i]).isEmpty else { return nil }
        return add(to: &words)
    }

    /// Up (-1) or down (+1); nothing at an end.
    public mutating func move(_ i: Int, by dir: Int, in words: inout [String]) {
        let to = i + dir
        guard words.indices.contains(i), words.indices.contains(to) else { return }
        let name = Self.name(words[i], at: i)
        rowIDs.move(from: i, to: to)
        words = TimeTracking.moveCategory(words, at: i, by: dir)
        said = "\(name) moved to \(to + 1) of \(words.count)."
    }

    /// Takes a row out. Focus goes to `focus(after:in:)`.
    public mutating func remove(_ i: Int, from words: inout [String]) -> Removed? {
        let out = TimeTracking.removeCategory(words, at: i)
        guard let word = out.removed else { return nil }
        rowIDs.remove(at: i)
        words = out.list
        return Removed(word: word, index: out.index)
    }

    /// Undo: back at its old place in the list as it stands, unless that
    /// name is there again.
    public mutating func restore(_ removed: Removed, into words: inout [String]) {
        let back = TimeTracking.restoreCategory(words, removed: removed.word, index: removed.index)
        guard back.count != words.count else { return }
        rowIDs.add()
        rowIDs.move(from: words.count, to: min(removed.index, words.count))
        words = back
    }

    /// The field to focus once row `i` went: the row now there, else the last
    /// one; nil when none is left (Add a category).
    public static func focus(after i: Int, in words: [String]) -> Int? {
        words.isEmpty ? nil : max(0, min(i, words.count - 1))
    }

    private static func name(_ word: String, at i: Int) -> String {
        let name = JSText.trim(word)
        return name.isEmpty ? "Category \(i + 1)" : name
    }
}
