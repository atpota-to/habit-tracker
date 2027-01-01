// What a note about the day comes to, before any of it is checked
// (docs/ios/port/22-foundation-models.md §11.1). Each answer is kept as the
// words said for it ("3 miles", "52:10", "Squat"), which is what a person can
// go over and change, and `LogWords` reads either the same way.

import Foundation

public struct ProposedLog: Sendable, Hashable {
    public enum Day: String, Sendable, Hashable, CaseIterable { case today, yesterday }

    /// What was said for one thing: a form's column, by its key, or the whole
    /// entry, whose column is "".
    public struct Answer: Sendable, Hashable {
        public var column: String
        public var text: String

        public init(_ text: String, column: String = "") {
            self.text = text
            self.column = column
        }
    }

    public var uri: String
    public var day: Day
    public var answers: [Answer]
    /// A time tracker's.
    public var category: String?
    /// More of it, or the day's whole; nil where the words don't say.
    public var adds: Bool?

    public init(uri: String, day: Day = .today, answers: [Answer], category: String? = nil, adds: Bool? = nil) {
        self.uri = uri
        self.day = day
        self.answers = answers
        self.category = category
        self.adds = adds
    }

    public init(uri: String, day: Day = .today, _ text: String, category: String? = nil, adds: Bool? = nil) {
        self.init(uri: uri, day: day, answers: [Answer(text)], category: category, adds: adds)
    }
}

public struct LogPlan: Sendable, Hashable {
    /// The person's words that nothing is logged for.
    public struct Left: Sendable, Hashable {
        public var words: String
        /// The tracker they are about, when all that is missing is what to log.
        public var uri: String?

        public init(_ words: String, uri: String? = nil) {
            self.words = words
            self.uri = uri
        }
    }

    public var logs: [ProposedLog]
    public var left: [Left]

    public init(logs: [ProposedLog] = [], left: [Left] = []) {
        self.logs = logs
        self.left = left
    }

    public var isEmpty: Bool { logs.isEmpty && left.isEmpty }

    /// What a model proposed, less what the note doesn't say: a line for a
    /// journal that isn't the person's own words, words set aside that were
    /// never there, and the same entry twice.
    public func said(in note: String, catalog: LogCatalog) -> LogPlan {
        let note = Self.plain(note)
        func isThere(_ words: String) -> Bool { !Self.plain(words).isEmpty && note.contains(Self.plain(words)) }
        var logs: [ProposedLog] = []
        for log in self.logs {
            guard let item = catalog.items.first(where: { $0.uri == log.uri }) else { continue }
            var log = log
            switch item.shape {
            case .note: log.answers.removeAll { !isThere($0.text) }
            case .form(let columns):
                log.answers.removeAll { answer in
                    columns.first { $0.key == answer.column }?.kind == .text && !isThere(answer.text)
                }
            default: break
            }
            if !log.answers.isEmpty, !logs.contains(log) { logs.append(log) }
        }
        return LogPlan(logs: logs, left: left.map { Left(JSText.trim($0.words), uri: $0.uri) }.filter { isThere($0.words) })
    }

    /// For telling whether words are the same: no case, one space between, and
    /// either apostrophe.
    private static func plain(_ s: String) -> String {
        JSText.trim(JSText.collapseWS(s)).lowercased().replacingOccurrences(of: "’", with: "'")
    }
}
