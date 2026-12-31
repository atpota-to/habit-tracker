// What someone else wrote, held to what a record of the app's can say. A
// lexicon's limits bind only the app that keeps them: anyone may write a name
// of a megabyte, a project of thirty thousand steps, or a list inside a list
// four hundred deep, and it comes to every screen that shows them. A record
// within the limits is never touched, but for what the web's page does as it
// draws one (a line break in a name is a space), and for a mark that turns the
// direction of what follows: it is closed where its text ends, so a name can't
// turn round the sentence it stands in.

import Foundation

extension JSONValue {
    /// The most members a list anyone reads of someone else's has (a
    /// challenge's `allowlist`).
    static let mostMembers = 500
    /// The most characters a text of paragraphs has (a note's).
    static let mostCharacters = 3000
    /// The most characters anything said on one line has (an entry's `title`).
    static let mostOnOneLine = 200
    /// The most marks on a letter: scripts that stack them use two or three,
    /// and one letter of fifteen thousand takes three seconds to lay out.
    static let mostMarks = 8
    static let longestHandle = 253
    /// What the index writes where it can't confirm an account's handle.
    static let noHandle = "unknown"
    /// The most a route's line has.
    static let longestRoute = 7200
    /// Far past any record's.
    static let mostLevels = 32
    /// The most lines with nothing on them in a row.
    static let mostBlankLines = 2

    /// What may have line breaks in it. Everything else is a name, a choice, an address or a figure.
    private static let paragraphs: Set<String> = ["note", "text", "description", "alt", "message"]
    /// What isn't words, and is longer than they are: a total's sum, where a
    /// list goes on, and what a group's role allows. A permission is written
    /// back as it was read when the role is saved, and one cut short allows
    /// more than it did.
    private static let codes: Set<String> = ["expr", "cursor", "permissions"]
    /// A route's line, in a record and in the index.
    private static let routes: Set<String> = ["polyline", "route"]

    /// This, read from someone else's repo or an index of them.
    var foreign: JSONValue { held(Self.mostLevels, key: "", isAnswer: true) ?? self }

    /// One line of words that came some other way than in a record: a file's name.
    static func foreignLine(_ text: String) -> String { held(text, key: "") ?? text }

    /// nil when it is within them all, and so stays the value it is.
    private func held(_ levels: Int, key: String, isAnswer: Bool = false) -> JSONValue? {
        switch self {
        case .string(let text): return Self.held(text, key: key).map(JSONValue.string)
        case .array(let items):
            guard levels > 0 else { return .null }
            // An answer's own rows are its asker's to count.
            let isLong = items.count > Self.mostMembers && !isAnswer
            var out = isLong ? Array(items.prefix(Self.mostMembers)) : items, isChanged = isLong
            for i in out.indices {
                guard let item = out[i].held(levels - 1, key: key) else { continue }
                out[i] = item
                isChanged = true
            }
            return isChanged ? .array(out) : nil
        case .object(let members):
            guard levels > 0 else { return .null }
            var out: JSONObject?
            for (key, value) in members {
                guard let value = value.held(levels - 1, key: key) else { continue }
                if out == nil { out = members }
                out?[key] = value
            }
            return out.map(JSONValue.object)
        default: return nil
        }
    }

    private static func held(_ text: String, key: String) -> String? {
        let bytes = text.utf8.count, isParagraphs = paragraphs.contains(key)
        guard bytes > 0 else { return nil }
        if text == noHandle, key.hasSuffix("handle") { return "" }
        // Almost every text there is: short, and ASCII with no spaces side by side.
        if bytes <= mostOnOneLine, isPlain(text.utf8) { return nil }
        if routes.contains(key) { return bytes > longestRoute ? String(text.unicodeScalars.prefix(longestRoute)) : nil }
        let most = isParagraphs || codes.contains(key) || isAddress(text) ? mostCharacters : key == "handle" ? longestHandle : mostOnOneLine
        var out = text
        // A character can hold any number of marks, so what it takes counts too.
        if bytes > most * 10 {
            var left = most * 10
            out = String(String.UnicodeScalarView(text.unicodeScalars.prefix { left -= UTF8.width($0); return left >= 0 }))
        }
        out = withoutPiles(out)
        out = isParagraphs ? withoutLongGaps(out) : onOneLine(out)
        if bytes > most { out = String(out.prefix(most)) }
        // A name of nothing to see would be a row, and a button, without one.
        out = out.unicodeScalars.contains(where: isSeen) ? out + closers(out) : ""
        return out.utf8.elementsEqual(text.utf8) ? nil : out
    }

    private static func isPlain(_ bytes: String.UTF8View) -> Bool {
        var wasSpace = true
        for byte in bytes {
            guard byte >= 0x20, byte < 0x7F else { return false }
            let isSpace = byte == 0x20
            if isSpace && wasSpace { return false }
            wasSpace = isSpace
        }
        return true
    }

    private static func isAddress(_ text: String) -> Bool {
        ["at://", SpaceURI.prefix, "did:", "https://", "http://"].contains { text.hasPrefix($0) } && !text.utf8.contains { $0 <= 0x20 }
    }

    private static let markKinds: Set<Unicode.GeneralCategory> = [.nonspacingMark, .enclosingMark, .spacingMark]

    /// `text` less the marks on a letter past the most there are.
    private static func withoutPiles(_ text: String) -> String {
        var out = String.UnicodeScalarView(), marks = 0
        for scalar in text.unicodeScalars {
            marks = markKinds.contains(scalar.properties.generalCategory) ? marks + 1 : 0
            if marks <= mostMarks { out.append(scalar) }
        }
        return String(out)
    }

    private static func isSeen(_ scalar: Unicode.Scalar) -> Bool {
        let traits = scalar.properties
        // U+2800 is a letter of braille with no dots.
        return !traits.isWhitespace && !traits.isDefaultIgnorableCodePoint && traits.generalCategory != .control && scalar != "\u{2800}"
    }

    /// As a page of the web's draws it: each run of white space one space.
    private static func onOneLine(_ text: String) -> String {
        var out = String.UnicodeScalarView(), wasSpace = false
        for scalar in text.unicodeScalars {
            let isSpace = switch scalar { case "\t", "\n", "\u{B}", "\u{C}", "\r", " ", "\u{85}", "\u{2028}", "\u{2029}": true; default: false }
            if !(isSpace && wasSpace) { out.append(isSpace ? " " : scalar) }
            wasSpace = isSpace
        }
        return String(out)
    }

    private static func withoutLongGaps(_ text: String) -> String {
        var out = "", breaks = 0
        for character in text {
            if character.isNewline { breaks += 1 } else if !character.isWhitespace { breaks = 0 }
            if !character.isNewline || breaks <= mostBlankLines + 1 { out.append(character) }
        }
        return out
    }

    /// What ends the embeddings, overrides and isolates `text` leaves open,
    /// each of them good to the end of its paragraph.
    private static func closers(_ text: String) -> String {
        var open: [Unicode.Scalar] = []
        for scalar in text.unicodeScalars {
            switch scalar {
            case "\u{202A}", "\u{202B}", "\u{202D}", "\u{202E}": open.append("\u{202C}")
            case "\u{2066}", "\u{2067}", "\u{2068}": open.append("\u{2069}")
            case "\u{202C}": if open.last == scalar { open.removeLast() }
            case "\u{2069}":
                // Closes what was opened inside it as well.
                if let at = open.lastIndex(of: scalar) { open.removeSubrange(at...) }
            case "\n", "\r", "\u{2029}", "\u{85}": open = []
            default: break
            }
        }
        return String(String.UnicodeScalarView(open.reversed()))
    }
}
