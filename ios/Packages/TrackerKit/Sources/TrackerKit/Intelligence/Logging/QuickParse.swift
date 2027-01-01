// A note about the day read by rules alone
// (docs/ios/port/22-foundation-models.md §11.1, §12): what Log in your own
// words proposes at once, and all it has where there is no on-device model.
// It knows short plain notes ("ran 5k, slept badly and 2 coffees"): a tracker
// by its name or the verb for it, a figure beside its unit, a day. What it
// can't tell it sets aside and says, and never fills in.
//
// English words only, as the prompts are (I-17). A figure is handed on as it
// was typed, and `LogWords` reads it.

import Foundation

public enum QuickParse {
    /// - Parameter catalog: The trackers it can log to.
    public static func plan(_ note: String, _ catalog: LogCatalog) -> LogPlan {
        var plan = LogPlan(), day = ProposedLog.Day.today
        /// The form the last clause logged a row of: "squat 60 kg, 3 sets" is one.
        var open: (item: LogCatalog.Item, at: Int)?
        for text in clauses(note) {
            let clause = Clause(text, catalog)
            if let said = clause.day, clause.leadsWithDay { day = said }
            let when = clause.day ?? day
            if clause.words.isEmpty { continue }

            // A journal's whole clause is its entry, whatever else is named in it.
            guard let item = best(clause, catalog) else {
                if let (item, at) = open, let more = answers(clause, item, whole: false)?.answers {
                    let new = more.filter { one in !plan.logs[at].answers.contains { $0.column == one.column } }
                    if !new.isEmpty {
                        plan.logs[at].answers = ordered(plan.logs[at].answers + new, item)
                        continue
                    }
                }
                plan.left.append(.init(text))
                continue
            }
            if let (answers, category) = answers(clause, item, whole: true) {
                plan.logs.append(ProposedLog(uri: item.uri, day: when, answers: answers, category: category))
                if case .form = item.shape { open = (item, plan.logs.count - 1) } else { open = nil }
            } else {
                plan.left.append(.init(text, uri: item.uri))
            }
        }
        return plan
    }

    // MARK: Clauses

