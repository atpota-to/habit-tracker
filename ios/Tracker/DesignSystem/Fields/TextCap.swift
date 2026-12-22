// The most a field takes (docs/ios/port/10-design-system.md §9.5; a browser's
// `maxLength`, which SwiftUI has no word for).

import SwiftUI

/// Lengths are UTF-16 units, as the web's and the lexicons' form limits are.
nonisolated enum TextCap {
    /// What a field holds after an edit. Growing past the cap is stopped there,
    /// at a whole character; a value already over it (a review written in
    /// another app) can be cut down but never grows, and is never cut for you.
    static func held(_ new: String, was old: String, max limit: Int) -> String {
        let length = new.utf16.count
        let before = old.utf16.count
        if length <= limit || length <= before { return new }
        return before > limit ? old : prefix(of: new, max: limit)
    }

    private static func prefix(of text: String, max limit: Int) -> String {
        var units = 0
        var end = text.startIndex
        while end < text.endIndex {
            let next = text.index(after: end)
            units += text[end..<next].utf16.count
            if units > limit { break }
            end = next
        }
        return String(text[..<end])
    }
}

extension View {
    /// Holds what is typed into a field to a length. Only while someone is
    /// editing it: a value the app puts there is the app's to judge.
    func textCap(_ limit: Int?, on text: Binding<String>, isEditing: Bool) -> some View {
        onChange(of: text.wrappedValue) { old, new in
            guard let limit, isEditing else { return }
            let held = TextCap.held(new, was: old, max: limit)
            if held != new { text.wrappedValue = held }
        }
    }
}
