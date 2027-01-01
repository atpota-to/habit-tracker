// What the on-device model wrote of a week, once it has been checked
// (docs/ios/port/22-foundation-models.md §11.3): each sentence is the app's
// kind of sentence, and has no figure the week doesn't. What is left of it is
// shown, or the week's own lines are.

import Foundation

public struct WeekReflection: Sendable, Hashable, Codable {
    /// Two to four sentences.
    public var notes: [String]
    /// One for the week to come; nil when what was written isn't one.
    public var question: String?

    public init(notes: [String], question: String?) {
        self.notes = notes
        self.question = question
    }

    static let maxNotes = 4
    /// A sentence, not a paragraph.
    static let longest = 200

    /// - Returns: nil with fewer than two sentences left (one, for a week with
    ///   one line), and the lines are shown as they are.
    public static func accept(notes: [String], question: String, facts: WeekFacts) -> WeekReflection? {
        var kept: [String] = []
        for note in notes {
            let text = CopyStyle.clean(note)
            guard !text.isEmpty, text.count <= longest, !text.contains("?"), CopyStyle.violations(text).isDisjoint(with: [.titleCase]),
                  numberGuard(text, facts), !kept.contains(where: { $0.lowercased() == text.lowercased() }) else { continue }
            kept.append(".!?".contains(text.suffix(1)) ? text : text + ".")
        }
        guard !kept.isEmpty, kept.count >= min(2, facts.facts.count) else { return nil }
        let asked = CopyStyle.question(question).flatMap { numberGuard($0, facts) ? $0 : nil }
        return WeekReflection(notes: Array(kept.prefix(maxNotes)), question: asked)
    }

    private static let figure = JSPattern(#"\d+(?:[.,:]\d+)*"#)
    private static let words = ["two": "2", "three": "3", "four": "4", "five": "5", "six": "6", "seven": "7", "eight": "8", "nine": "9", "ten": "10",
                                "eleven": "11", "twelve": "12", "twice": "2"]

    /// Every figure in it, in digits or in words, is one of the week's: "14.2"
    /// where that says "14.20", and never "14" for it.
    public static func numberGuard(_ text: String, _ facts: WeekFacts) -> Bool {
        func figures(_ s: String) -> [String] { figure.allMatches(in: s).compactMap { $0[0].map(plain) } }
        let known = Set(figures(facts.signature))
        let spelt = text.lowercased().split { !$0.isLetter }.compactMap { words[String($0)] }
        return (figures(text) + spelt).allSatisfy(known.contains)
    }

    /// Without the noughts a decimal ends on. Three digits after the last mark
    /// are as likely thousands, and stay.
    private static func plain(_ figure: String) -> String {
        guard let mark = figure.lastIndex(where: { $0 == "." || $0 == "," }), figure[mark...].count != 4 else { return figure }
        let places = figure[figure.index(after: mark)...].reversed().drop { $0 == "0" }.reversed()
        return places.isEmpty ? String(figure[..<mark]) : String(figure[...mark]) + String(places)
    }
}

/// The one reflection a device keeps for an account: the last week's, and what
/// it was written from.
public struct KeptReflection: Sendable, Hashable, Codable {
    public var monday: String
    public var signature: String
    public var reflection: WeekReflection

    public init(_ reflection: WeekReflection, of facts: WeekFacts) {
        monday = facts.monday
        signature = facts.signature
        self.reflection = reflection
    }

    /// A log added to the week since is a week it wasn't written of.
    public func isOf(_ facts: WeekFacts) -> Bool { monday == facts.monday && signature == facts.signature }
}
