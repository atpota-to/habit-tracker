import Foundation

// The words the web's primitives compose for themselves (10 §9, §10, §13):
// a chart's text alternative, a control's name, a count, an ordinal. Each
// function follows the JSX it names, so a SwiftUI view passes the result to
// `accessibilityLabel` or `Text` and composes nothing itself. On the web
// several of these are a visible word and a hidden one side by side; here
// each is one string, in the order a reader hears it.
//
// `DesignStrings` holds the fixed words (10 §10), so none is typed twice.

/// Text the design system's primitives compose from their values.
public enum A11yText {
    // MARK: Avatar

    /// Avatar.jsx#initialsOf: the first character of the first word and of
    /// the last, or the first two of a single word, in upper case. One "@"
    /// at the very start is dropped; nothing to read gives "".
    ///
    /// A character here is a whole grapheme (`JSText.graphemes`), where the
    /// JS takes a code point: "👍🏽 Bob" is "👍🏽B", not the web's "👍B", and an
    /// accent written as its own code point stays on its letter (10 §9.6).
    public static func initials(of name: String) -> String {
        let all = name.unicodeScalars
        let scalars = all.first == "@" ? all.dropFirst() : all[...]
        // trim(), split(/\s+/) and filter(Boolean) in one: the words.
        let words = scalars.split(whereSeparator: JSText.isWhitespace).map { String($0) }
        guard let firstWord = words.first, let lastWord = words.last else { return "" }
        let lead = JSText.graphemes(firstWord)
        let first = lead.first.map { String($0) } ?? ""
        let second: String
        if words.count > 1 {
            second = JSText.graphemes(lastWord).first.map { String($0) } ?? ""
        } else {
            second = lead.count > 1 ? String(lead[1]) : ""
        }
        return (first + second).uppercased()
    }

    // MARK: ClockFace

    /// ClockFace.jsx#formatElapsed: "0:42", "12:05", "1:06:12". Hours only
    /// when there are some; minutes padded to two digits only beside hours;
    /// seconds always two digits.
    ///
    /// The seconds are `max(0, floor(seconds))`, with nil and NaN as 0. An
    /// infinity has no clock reading and is 0 too (the JS prints
    /// "Infinity:NaN:NaN" for it).
    public static func formatElapsed(seconds: Double?) -> String {
        formatElapsed(seconds: wholeSeconds(seconds))
    }

    /// `formatElapsed` of whole seconds; a negative count is 0.
    public static func formatElapsed(seconds: Int) -> String {
        let t = max(0, seconds)
        let h = t / 3600
        let m = (t % 3600) / 60
        let sec = twoDigits(t % 60)
        return h != 0 ? "\(h):\(twoDigits(m)):\(sec)" : "\(m):\(sec)"
    }

    /// ClockFace.jsx#spoken: "1 hour 6 minutes 12 seconds", the parts that
    /// are 0 left out, "0 seconds" for none. Singular only for 1.
    public static func spokenDuration(seconds: Double?) -> String {
        spokenDuration(seconds: wholeSeconds(seconds))
    }

    /// `spokenDuration` of whole seconds; a negative count is 0.
    public static func spokenDuration(seconds: Int) -> String {
        let t = max(0, seconds)
        func part(_ n: Int, _ word: String) -> String? {
            n != 0 ? "\(n) \(word)\(n == 1 ? "" : "s")" : nil
        }
        let parts = [part(t / 3600, "hour"), part((t % 3600) / 60, "minute"), part(t % 60, "second")].compactMap { $0 }
        return parts.isEmpty ? "0 seconds" : parts.joined(separator: " ")
    }

    /// The clock's name for a reader: "Reading, 1 hour 6 minutes"
    /// (`timerLabel`, then the time in words). Never announced each second.
    public static func clockName(timerLabel: String = DesignStrings.time, seconds: Int) -> String {
        "\(timerLabel), \(spokenDuration(seconds: seconds))"
    }

