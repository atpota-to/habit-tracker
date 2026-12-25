// What a model's words must be before a person sees them
// (docs/ios/port/22-foundation-models.md §11.0 rule 4; docs/design/spec.md §7):
// tidied where a character is all that is wrong, turned down for the rest.
// Pure, so it is tested without a model.

import Foundation

public enum CopyStyle {
    /// What the app's copy never does, and words can't be tidied out of.
    public enum Violation: Sendable, Hashable {
        /// "Did You Run Today?"
        case titleCase
        /// "Did you reach 20?": a figure that doesn't say of what.
        case bareFigure
    }

    // MARK: Tidying

    /// `!`, alone or in a run, a question's mark kept.
    private static let shouting = JSPattern(#"[!?]*![!?]*"#)
    /// "7–9" is a span, not a pause.
    private static let span = JSPattern(#"(\d)\s*[–—]\s*(?=\d)"#)
    private static let dash = JSPattern(#"\s*[–—]\s*"#)
    private static let apostrophe = JSPattern(#"([A-Za-z])'(?=[A-Za-z])"#)

    /// One line, without what the app's copy never uses: "!" is ".", a long
    /// dash is a comma ("7–9" is "7 to 9"), and an apostrophe is a curly one.
    public static func clean(_ text: String) -> String {
        var out = JSText.trim(JSText.collapseWS(text))
        out = shouting.replacing(in: out) { ($0[0] ?? "").contains("?") ? "?" : "." }
        out = span.replacing(in: out) { "\($0[1] ?? "") to " }
        out = dash.replacing(in: out) { _ in ", " }
        return apostrophe.replacing(in: out) { "\($0[1] ?? "")’" }
    }

    // MARK: Turning down

    /// A figure ("20", "1,250", "20:30"), and what comes straight after it.
    private static let figure = JSPattern(#"\d+(?:[.,:]\d+)*(?:\s*(?:-|to)\s*\d+(?:[.,:]\d+)*)?(\s*[A-Za-z%°])?"#)
    private static let clock = JSPattern(#"^\d{1,2}:\d{2}"#)

    /// What is wrong with it still. A figure with a word after it says of
    /// what; a time of day says it itself.
    public static func violations(_ text: String) -> Set<Violation> {
        var found: Set<Violation> = []
        let after = JSText.words(text).dropFirst().compactMap { word in word.first { $0.isLetter } }
        if after.count > 1, after.count(where: \.isUppercase) * 2 > after.count { found.insert(.titleCase) }
        if figure.allMatches(in: text).contains(where: { $0[1] == nil && !clock.matches($0[0] ?? "") }) { found.insert(.bareFigure) }
        return found
    }

    // MARK: A question

    /// Another sentence before the last one's end.
    private static let twoSentences = JSPattern(#"[.?!]\s+\S"#)

    /// A generated question as a check-in may ask it: one short plain
    /// sentence, at most `SettingsWords.promptMax` long and ending in its
    /// mark. nil for anything else, and the check-in's own question stays.
    public static func question(_ text: String) -> String? {
        var out = clean(text)
        while let first = out.first, let last = out.last, out.count > 1, "\"“”'‘’".contains(first), "\"“”'‘’".contains(last) {
            out = JSText.trim(String(out.dropFirst().dropLast()))
        }
        guard out.hasSuffix("?"), out.count > 1, out.count <= SettingsWords.promptMax, out.contains(where: \.isLetter),
              !twoSentences.matches(out), violations(out).isEmpty else { return nil }
        return capitalised(out)
    }

    // MARK: A name

    /// A generated name in sentence case. A capital the person typed
    /// themselves stays: "New York" out of "walks in New York".
    public static func name(_ text: String, typed: String) -> String {
        let own = JSText.words(typed)
        let words = JSText.words(clean(text)).enumerated().map { i, word -> String in
            guard i > 0, let first = word.first, first.isUppercase, word.dropFirst().allSatisfy(\.isLowercase),
                  !own.contains(where: { $0.hasPrefix(word) }) else { return word }
            return word.lowercased()
        }
        var name = words.joined(separator: " ")
        while let last = name.last, ".?,:;".contains(last) { name.removeLast() }
        return FirstRunIdeas.customName(name)
    }

    private static func capitalised(_ s: String) -> String { s.prefix(1).uppercased() + s.dropFirst() }
}
