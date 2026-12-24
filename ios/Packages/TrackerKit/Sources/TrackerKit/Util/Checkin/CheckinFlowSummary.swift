// The summary's own words (docs/ios/port/04-utils-core.md §2.2.10, §3.11;
// vectors §5.4; `src/utils/checkinFlow.js`): the line under its title, a
// challenge an answer counted in, how long a Later card stays open, the one
// privacy sentence, and the streak with its rule printed.
//
// PRIVACY (spec §7, D-26). One sentence for every answer shown, from the
// trackers' visibilities. A form whose columns have one of their own names
// them ("Ride’s Heart rate"), and a private column brings the not-encrypted
// sentence with it. The app never says more is hidden than is.

import Foundation

/// The one sentence about who can see the answers.
public struct PrivacySentence: Sendable, Hashable {
    /// "public" while any of them is, else "off-profile"; the log sheet's own
    /// "space", and "device" for what stays on this one.
    public var kind: String
    public var text: String

    public init(kind: String, text: String) {
        self.kind = kind
        self.text = text
    }
}

/// A streak ("24 days") and the rule it is counted by.
public struct StreakWordsResult: Sendable, Hashable {
    public var value: String
    public var rule: String

    public init(value: String, rule: String) {
        self.value = value
        self.rule = rule
    }
}

public extension CheckinFlow {
    /// "five"; a figure past ten.
    static func numberWord(_ n: Double) -> String {
        let k = Analytics.numberOr0(n).rounded(.towardZero)
        return k >= 0 && k <= 10 ? numbers[Int(k)] : jsNumberString(k)
    }

    /// "Five answered, one for later. Tap any to change it.", without the
    /// parts that are none.
    static func summaryLine(answered: Int = 0, skipped: Int = 0, later: Int = 0, open: Int = 0,
                            desktop: Bool = false) -> String {
        let parts = [(answered, "answered"), (skipped, "said no to"), (later, "for later"), (open, "still to ask")]
            .filter { $0.0 != 0 }
            .map { "\(numberWord(Double($0.0))) \($0.1)" }
        guard !parts.isEmpty else { return "Nothing answered yet." }
        return "\(GoalPace.cap(parts.joined(separator: ", "))). \(desktop ? "Choose" : "Tap") any to change it."
    }

    /// "in October" for a challenge inside one month, else "so far".
    func challengePeriodWords(start: String?, end: String?) -> String {
        let from = JSText.utf16Prefix(start ?? "", 7), to = JSText.utf16Prefix(end ?? "", 7)
        guard JSText.utf8Equal(from, to), let first = model.parseDay("\(from)-01") else { return "so far" }
        return "in \(words.string(first, .monthLong))"
    }

    /// Your rank in a challenge an answer counted in: nil until someone else
    /// is on its board, or where you aren't.
    static func raceRank(_ board: [(rank: Int?, you: Bool)]) -> Int? {
        guard board.count >= 2, let rank = board.first(where: \.you)?.rank, rank > 0 else { return nil }
        return rank
    }

    /// "Now 2nd in Autumn kilometres"; the name alone with no rank.
    static func raceTitle(_ name: String?, rank: Int?) -> String {
        let trimmed = JSText.trim(name ?? "")
        let words = trimmed.isEmpty ? "A challenge" : trimmed
        guard let rank, rank > 0 else { return words }
        return "Now \(ordinal(rank)) in \(words)"
    }

    /// How long a Later card stays open.
    static func laterWords(_ c: CheckinDef?) -> String {
        let schedule = CheckinModel.normalizeSchedule(c?.schedule)
        if schedule.kind == .times {
            return "Later, open till \(CheckinModel.catchUpUntil == "12:00" ? "noon" : CheckinModel.catchUpUntil)"
        }
        return schedule.kind == .count && schedule.period == .week ? "Later, open this week" : "Later, open today"
    }