    /// `Math.max(0, Math.floor(seconds || 0))` as a whole number.
    private static func wholeSeconds(_ seconds: Double?) -> Int {
        guard let seconds, seconds.isFinite, seconds > 0 else { return 0 }
        let whole = seconds.rounded(.down)
        // Past what an Int holds there is no clock to read either.
        return whole < 9.2e18 ? Int(whole) : 0
    }

    private static func twoDigits(_ n: Int) -> String {
        n < 10 ? "0\(n)" : "\(n)"
    }

    // MARK: TextArea, NoteInput

    /// TextArea.jsx#countShows: whether the character count shows. Never
    /// without a `max` (nil or 0); else when `always`, or in the last 20%
    /// (`max - length <= ceil(max * 0.2)`).
    ///
    /// `length` is the JS string length, UTF-16 units (`text.utf16.count`),
    /// as `maxLength` counts on the web.
    public static func countShows(length: Int, max: Int?, always: Bool = false) -> Bool {
        guard let max, max != 0 else { return false }
        return always || Double(max - length) <= (Double(max) * 0.2).rounded(.up)
    }

    /// CharCount's words: "1 character left", "40 characters left", never
    /// under 0.
    public static func charCountText(length: Int, max: Int) -> String {
        let left = Swift.max(0, max - length)
        return left == 1 ? "1 character left" : "\(left) characters left"
    }

    // MARK: TabBar, Sidebar

    /// navIcons.jsx#badgeText: the count on a place's icon, "99+" above 99.
    public static func badgeText(_ n: Int) -> String {
        n > 99 ? "99+" : "\(n)"
    }

    /// navIcons.jsx#badgeWords: "3 new" for a reader, "" for none.
    public static func badgeWords(_ n: Int) -> String {
        n > 0 ? "\(n) new" : ""
    }

    /// A place's name with its badge: "You, 5 new notifications". The words
    /// are `badgeLabel`, else `badgeWords`; no badge, the name alone.
    public static func navItemName(_ label: String, badge: Int, badgeLabel: String? = nil) -> String {
        badge > 0 ? "\(label), \(badgeLabel ?? badgeWords(badge))" : label
    }

    /// Sidebar.jsx: the check-in button's name, in the order it reads:
    /// "6 to go, Start Evening check-in".
    public static func sidebarCheckinLabel(text: String, startLabel: String? = nil, name: String) -> String {
        "\(text), \(startLabel ?? DesignStrings.start) \(name)"
    }

    // MARK: FeedCard

    /// The like button's name: "Like" with no count, "Like, 1 like",
    /// "Like, 3 likes".
    public static func likeLabel(count: Int?) -> String {
        guard let count else { return DesignStrings.like }
        return "\(DesignStrings.like), \(count) \(count == 1 ? "like" : "likes")"
    }

    /// The replies button's name: "Replies" with no count, "Replies, 1".
    public static func repliesLabel(count: Int?) -> String {
        guard let count else { return DesignStrings.replies }
        return "\(DesignStrings.replies), \(count)"
    }

    /// FeedCard.jsx#Figure: a read-only figure's words, "4 likes",
    /// "1 reply". Nil for no count: nothing is drawn then.
    public static func feedFigureText(count: Int?, one: String, many: String) -> String? {
        guard let count else { return nil }
        return "\(count) \(count == 1 ? one : many)"
    }

    /// FeedReplies: the reply field's name and prompt: `fieldLabel`, else
    /// "Reply to Mira", else "Reply".
    public static func replyFieldName(replyTo: String? = nil, fieldLabel: String? = nil) -> String {
        if let fieldLabel, !fieldLabel.isEmpty { return fieldLabel }
        if let replyTo, !replyTo.isEmpty { return "Reply to \(replyTo)" }
        return DesignStrings.reply
    }

    // MARK: Section, BackLink, Chip, Field, Empty, Toast

    /// Section.jsx#Action: an action's name gets its section's title, "See
    /// all, Groups and challenges", unless its own words already hold the
    /// title whatever the case ("All settings" under Settings).
    ///
    /// The case is taken off as `toLowerCase()` takes it (`JSText.lowercased`),
    /// so a capital sigma that ends a word matches "ς" and not "σ": "ΟΔΟΣ
    /// ΑΛΦΑ" already holds the title "οδος".
    public static func sectionActionName(label: String, title: String?) -> String {
        guard let title, !title.isEmpty, !includes(JSText.lowercased(label), JSText.lowercased(title)) else { return label }
        return "\(label), \(title)"
    }

