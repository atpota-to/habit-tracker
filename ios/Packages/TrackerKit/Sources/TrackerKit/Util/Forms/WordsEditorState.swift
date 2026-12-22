// A list of words to add to and take from
// (docs/ios/port/12-screens-trackers.md §10.5.2;
// `src/screens/tracker/settings/WordsEditor.jsx`): a choice list's words, a
// form column's choices. Chips with a remove button, then a field and Add.
// The list is the draft's; this holds what is being typed.

import Foundation

public struct WordsEditorState: Sendable, Hashable {
    /// The field's `maxLength`, in UTF-16 units.
    public static let maxLength = 80
    /// The words a choice list and a form column's choices suggest, in turn.
    public static let wordExamples = ["Pasta", "Curry", "Salad", "Soup"]
    public static let choiceExamples = ["Squat", "Bench", "Deadlift", "Row"]

    public private(set) var text = ""
    public private(set) var error = ""

    public init() {}

    /// Typing takes the error away.
    public mutating func type(_ s: String) {
        text = JSText.utf16Prefix(s, Self.maxLength)
        error = ""
    }

    /// Add is dimmed with nothing typed.
    public var canAdd: Bool { !JSText.trim(text).isEmpty }

    /// The list with the word typed, or nil: nothing typed, or the error says
    /// why.
    public mutating func add(to words: [String]) -> [String]? {
        let word = JSText.trim(Drafts.clampCategory(JSText.trim(text)))
        guard !word.isEmpty else { return nil }
        guard let next = Drafts.addCategory(words, word) else {
            error = words.contains { JSText.utf8Equal($0, word) } ? "\(word) is already there." : "That list is full."
            return nil
        }
        text = ""
        error = ""
        return next
    }

    /// The list without one word, and the chip whose Remove takes focus: the
    /// next, else the one before, else nil (the field).
    public static func remove(_ index: Int, from words: [String]) -> (words: [String], focus: Int?) {
        guard words.indices.contains(index) else { return (words, nil) }
        var next = words
        next.remove(at: index)
        return (next, focusAfterRemoving(index, left: next.count))
    }

    static func focusAfterRemoving(_ index: Int, left: Int) -> Int? {
        index < left ? index : left > 0 && index > 0 ? index - 1 : nil
    }

    /// The first example the list hasn't got, so it never suggests a word that
    /// is there.
    public static func example(_ examples: [String], words: [String]) -> String? {
        let has = Set(words.map { Data(GoalText.jsLowerCase($0).utf8) })
        return examples.first { !has.contains(Data(GoalText.jsLowerCase($0).utf8)) }
    }

    public static func removeLabel(_ word: String) -> String { "Remove \(word)" }
}