    /// Who can see the answers of these trackers; nil with none.
    static func privacySentence(_ t: [TrackerRef]) -> PrivacySentence? {
        guard let first = t.first else { return nil }
        if t.contains(where: FieldPrivacy.hasFieldVisibility) { return columnPrivacySentence(t) }
        let off = t.filter { !Units.isString($0.value["visibility"], "public") }
        if off.isEmpty { return PrivacySentence(kind: "public", text: allPublic(t)) }
        if off.count == t.count {
            let text = t.count == 1 ? "\(nameOf(first)) is off your profile." : "Your answers are off your profile."
            return PrivacySentence(kind: "off-profile", text: text)
        }
        let words = named(off.map(nameOf), many: "of these")
        // Only the count is capitalised: a name keeps its own first letter.
        let names = off.count > 3 ? GoalPace.cap(words) : words
        return PrivacySentence(kind: "public", text: "\(names) \(be(off.count)) off your profile. The rest is public.")
    }

    /// The streak with its rule printed; nil when there is none.
    static func streakWords(_ c: CheckinDef?, _ r: StreakResult?) -> StreakWordsResult? {
        guard let r, r.length >= 1 else { return nil }
        let schedule = CheckinModel.normalizeSchedule(c?.schedule)
        let times = switch schedule.count {
        case 1: "once"
        case 2: "twice"
        default: "\(schedule.count) times"
        }
        if r.unit == .week {
            return StreakWordsResult(value: "\(r.length) \(r.length == 1 ? "week" : "weeks")", rule: "Weeks you checked in \(times).")
        }
        let counted = schedule.kind == .count && schedule.count > 1 ? " \(times)" : ""
        let rest = schedule.kind == .anytime ? "" : " One rest day a week is fine."
        return StreakWordsResult(value: "\(r.length) \(r.length == 1 ? "day" : "days")", rule: "Days you checked in\(counted).\(rest)")
    }
}

// MARK: - The parts

extension CheckinFlow {
    private static let numbers = ["no", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten"]

    /// "1st", "2nd", "11th".
    private static func ordinal(_ n: Int) -> String {
        if (11 ... 13).contains(n % 100) { return "\(n)th" }
        switch n % 10 {
        case 1: return "\(n)st"
        case 2: return "\(n)nd"
        case 3: return "\(n)rd"
        default: return "\(n)th"
        }
    }

    private static func be(_ n: Int) -> String { n == 1 ? "is" : "are" }

    /// Up to three by name ("Mood, Run and Ride"), else counted ("four of
    /// these", "five columns").
    private static func named(_ names: [String], many: String) -> String {
        if names.count > 3 { return "\(numberWord(Double(names.count))) \(many)" }
        guard names.count > 1, let last = names.last else { return names.first ?? "" }
        return "\(names.dropLast().joined(separator: ", ")) and \(last)"
    }

    private static func allPublic(_ t: [TrackerRef]) -> String {
        t.count == 1 ? "\(nameOf(t[0])) is public." : "Your answers are public."
    }

    /// `privacySentence` where a form's columns have a visibility of their own.
    private static func columnPrivacySentence(_ list: [TrackerRef]) -> PrivacySentence {
        var off: [String] = [], kept: [String] = []
        var allOff = true
        for t in list {
            let vis = FieldPrivacy.trackerVisibility(t)
            if vis == .public { allOff = false } else { off.append(nameOf(t)) }
            guard vis != .private, FieldPrivacy.hasFieldVisibility(t) else { continue }
            for f in fields(t) {
                let own = trimmed(jsTruthy(f.raw["label"]) ? f.raw["label"] : f.raw["key"])
                let column = "\(nameOf(t))’s \(own.isEmpty ? "column" : own)"
                switch FieldPrivacy.fieldVisibility(t, .column(f)) {
                case .private: kept.append(column)
                case .unlisted where vis == .public: off.append(column)
                default: break
                }
            }
        }
        var parts: [String] = []
        if allOff {
            parts.append("\(list.count == 1 ? "\(nameOf(list[0])) is" : "your answers are") off your profile")
        } else if !off.isEmpty {
            parts.append("\(named(off, many: "of these")) \(be(off.count)) off your profile")
        }
        if !kept.isEmpty { parts.append("\(named(kept, many: "columns")) \(be(kept.count)) kept in your private space") }
        guard !parts.isEmpty else { return PrivacySentence(kind: "public", text: allPublic(list)) }
        var text = "\(GoalPace.cap(parts.joined(separator: ", and ")))."
        if !allOff { text += " The rest is public." }
        if !kept.isEmpty { text += " \(SpaceCopy.notEncrypted)" }
        return PrivacySentence(kind: allOff ? "off-profile" : "public", text: text)
    }
}