    /// BackLink.jsx: "Back to Friends", the visible word after "Back to ".
    /// A `plain` link is named by its word alone.
    public static func backLinkName(_ word: String, plain: Bool = false) -> String {
        plain ? word : DesignStrings.backTo + word
    }

    /// Chip.jsx: an editable chip's remove button, "Remove 5 km", or
    /// `removeLabel` when the caller gives one.
    public static func removeChipName(text: String?, removeLabel: String? = nil) -> String {
        if let removeLabel, !removeLabel.isEmpty { return removeLabel }
        guard let text else { return DesignStrings.remove }
        return "\(DesignStrings.remove) \(text)"
    }

    /// Field.jsx#FieldLabel: a label and its note, "How precise · fixed
    /// once you log".
    public static func fieldLabel(_ label: String, note: String?) -> String {
        guard let note, !note.isEmpty else { return label }
        return label + DesignStrings.labelNoteSeparator + note
    }

    /// Empty.jsx (`live`): what an empty state announces, its title and its
    /// message joined with ". ".
    public static func emptyAnnouncement(title: String?, message: String?) -> String {
        [title, message].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ". ")
    }

    /// Toast.jsx: an error toast's words for a reader, "Error: " first.
    public static func errorToastText(_ message: String) -> String {
        DesignStrings.errorPrefix + message
    }

    // MARK: LevelCard

    /// "1,140": `xpToNext` in the locale's digits and grouping
    /// (`Number#toLocaleString()`), drawn and spoken alike.
    public static func levelXP(_ xpToNext: Int, locale: Locale) -> String {
        JSFormat.formatNum(Double(xpToNext), locale: locale)
    }

    /// The drawn "340 XP to 10"; nil with no `xpToNext`. The next level is
    /// `level + 1` unless the caller says.
    public static func levelXPText(level: Int, xpToNext: Int?, nextLevel: Int?, locale: Locale) -> String? {
        guard let xpToNext else { return nil }
        return "\(levelXP(xpToNext, locale: locale)) XP to \(nextLevel ?? level + 1)"
    }

    /// LevelCard.jsx's default name: "Level 9, Committed. 340 XP to 10."
    /// The title is left out when empty, the XP sentence when `xpToNext` is
    /// nil (a 0 is printed).
    public static func levelSummary(level: Int, title: String?, xpToNext: Int?, nextLevel: Int?, locale: Locale) -> String {
        var summary = "Level \(level)"
        if let title, !title.isEmpty { summary += ", \(title)" }
        summary += "."
        if let xp = levelXPText(level: level, xpToNext: xpToNext, nextLevel: nextLevel, locale: locale) {
            summary += " \(xp)."
        }
        return summary
    }

    /// The card's name when it opens something: the summary, then the note
    /// as a sentence of its own ("… 340 XP to 10. 23 days checked in.").
    public static func levelLinkName(summary: String, note: String?) -> String {
        guard let note, !note.isEmpty else { return summary }
        return "\(summary) \(note)."
    }

    // MARK: CheckinHero

    /// CheckinHero.jsx#HEADLINES: the hero's big line by state.
    ///
    /// `state` is the web's word: "due" ("6 to go"), "upcoming" ("Next at
    /// 20:30", or "Nothing due" with no time), "waiting" ("One is waiting",
    /// "3 are waiting"), "partial" ("2 of 3 today"), "catchup" ("One left
    /// from last night", "2 left from last night"). Any other word reads as
    /// "due", as on the web. `waiting` and `catchup` use the singular for
    /// any `remaining` of 1 or less.
    public static func heroHeadline(
        state: String, remaining: Int = 0, done: Int = 0, total: Int = 0, nextTime: String? = nil
    ) -> String {
        switch state {
        case "upcoming":
            if let nextTime, !nextTime.isEmpty { return "Next at \(nextTime)" }
            return "Nothing due"
        case "waiting":
            return remaining > 1 ? "\(remaining) are waiting" : "One is waiting"
        case "partial":
            return "\(done) of \(total) today"
        case "catchup":
            return remaining > 1 ? "\(remaining) left from last night" : "One left from last night"
        default:
            return "\(remaining) to go"
        }
    }

    /// CheckinHero.jsx#START: the Start button's word by state. "Start" for
    /// "due", "partial" and any word that is no state.
    public static func heroStartLabel(state: String) -> String {
        switch state {
        case "upcoming": "Start now"
        case "waiting": "Answer now"
        case "catchup": "Answer it now"
        default: DesignStrings.start
        }
    }

    /// "or press Space": the hint under Start on iPad with a keyboard.
    public static func heroKeyHint(_ key: String) -> String {
        DesignStrings.orPress + key
    }

    // MARK: Progress

    /// Progress.jsx: the bar's value, "Question 3 of 6". `current` is held
    /// inside `1...total` and `total` to 1 at least, as the bar draws them.
    public static func progressValueText(current: Int, total: Int) -> String {
        let segments = ProgressSegments(total: total, current: current)
        return "Question \(segments.current) of \(segments.total)"
    }

    /// The printed count after the bar, "3 of 6" (hidden from a reader: the
    /// value already says it).
    public static func progressCountText(current: Int, total: Int) -> String {
        let segments = ProgressSegments(total: total, current: current)
        return "\(segments.current) of \(segments.total)"
    }

    // MARK: StepList, CheckinQueue

    /// StepList.jsx: how a step reads, "Step 1, done: What kind",
    /// "Step 2: Details". `number` counts from 1.
    public static func stepReading(number: Int, done: Bool, title: String) -> String {
        stepPrefix(number: number, done: done) + title
    }

    /// The words before a step's title: "Step 1, done: ", "Step 2: ".
    public static func stepPrefix(number: Int, done: Bool) -> String {
        "Step \(number)\(done ? ", done" : ""): "
    }

    /// A done step that goes back to itself: "What kind: An amount. Change
    /// it" (the value left out when there is none).
    public static func stepAccessibilityName(
        title: String, value: String?, changeLabel: String = DesignStrings.changeIt
    ) -> String {
        var name = title
        if let value, !value.isEmpty { name += ": \(value)" }
        return "\(name). \(changeLabel)"
    }

    /// CheckinQueue.jsx: a done card that can be reopened, "Water, 8 of 8.
    /// Change it". `reading` falls back to `doneLabel` ("Done").
    public static func queueDoneLabel(
        name: String, reading: String?, selectLabel: String? = nil, doneLabel: String = DesignStrings.done
    ) -> String {
        "\(name), \(reading ?? doneLabel). \(selectLabel ?? DesignStrings.changeIt)"
    }

    /// A done card that cannot be reopened: "Water 8 of 8, done", and
    /// "Water, done" when it has no reading of its own (the web's row reads
    /// "Water Done, done" there, which says it twice).
    public static func queueDoneText(name: String, reading: String?) -> String {
        guard let reading else { return "\(name), done" }
        return "\(name) \(reading), done"
    }

    // MARK: RatingInput, Standings

    /// RatingInput.jsx: an answer's name, "4, Good".
    public static func ratingAnswerName(value: Int, word: String) -> String {
        "\(value), \(word)"
    }

    /// Standings.jsx: a row as one element, "Rank 3, You, 47.6 km" (the
    /// hidden "Rank " before the rank, the unit after the value).
    public static func standingsRowText(rank: Int, name: String, value: String, unit: String? = nil) -> String {
        var text = "\(DesignStrings.rank)\(rank), \(name), \(value)"
        if let unit, !unit.isEmpty { text += " \(unit)" }
        return text
    }

    // MARK: AmountInput, CountInput, Stepper

    /// The adjustable figure's value for a reader: "5.9 km", or the figure
    /// alone with no unit.
    public static func amountValueText(_ shown: String, unit: String?) -> String {
        shown + unitSuffix(unit)
    }

    /// A nudge's default name in AmountInput and Stepper: "0.1 km less",
    /// "1 km more", "1 less" with no unit. `stepText` is the step as the
    /// figure prints (`StepValue.text(step, step: step)`).
    public static func nudgeName(stepText: String, unit: String?, more: Bool) -> String {
        "\(stepText)\(unitSuffix(unit)) \(more ? "more" : "less")"
    }

    /// The default Log label: "Log 5.9 km", "Log 6 glasses", "Log 5.9".
    public static func logLabel(_ shown: String, unit: String?) -> String {
        "\(DesignStrings.log) \(shown)\(unitSuffix(unit))"
    }

    /// CountInput's line under the figure: the unit and the target, "glasses
    /// of 8"; either may be missing.
    public static func countUnitLine(unit: String?, target: String?) -> String {
        [unit, target].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " ")
    }

    private static func unitSuffix(_ unit: String?) -> String {
        guard let unit, !unit.isEmpty else { return "" }
        return " \(unit)"
    }

    // MARK: MonthGrid

    /// MonthGrid.jsx#ORD: "1st", "2nd", "3rd", "4th", with "11th", "12th"
    /// and "13th".
    public static func ordinal(_ n: Int) -> String {
        if (11...13).contains(n % 100) { return "\(n)th" }
        switch n % 10 {
        case 1: return "\(n)st"
        case 2: return "\(n)nd"
        case 3: return "\(n)rd"
        default: return "\(n)th"
        }
    }

    /// MonthGrid's text alternative: "October: entries on the 2nd, 4th, 7th.
    /// Today is the 18th", or "October: no entries yet". The month's name
    /// leads only when given; the days are each said once, in order; today
    /// follows only when it is in the month (nil is a month wholly past, 0
    /// one wholly ahead).
    public static func monthGridText(monthName: String?, done: some Sequence<Int>, today: Int?) -> String {
        var text = ""
        if let monthName, !monthName.isEmpty { text += "\(monthName): " }
        let days = Set(done).sorted()
        text += days.isEmpty ? "no entries yet" : "entries on the " + days.map(ordinal).joined(separator: ", ")
        if let today, today != 0 { text += ". Today is the \(ordinal(today))" }
        return text
    }

    // MARK: Charts

    /// MiniBars' text alternative: each day and its value, "Monday 8,
    /// Tuesday nothing, Sunday not yet".
    ///
    /// A day is named from `longLabels`, else `labels`, else "Day 1". A day
    /// with no value, or one at or under 0, is "nothing"; today (`today`, or
    /// the last day) is "not yet" then, when `pending`
    /// (`MiniBarsPending.isOn`). A value is printed with `format`, by
    /// default as JS prints a number ("8", not "8.0").
    public static func barsText(
        values: [Double?], labels: [String]? = nil, longLabels: [String]? = nil, today: Int? = nil,
        pending: Bool = false, format: (Double) -> String = jsNumberString
    ) -> String {
        columnsText(values: values, labels: labels, longLabels: longLabels, today: today, pending: pending,
                    format: format, zeroIsNothing: true)
    }

    /// MiniLine's text alternative: as `barsText`, except that only a day
    /// with no value is "nothing". A 0 is a value here ("Monday 0").
    public static func lineText(
        values: [Double?], labels: [String]? = nil, longLabels: [String]? = nil, today: Int? = nil,
        pending: Bool = false, format: (Double) -> String = jsNumberString
    ) -> String {
        columnsText(values: values, labels: labels, longLabels: longLabels, today: today, pending: pending,
                    format: format, zeroIsNothing: false)
    }

    private static func columnsText(
        values: [Double?], labels: [String]?, longLabels: [String]?, today: Int?, pending: Bool,
        format: (Double) -> String, zeroIsNothing: Bool
    ) -> String {
        let today = today ?? values.count - 1
        func name(_ index: Int) -> String {
            if let longLabels, longLabels.indices.contains(index) { return longLabels[index] }
            if let labels, labels.indices.contains(index) { return labels[index] }
            return "Day \(index + 1)"
        }
        return values.enumerated().map { index, value in
            if let value, !(zeroIsNothing && value <= 0) { return "\(name(index)) \(format(value))" }
            return index == today && pending ? "\(name(index)) not yet" : "\(name(index)) nothing"
        }.joined(separator: ", ")
    }

    /// DayBoxes' text alternative: "5 of 6 days done", with ", today not
    /// yet" when a box is pending. Boxes still to come are not counted;
    /// `noun` defaults to "steps" when any box is a step to do, else "days".
    public static func dayBoxesText(days: [DayBoxState], noun: String? = nil) -> String {
        let counts = DayBoxesCounts(days: days)
        var text = "\(counts.done) of \(counts.total) \(noun ?? counts.noun) done"
        if counts.pending > 0 { text += ", today not yet" }
        return text
    }

    /// Ring's text alternative: "5 of 8 today", "5 of 8 glasses today". The
    /// numbers read as JS prints them ("5", "2.5").
    public static func ringText(value: Double, max: Double, unit: String? = nil) -> String {
        "\(jsNumberString(value)) of \(jsNumberString(max))\(unitSuffix(unit)) today"
    }

    /// Ring's centre as it is drawn, in two runs: the value, then "/" and
    /// the target ("5" and "/8").
    public static func ringCentre(value: Double, max: Double) -> (value: String, of: String) {
        (jsNumberString(value), "/" + jsNumberString(max))
    }

    /// TrendLine's text alternative: "From 72.0 to 71.4", the first and the
    /// last value that are there, or "No entries yet".
    public static func trendText(values: [Double?], format: (Double) -> String = jsNumberString) -> String {
        let present = values.compactMap { $0 }
        guard let first = present.first, let last = present.last else { return "No entries yet" }
        return "From \(format(first)) to \(format(last))"
    }

    /// A stacked HBar's text alternative: each segment's share, "Fiction
    /// 58%, Non-fiction 30%, Articles 12%" (`HBarModel.shares`).
    public static func hbarText(segments: [(label: String, value: Double)], total: Double? = nil) -> String {
        let model = HBarModel(values: segments.map(\.value), total: total)
        return zip(segments, model.shares)
            .map { "\($0.label) \(jsNumberString($1))%" }
            .joined(separator: ", ")
    }

    // MARK: Ledger

    /// Ledger.jsx#Cell: what a reader hears for one cell. A cell that draws
    /// no words says its kind's word ("Done", "Nothing", "Not yet"); a
    /// figure says itself, with ", so far" after today's partial one. The
    /// cell's own `sr` takes the word's place.
    public static func ledgerCellText(_ cell: LedgerCellContent, words: LedgerWords = .default) -> String {
        switch cell {
        case .value(let text, let sr): text + (sr ?? "")
        case .partial(let text, let sr): text + (sr ?? words.partial)
        case .done(let sr): sr ?? words.done
        case .note(let sr): sr ?? words.note
        case .nothing(let sr): sr ?? words.nothing
        case .pending(let sr): sr ?? words.pending
        case .future(let sr): sr ?? words.future
        }
    }

    /// A ledger row's name: the tracker's, with ", off your profile" after
    /// it when it is ("Mood, off your profile").
    public static func ledgerRowName(_ name: String, offProfile: Bool, words: LedgerWords = .default) -> String {
        offProfile ? name + words.offProfile : name
    }

    /// A ledger row's value as one run, since SwiftUI has no table to read
    /// across: each day's long name and its cell, then the summary under
    /// the summary column's head. "Monday 8, Tuesday 7, Today 5, so far.
    /// This week: 4 days at 8".
    ///
    /// There is a cell for every day: one the row does not have reads as
    /// nothing, as the web draws it.
    public static func ledgerRowText(
        cells: [LedgerCellContent], days: [String], summary: String?, words: LedgerWords = .default,
        summaryLabel: String = DesignStrings.thisWeek
    ) -> String {
        let said = days.enumerated().map { index, day in
            let cell = cells.indices.contains(index) ? cells[index] : .nothing()
            let text = ledgerCellText(cell, words: words)
            return text.isEmpty ? day : "\(day) \(text)"
        }.joined(separator: ", ")
        var parts = said.isEmpty ? [] : [said]
        if let summary, !summary.isEmpty { parts.append("\(summaryLabel): \(summary)") }
        return parts.joined(separator: ". ")
    }

    // MARK: Helpers

    /// JS `haystack.includes(needle)`: the same code units, in a row. UTF-8
    /// finds what UTF-16 finds in whole strings, and Swift's `contains`
    /// would compare whole characters ("é" would not hold "e" + U+0301's
    /// "e").
    private static func includes(_ haystack: String, _ needle: String) -> Bool {
        let hay = Array(haystack.utf8)
        let want = Array(needle.utf8)
        guard !want.isEmpty else { return true }
        guard hay.count >= want.count else { return false }
        for start in 0...(hay.count - want.count) where hay[start..<(start + want.count)].elementsEqual(want) {
            return true
        }
        return false
    }
}