    private static let hourAnd = JSPattern(#"(\d\s*(?:h|hrs?|hours?))\s+and\s+(?=\d+\s*(?:m|mins?|minutes?)\b)"#, ignoringCase: true)
    private static let joint = JSPattern(#"\s*(?:[;!?\n]+|,(?!\d)|\.(?!\d)|\b(?:and|then|plus)\b|&)\s*"#, ignoringCase: true)

    /// "ran 5k, slept badly and 2 coffees" → three. A comma inside a figure
    /// isn't one between two.
    static func clauses(_ note: String) -> [String] {
        let note = hourAnd.replacing(in: note) { "\($0[1] ?? "") " }
        return joint.replacing(in: note) { _ in "\u{1F}" }.split(separator: "\u{1F}").map { JSText.trim(String($0)) }.filter { !$0.isEmpty }
    }

    private struct Figure {
        /// As typed: "5", "52:10".
        var text: String
        var unit: String
        /// Where it is among the words.
        var at: Range<Int>
    }

    private struct Clause {
        /// As typed, its day left out.
        var typed: [String] = []
        /// The same, folded.
        var words: [String] = []
        var figures: [Figure] = []
        var day: ProposedLog.Day?
        var leadsWithDay = false
        var isNegative = false

        init(_ text: String, _ catalog: LogCatalog) {
            for (i, raw) in JSText.words(text).enumerated() {
                let word = QuickParse.fold(raw)
                if let said = ["today": ProposedLog.Day.today, "yesterday": .yesterday][word] {
                    day = said
                    if i == 0 { leadsWithDay = true }
                    continue
                }
                typed.append(raw)
                words.append(word)
            }
            isNegative = words.contains { ["no", "not", "didn't", "didnt", "never", "skipped", "without"].contains($0) }
            let own = Set(catalog.items.map { QuickParse.stem(QuickParse.fold($0.unit)) }.filter { !$0.isEmpty })
            var i = 0
            while i < words.count {
                if let figure = QuickParse.figure(words, at: i, own: own) {
                    figures.append(figure)
                    i = figure.at.upperBound
                } else {
                    i += 1
                }
            }
        }

        /// The words that aren't part of a figure.
        var others: [(at: Int, word: String)] {
            words.enumerated().filter { i, _ in !figures.contains { $0.at.contains(i) } }.map { ($0.offset, $0.element) }
        }

        /// Its lengths of time, joined: "1h 30m". A clock face is one.
        var length: String? {
            if let clock = figures.first(where: { $0.text.contains(":") }) { return clock.text }
            let parts = figures.filter { Workout.timeUnitSeconds($0.unit) != nil }.map { "\($0.text) \($0.unit)" }
            return parts.isEmpty ? nil : parts.joined(separator: " ")
        }
    }

    // MARK: Figures

    private static let number = JSPattern(#"^(\d+(?:[.,:]\d+)*)(?:/\d+)?([^\d\s/]*)$"#)
    private static let counted = ["a": "1", "an": "1", "one": "1", "two": "2", "three": "3", "four": "4", "five": "5", "six": "6",
                                  "seven": "7", "eight": "8", "nine": "9", "ten": "10", "eleven": "11", "twelve": "12"]

    /// "5k", "45 minutes", "2 cups", "half an hour", "3 of 5" at a word, with
    /// the unit where the word after it is one.
    private static func figure(_ words: [String], at i: Int, own: Set<String>) -> Figure? {
        func word(_ i: Int) -> String { words.indices.contains(i) ? words[i] : "" }
        func isUnit(_ w: String) -> Bool {
            !w.isEmpty && (Units.recogniseUnit(w) != nil || Workout.timeUnitSeconds(w) != nil || own.contains(stem(w)))
        }
        if word(i) == "half", ["an", "a"].contains(word(i + 1)), word(i + 2) == "hour" { return Figure(text: "30", unit: "min", at: i..<i + 3) }
        if let match = number.firstMatch(in: word(i)), let text = match[1] {
            var end = i + 1, unit = match[2] ?? ""
            if unit.isEmpty {
                if !word(end + 1).isEmpty, isUnit("\(word(end)) \(word(end + 1))") {
                    unit = "\(word(end)) \(word(end + 1))"
                    end += 2
                } else if isUnit(word(end)) || (word(end + 1) == "of" && number.firstMatch(in: word(end + 2)) == nil && !word(end).isEmpty && word(end) != "of"
                    && word(end) != "out") {
                    // "2 mugs of coffee" says mugs, which is for the tracker to refuse.
                    unit = word(end)
                    end += 1
                }
            }
            // "3 of 5", "7 out of 10": what it is out of is no figure of its own.
            if unit.isEmpty {
                let of = word(end) == "out" ? end + 1 : end
                if word(of) == "of", number.firstMatch(in: word(of + 1)) != nil { end = of + 2 }
            }
            return Figure(text: text, unit: unit, at: i..<end)
        }
        // "1h30m"
        if word(i).first?.isNumber == true, Workout.parseMoving(word(i)) != nil {
            return Figure(text: word(i), unit: "", at: i..<i + 1)
        }
        guard let n = counted[word(i)] else { return nil }
        if isUnit(word(i + 1)) { return Figure(text: n, unit: word(i + 1), at: i..<i + 2) }
        // "a coffee", and never the "a" of "had a bad night".
        return Figure(text: n, unit: "", at: i..<i + 1)
    }

    // MARK: Which tracker

    private static let verbs = ["ran": "run", "jogged": "run", "slept": "sleep", "swam": "swim", "rode": "ride", "biked": "ride", "cycled": "cycle",
                                "drank": "drink", "ate": "eat", "wrote": "write", "felt": "mood", "feeling": "mood", "weighed": "weight",
                                "weigh": "weight", "lifted": "lift", "rowed": "row", "hiked": "hike", "walked": "walk", "dreamt": "dream"]
    private static let passedOver: Set<String> = ["i", "the", "my", "of", "for", "to", "in", "on", "at", "a", "an", "did", "had", "have", "was", "went",
                                                  "and", "with", "some", "this", "it"]

    /// The tracker a clause names, one that takes what it says before one that
    /// doesn't, and the first of those in the list.
    private static func best(_ clause: Clause, _ catalog: LogCatalog) -> LogCatalog.Item? {
        let said = clause.words.filter { !passedOver.contains($0) && $0.first?.isNumber != true }
        func isSaid(_ word: String) -> Bool { said.contains { isSame($0, word) } }
        var best: (item: LogCatalog.Item, score: Int)?
        for item in catalog.items {
            let name = JSText.words(item.name).map(fold).filter { !passedOver.contains($0) }
            let named = name.count(where: isSaid)
            var score = named * 4 + (named > 0 && named == name.count ? 2 : 0)
            if named == 0 {
                if !item.noun.isEmpty, isSaid(item.noun) { score = 3 }
                // "Wrote: Deep", "squat 60 kg": one of its own words, whole.
                else if let own = vocabulary(item), own.contains(where: { word in contains(clause.words, word) }) { score = 2 }
                else if !item.unit.isEmpty, clause.figures.contains(where: { stem($0.unit) == stem(fold(item.unit)) }),
                        Units.recogniseUnit(item.unit) == nil, Workout.timeUnitSeconds(item.unit) == nil { score = 2 }
            }
            guard score > 0 else { continue }
            if answers(clause, item, whole: true) != nil { score += 1 }
            if score > best?.score ?? 0 { best = (item, score) }
        }
        return best?.item
    }

    private static func vocabulary(_ item: LogCatalog.Item) -> [String]? {
        switch item.shape {
        case .choice(let own): own
        case .time(let categories): categories
        case .form(let columns): columns.flatMap { column in if case .choice(let own) = column.kind { own } else { [String]() } }
        default: nil
        }
    }

    // MARK: What it says

    /// How well something went, of five.
    private static let feelings: [(fifth: Int, words: Set<String>)] = [
        (1, ["terribly", "terrible", "awful", "awfully", "horrible", "horribly"]), (2, ["badly", "bad", "poorly", "poor", "low", "rough", "tired"]),
        (3, ["ok", "okay", "fine", "alright", "meh", "average"]), (4, ["well", "good", "nicely", "happy"]),
        (5, ["great", "amazing", "amazingly", "excellent", "brilliant", "brilliantly", "perfectly", "perfect", "fantastic"]),
    ]

    /// - Parameter whole: The clause is about this tracker. Otherwise it may
    ///   only add to the row before it.
    private static func answers(_ clause: Clause, _ item: LogCatalog.Item, whole: Bool) -> (answers: [ProposedLog.Answer], category: String?)? {
        func one(_ text: String?, _ category: String? = nil) -> (answers: [ProposedLog.Answer], category: String?)? {
            text.map { ([ProposedLog.Answer($0)], category) }
        }
        func own(_ words: [String]) -> String? { words.first { contains(clause.words, $0) } }
        switch item.shape {
        case .toggle: return one(clause.isNegative ? "no" : "yes")
        case .count, .amount: return clause.isNegative ? nil : one(amount(clause, item))
        case .rating(let range):
            if let figure = clause.figures.first(where: { figure in Int(figure.text).map(range.contains) ?? false && figure.unit.isEmpty
                && counted[clause.words[figure.at.lowerBound]] != "1" }) { return one(figure.text) }
            guard let fifth = feelings.first(where: { !$0.words.isDisjoint(with: clause.words) })?.fifth, !clause.isNegative else { return nil }
            return one(String(range.lowerBound + Int(jsRound(Double(fifth - 1) / 4 * Double(range.count - 1)))))
        case .time(let categories): return clause.isNegative ? nil : one(clause.length, own(categories))
        case .note: return one(journal(clause, item))
        case .choice(let words): return one(own(words))
        case .form(let columns):
            let found = clause.isNegative ? [] : row(clause, columns, whole: whole, isWorkout: !item.noun.isEmpty)
            return found.isEmpty ? nil : (found, nil)
        }
    }

    private static func amount(_ clause: Clause, _ item: LogCatalog.Item) -> String? {
        /// "2 coffees" counts them: what follows isn't a unit.
        let name = JSText.words(item.name).map(fold)
        func plain(_ figure: Figure) -> String {
            let isName = name.contains { isSame($0, figure.unit) }
            return figure.unit.isEmpty || isName ? figure.text : "\(figure.text) \(figure.unit)"
        }
        let figures = clause.figures.filter { !$0.text.contains(":") }
        if case .amount(let dimension?) = item.shape {
            // "ran 5k in 28 min": the one that is a distance.
            return (figures.first { fits($0, dimension) } ?? figures.first { Workout.timeUnitSeconds($0.unit) == nil && counted[clause.words[$0.at.lowerBound]] != "1" })
                .map(plain)
        }
        return (figures.first { !$0.unit.isEmpty && stem($0.unit) == stem(fold(item.unit)) } ?? figures.first).map(plain)
    }

    private static func fits(_ figure: Figure, _ dimension: MeasureDimension) -> Bool {
        if figure.unit == "k" { return dimension == .distance }
        return Units.recogniseUnit(figure.unit, hint: dimension.rawValue).map { dimension.units.contains($0.unit) } ?? false
    }

    /// A journal's entry, as it was typed: after its name where that leads.
    private static func journal(_ clause: Clause, _ item: LogCatalog.Item) -> String? {
        var typed = clause.typed
        let name = JSText.words(item.name)
        if typed.count > name.count, zip(typed, name).allSatisfy({ fold($0) == fold($1) }) { typed.removeFirst(name.count) }
        let text = JSText.trim(typed.joined(separator: " "))
        return text.isEmpty || zip(JSText.words(text), name).allSatisfy({ fold($0) == fold($1) }) && JSText.words(text).count == name.count ? nil : text
    }

    private static func row(_ clause: Clause, _ columns: [LogCatalog.Column], whole: Bool, isWorkout: Bool) -> [ProposedLog.Answer] {
        var used: Set<Int> = [], out: [ProposedLog.Answer] = []
        func free(_ isIt: (Figure) -> Bool) -> Figure? {
            guard let i = clause.figures.indices.first(where: { !used.contains($0) && isIt(clause.figures[$0]) }) else { return nil }
            used.insert(i)
            return clause.figures[i]
        }
        /// "8 reps", "reps 8": the word beside it is the column's.
        func isBeside(_ figure: Figure, _ label: String) -> Bool {
            let words = JSText.words(label).map(fold), at = figure.at
            let beside = [at.lowerBound - 1, at.upperBound].filter(clause.words.indices.contains).map { clause.words[$0] } + [figure.unit]
            return words.contains { word in beside.contains { isSame($0, word) } }
        }
        func answer(_ column: LogCatalog.Column, _ text: String) { out.append(.init(text, column: column.key)) }

        // What says which column it is, before what only might be.
        for column in columns {
            switch column.kind {
            case .number(let dimension?):
                if let figure = free({ fits($0, dimension) }) { answer(column, "\(figure.text) \(figure.unit == "k" ? "km" : figure.unit)") }
            case .number, .rating:
                if let figure = free({ isBeside($0, column.label) }) { answer(column, figure.text) }
            case .moving, .minutes:
                if let length = clause.length, !out.contains(where: { $0.text == length }) {
                    for (i, figure) in clause.figures.enumerated() where figure.text.contains(":") || Workout.timeUnitSeconds(figure.unit) != nil { used.insert(i) }
                    answer(column, length)
                }
            case .choice(let own):
                if let word = own.first(where: { contains(clause.words, $0) }) { answer(column, word) }
            case .toggle:
                if contains(clause.words, column.label) { answer(column, "yes") }
            case .text: break
            }
        }
        // "ran 5": a bare figure is how far.
        if whole, isWorkout, let far = columns.first(where: { $0.key == WorkoutKey.distance.rawValue }), !out.contains(where: { $0.column == far.key }),
           let figure = free({ $0.unit.isEmpty && counted[clause.words[$0.at.lowerBound]] != "1" }) {
            answer(far, figure.text)
        }
        return out
    }

    private static func ordered(_ answers: [ProposedLog.Answer], _ item: LogCatalog.Item) -> [ProposedLog.Answer] {
        guard case .form(let columns) = item.shape else { return answers }
        return columns.compactMap { column in answers.first { $0.column == column.key } }
    }

    // MARK: Words

    /// No case, no accents, a straight apostrophe, and no mark at either end.
    fileprivate static func fold(_ s: String) -> String {
        let plain = s.replacingOccurrences(of: "’", with: "'").folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        return plain.trimmingCharacters(in: CharacterSet.punctuationCharacters.subtracting(CharacterSet(charactersIn: "%°")))
    }

    /// "coffees" → "coffee", "cycling" → "cycl".
    fileprivate static func stem(_ word: String) -> String {
        for end in ["ing", "ed", "es", "s", "e"] where word.count > end.count + 2 && word.hasSuffix(end) { return String(word.dropLast(end.count)) }
        return word
    }

    /// "ran" and "Running", "coffees" and "Coffee".
    private static func isSame(_ said: String, _ name: String) -> Bool {
        if said.isEmpty || name.isEmpty { return false }
        if said == name { return true }
        let a = stem(verbs[said] ?? said), b = stem(name)
        return a == b || (min(a.count, b.count) >= 3 && (a.hasPrefix(b) || b.hasPrefix(a)) && abs(a.count - b.count) <= 3)
    }

    /// Whether its words are there, in a row.
    private static func contains(_ words: [String], _ phrase: String) -> Bool {
        let phrase = JSText.words(phrase).map(fold)
        guard !phrase.isEmpty, phrase.count <= words.count else { return false }
        return (0...words.count - phrase.count).contains { at in zip(words[at...], phrase).allSatisfy { $0 == $1 || stem($0) == stem($1) } }
    }
}