// MARK: - Ledger words

/// The words a ledger says for what it draws without words (Ledger.jsx
/// `WORDS`; a caller may override any of them).
public struct LedgerWords: Sendable, Hashable {
    /// An empty cell.
    public var nothing: String
    /// A check.
    public var done: String
    /// A note's mark.
    public var note: String
    /// A dashed cell: still to come tonight.
    public var pending: String
    /// After today's value so far.
    public var partial: String
    /// A day still ahead this week.
    public var future: String
    /// After a tracker's name.
    public var offProfile: String

    public init(
        nothing: String = "Nothing", done: String = "Done", note: String = "A note",
        pending: String = "Still to come tonight", partial: String = ", so far", future: String = "Not yet",
        offProfile: String = ", off your profile"
    ) {
        self.nothing = nothing
        self.done = done
        self.note = note
        self.pending = pending
        self.partial = partial
        self.future = future
        self.offProfile = offProfile
    }

    public static let `default` = LedgerWords()
}

/// What one cell of the Ledger primitive holds (10 §9.9): the seven kinds
/// Ledger.jsx draws, each with the hidden words (`sr`) that replace its
/// default ones.
///
/// It is not `LedgerCell`: that name is `kept.js`'s cell in this module
/// (05, `Util/Trackers/Kept.swift`).
public enum LedgerCellContent: Sendable, Hashable {
    /// A figure on the tint ("8", "71.8", "40m"); `sr` is said after it.
    case value(String, sr: String? = nil)
    /// A check.
    case done(sr: String? = nil)
    /// A note's mark.
    case note(sr: String? = nil)
    /// An empty outline.
    case nothing(sr: String? = nil)
    /// A dashed outline: still to come tonight.
    case pending(sr: String? = nil)
    /// Today's value so far, in a dashed outline.
    case partial(String, sr: String? = nil)
    /// A day still ahead: blank.
    case future(sr: String? = nil)

    /// A cell as the web hands it over, `{ kind, text, sr }`: no kind is a
    /// value, and a kind that is none of the seven draws as nothing.
    public init(kind: String?, text: String? = nil, sr: String? = nil) {
        switch kind ?? "" {
        case "", "value": self = .value(text ?? "", sr: sr)
        case "done": self = .done(sr: sr)
        case "note": self = .note(sr: sr)
        case "pending": self = .pending(sr: sr)
        case "partial": self = .partial(text ?? "", sr: sr)
        case "future": self = .future(sr: sr)
        default: self = .nothing(sr: sr)
        }
    }
}

// MARK: - The fixed words

/// The words the primitives supply by default (10 §10). Screens pass the
/// rest. A constant is named for what it says; the comment says which
/// primitive says it. `•` in 10 §10 marks words a reader hears that are not
/// drawn.
public enum DesignStrings {
    // Swatches. Each swatch's name is `TrackerLabel.displayName`.
    /// The swatch group's default name.
    public static let colour = "Colour"

    // PickGroup, AmountInput, CountInput
    /// The picks group's name.
    public static let quickPicks = "Quick picks"
    /// CountInput's nudges.
    public static let oneLess = "One less"
    public static let oneMore = "One more"
    /// NoteInput's button, and the first word of "Log 5.9 km".
    public static let log = "Log"

    // DayPicker
    /// The legend (hidden).
    public static let day = "Day"
    public static let today = "Today"
    public static let yesterday = "Yesterday"
    public static let pickADay = "Pick a day"
    /// The date field's label.
    public static let whichDay = "Which day"

    // Field
    /// Between a label and its note.
    public static let labelNoteSeparator = " · "

    // SearchField
    public static let search = "Search"
    public static let clearSearch = "Clear search"

    // Chip
    /// An editable chip's remove button, before its text.
    public static let remove = "Remove"

    // BackLink
    /// Before the visible word, with its space.
    public static let backTo = "Back to "

    // Skeleton
    /// The loading region's default announcement.
    public static let loading = "Loading"

    // Toast
    public static let dismiss = "Dismiss"
    /// Before an error toast's message, with its space.
    public static let errorPrefix = "Error: "
    /// The toast region's name.
    public static let messages = "Messages"

    // Sheet, Inspector
    public static let close = "Close"
    public static let closePanel = "Close panel"

    // Tile
    /// After a tile's title when it is off the profile.
    public static let offYourProfileSuffix = ", off your profile"

    // Ledger
    /// The summary column's head.
    public static let thisWeek = "This week"

    // FeedCard, FeedReplies
    /// A plain more button's name.
    public static let more = "More"
    /// Before a note's tracker ("On Run").
    public static let notePrefix = "On"
    /// The items list's name.
    public static let logged = "Logged"
    public static let like = "Like"
    public static let replies = "Replies"
    /// The send button, and the reply field with nobody to name.
    public static let reply = "Reply"
    /// The line under the reply field.
    public static let repliesArePublic = "Replies are public, like the check-in."

    // Standings
    /// Your avatar's word.
    public static let you = "You"
    /// Before each rank, with its space.
    public static let rank = "Rank "

    // Progress
    /// The bar's name.
    public static let checkinProgress = "Check-in progress"

    // CheckinHero, CheckinCatchUp
    /// The queue's name.
    public static let inTheOrderItWillAsk = "In the order it will ask"
    /// Before the key's name in the iPad hint, with its space.
    public static let orPress = "or press "
    public static let oneLeftFromLastNight = "One left from last night"
    public static let answerItNow = "Answer it now"
    public static let letItGo = "Let it go"

    // CheckinCard, UndoStrip
    /// The pill.
    public static let offYourProfile = "Off your profile"
    public static let back = "Back"
    public static let addANote = "Add a note"
    public static let later = "Later"
    public static let undo = "Undo"

    // RatingInput
    /// The five answers' words, 1 to 5.
    public static let ratingWords = ["Awful", "Low", "Okay", "Good", "Great"]

    // RepeatForm
    public static let logTheSameAgain = "Log the same again"
    public static let changeItFirst = "Change it first"

    // YesNoInput
    public static let yes = "Yes"
    public static let noNotToday = "No, not today"

    // ClockFace, CheckinHero, Sidebar
    public static let start = "Start"
    public static let stop = "Stop"
    /// The category picks' name.
    public static let category = "Category"
    /// Before the clock's spoken time.
    public static let time = "Time"

    // CheckinQueue, StepList
    /// The current row's word.
    public static let now = "Now"
    /// A done row's reading when it has none.
    public static let done = "Done"
    public static let changeIt = "Change it"
    /// The step list's name.
    public static let steps = "Steps"

    // TabBar, Sidebar
    /// The four places, in order.
    public static let places = ["Home", "Trackers", "Friends", "You"]
    /// The nav's name.
    public static let main = "Main"
    public static let newTracker = "New tracker"
    /// The key hint beside New tracker.
    public static let newTrackerKey = "N"

    // FocusBar
    public static let leave = "Leave"
    public static let cancel = "Cancel"
    /// The exit's key hint.
    public static let esc = "Esc"
}
