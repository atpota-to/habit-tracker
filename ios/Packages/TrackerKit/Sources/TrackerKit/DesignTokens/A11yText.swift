// The words the design system's primitives own and compose
// (docs/ios/port/10-design-system.md §9, §10, §13): `DesignStrings` is §10's
// table, verbatim, and `A11yText` what each web primitive builds from its
// data (`src/ui/*.jsx`, `src/ui/charts/*.jsx`, `src/ui/shell/*.jsx`): text
// alternatives, names and the few drawn lines a component writes itself.
// Pure, so the views never compose a sentence. Numbers are read as JS prints
// them (`jsNumberString`) unless a caller gives its own format.
//
// `TrackerRowDetails`, a tracker row's metric lines, lives here too: 05's
// `BoardTiles.metricLines` returns it and 10's `TrackerRow` draws it (C-193).

import Foundation

// MARK: - Strings

/// The defaults the primitives supply (10 §10). A swatch's name is
/// `TrackerLabel.displayName`, the privacy note of a space
/// `SpaceCopy.notEncrypted` and the brand `AppInfo.name`.
public enum DesignStrings {
    // Choosing and typing
    public static let swatches = "Colour"
    /// The swatches' last circle, which opens every colour (web D-36).
    public static let anyColour = "Any colour"
    public static let quickPicks = "Quick picks"
    public static let oneLess = "One less"
    public static let oneMore = "One more"
    public static let dayLegend = "Day"
    public static let today = "Today"
    public static let yesterday = "Yesterday"
    public static let pickADay = "Pick a day"
    public static let whichDay = "Which day"
    public static let stars = "Stars"
    /// Between a field's label and its note ("How precise · fixed once you log").
    public static let noteSeparator = "·"
    public static let search = "Search"
    public static let clearSearch = "Clear search"
    public static let remove = "Remove"

    // Structure and feedback
    public static let loading = "Loading"
    public static let dismiss = "Dismiss"
    /// Before an error toast's message.
    public static let errorPrefix = "Error: "
    public static let toastRegion = "Messages"
    public static let close = "Close"
    public static let closePanel = "Close panel"
    public static let more = "More"

    // Charts and data
    public static let route = "Route"
    /// After the name of a tile or a ledger row.
    public static let offProfileSuffix = ", off your profile"
    /// The ledger's summary column.
    public static let thisWeek = "This week"
    /// Before a note's tracker ("On Run").
    public static let feedOn = "On"
    public static let feedItems = "Logged"
    public static let like = "Like"
    public static let replies = "Replies"
    public static let reply = "Reply"
    public static let repliesArePublic = "Replies are public, like the check-in."
    public static let you = "You"
    public static let rank = "Rank"

    // The check-in
    public static let checkinProgress = "Check-in progress"
    public static let heroQueue = "In the order it will ask"
    /// Before the key's own hint, on iPad with a hardware keyboard.
    public static let orPress = "or press"
    public static let spaceKey = "Space"
    public static let catchUpTitle = "One left from last night"
    public static let answerItNow = "Answer it now"
    public static let letItGo = "Let it go"
    public static let offYourProfile = "Off your profile"
    public static let back = "Back"
    public static let addANote = "Add a note"
    public static let later = "Later"
    /// The five answers of a rating, 1 to 5.
    public static let ratingWords = ["Awful", "Low", "Okay", "Good", "Great"]
    public static let logTheSameAgain = "Log the same again"
    public static let changeItFirst = "Change it first"
    public static let yes = "Yes"
    public static let noNotToday = "No, not today"
    public static let log = "Log"
    public static let start = "Start"
    public static let stop = "Stop"
    public static let category = "Category"
    /// Before a clock's spoken time.
    public static let timer = "Time"
    public static let undo = "Undo"
    public static let now = "Now"
    public static let done = "Done"
    public static let changeIt = "Change it"

    // The shell
    public static let home = "Home"
    public static let trackers = "Trackers"
    public static let friends = "Friends"
    public static let places = "Main"
    public static let newTracker = "New tracker"
    public static let leave = "Leave"
    public static let cancel = "Cancel"
    public static let escapeKey = "Esc"
    public static let steps = "Steps"
}

// MARK: - A tracker row's metric lines

/// The lines under a tracker's row, one a metric, and how many more there
/// are (`TrackerRow.jsx`'s `details`; `boardTiles.js#metricLines`).
public struct TrackerRowDetails: Sendable, Hashable {
    public struct Line: Sendable, Hashable, Identifiable {
        /// The metric's key.
        public var id: String
        /// "Longest day".
        public var label: String
        /// "12.1 km".
        public var text: String
        /// "at least 10 km".
        public var target: String?

        public init(id: String, label: String, text: String, target: String? = nil) {
            self.id = id
            self.label = label
            self.text = text
            self.target = target
        }
    }

    public var lines: [Line]
    /// "and 2 more"; drawn and read only after lines.
    public var more: String?

    public init(lines: [Line], more: String? = nil) {
        self.lines = lines
        self.more = more
    }
}

// MARK: - The ledger's words

/// What a ledger's cells and names say where they draw no words
/// (`Ledger.jsx#WORDS`). A cell's own words override them.
public struct LedgerWords: Sendable, Hashable {
    public var nothing: String
    public var done: String
    public var note: String
    public var pending: String
    /// After today's value so far.
    public var partial: String
    public var future: String
    /// After a tracker's name.
    public var offProfile: String

    public init(nothing: String = "Nothing", done: String = "Done", note: String = "A note",
                pending: String = "Still to come tonight", partial: String = ", so far",
                future: String = "Not yet", offProfile: String = DesignStrings.offProfileSuffix) {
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

// MARK: - Composed text

public enum A11yText {
    // MARK: People

    /// `Avatar.jsx#initialsOf`: one leading "@" dropped, then the first
    /// letters of the first and the last word, or the first two of a single
    /// word, uppercased; "" for nothing. A letter is a whole character, where
    /// the web takes a code point (10 §9.5: intended).
    public static func initials(of name: String?) -> String {
        var rest = name ?? ""
        if rest.unicodeScalars.first == "@" { rest.unicodeScalars.removeFirst() }
        let words = JSText.collapseWS(JSText.trim(rest)).split(separator: " ")
        guard let first = words.first?.first else { return "" }
        let second = words.count > 1 ? words[words.count - 1].first : words[0].dropFirst().first
        return (String(first) + (second.map { String($0) } ?? "")).uppercased()
    }

    // MARK: Time

    /// `ClockFace.jsx#formatElapsed`: "0:42", "12:05", "1:06:12".
    public static func formatElapsed(seconds: Double?) -> String {
        let t = wholeSeconds(seconds)
        let h = t / 3600
        let m = t % 3600 / 60
        let s = two(t % 60)
        return h > 0 ? "\(h):\(two(m)):\(s)" : "\(m):\(s)"
    }

    /// The same, spoken: "1 hour 6 minutes 12 seconds", nothing said for a
    /// part of 0; "0 seconds".
    public static func spokenDuration(seconds: Double?) -> String {
        let t = wholeSeconds(seconds)
        let parts = [(t / 3600, "hour"), (t % 3600 / 60, "minute"), (t % 60, "second")]
            .filter { $0.0 > 0 }
            .map { "\($0.0) \($0.1)\($0.0 == 1 ? "" : "s")" }
        return parts.isEmpty ? "0 seconds" : parts.joined(separator: " ")
    }

    /// A clock's name: "Reading, 1 hour 6 minutes".
    public static func timerText(label: String = DesignStrings.timer, seconds: Double?) -> String {
        "\(label), \(spokenDuration(seconds: seconds))"
    }

    private static func wholeSeconds(_ seconds: Double?) -> Int {
        guard let seconds, seconds > 0, seconds.isFinite else { return 0 }
        return Int(exactly: seconds.rounded(.down)) ?? 0
    }

    private static func two(_ n: Int) -> String {
        n < 10 ? "0\(n)" : "\(n)"
    }

    // MARK: Fields

    /// `TextArea.jsx#CharCount`: "1 character left", "40 characters left".
    /// `length` is in UTF-16 units, as `maxLength` counts.
    public static func charCountText(length: Int, max limit: Int) -> String {
        let left = max(0, limit - length)
        return left == 1 ? "1 character left" : "\(left) characters left"
    }

    /// Whether the count is drawn: always when asked, else in the last fifth;
    /// never without a cap.
    public static func countShows(length: Int, max limit: Int?, always: Bool = false) -> Bool {
        guard let limit, limit != 0 else { return false }
        return always || limit - length <= Int((Double(limit) * 0.2).rounded(.up))
    }

    /// A figure with its unit: "5.9 km", "6".
    public static func amountText(value: String, unit: String?) -> String {
        guard let unit, !unit.isEmpty else { return value }
        return "\(value) \(unit)"
    }

    /// "Log 5.9 km", "Log 6 glasses".
    public static func logLabel(value: String, unit: String?) -> String {
        "\(DesignStrings.log) \(amountText(value: value, unit: unit))"
    }

    /// "0.1 km less"; `step` is `StepValue.stepText`'s.
    public static func lessLabel(step: String, unit: String?) -> String {
        "\(amountText(value: step, unit: unit)) less"
    }

    /// "0.1 km more".
    public static func moreLabel(step: String, unit: String?) -> String {
        "\(amountText(value: step, unit: unit)) more"
    }

    /// An editable chip's remove button: "Remove 5 km".
    public static func removeLabel(_ text: String?) -> String {
        guard let text, !text.isEmpty else { return DesignStrings.remove }
        return "\(DesignStrings.remove) \(text)"
    }

    /// A rating's answer: "4, Good".
    public static func ratingAnswerLabel(value: Int, word: String) -> String {
        "\(value), \(word)"
    }

    /// `StarRating.jsx#starText`: "3½ stars", "½ star", "No stars" for
    /// nothing or anything outside 0 to 10.
    public static func starText(_ v: Double?) -> String {
        let words = Library.starWords(v.map { .double($0) })
        return words.isEmpty ? "No stars" : words
    }

    public static func starText(_ v: Int?) -> String {
        starText(v.map(Double.init))
    }

    // MARK: Structure

    /// `Section.jsx#Action`: the action's name says which section it opens
    /// ("See all, Groups and challenges") unless its words already do.
    public static func sectionActionName(label: String, title: String?) -> String {
        guard let title, !title.isEmpty,
              GoalText.jsLowerCase(label).range(of: GoalText.jsLowerCase(title), options: .literal) == nil
        else { return label }
        return "\(label), \(title)"
    }

    /// "Back to Friends".
    public static func backLabel(to place: String) -> String {
        "Back to \(place)"
    }

    /// The way in on a public page opened cold: "What is Ethogram?".
    public static func whatIsLabel(appName: String = AppInfo.name) -> String {
        "What is \(appName)?"
    }

    /// `Empty.jsx`'s announcement: the title and the line under it.
    public static func emptyAnnouncement(title: String?, message: String?) -> String {
        [title, message].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ". ")
    }

    // MARK: The shell

    /// A count on a place: "3", "99+".
    public static func badgeText(_ n: Int) -> String {
        n > 99 ? "99+" : "\(n)"
    }

    /// Its words: "3 new"; "" with nothing to say. They follow the place's
    /// name after ", ".
    public static func badgeWords(_ n: Int) -> String {
        n > 0 ? "\(n) new" : ""
    }

    /// The sidebar's check-in button: "6 to go, Start Evening check-in".
    public static func sidebarCheckinLabel(text: String, startLabel: String = DesignStrings.start, name: String) -> String {
        "\(text), \(startLabel) \(name)"
    }

    /// A step's place, read before its title: "Step 1, done: ", "Step 2: ".
    public static func stepPrefix(number: Int, done: Bool) -> String {
        "Step \(number)\(done ? ", done" : ""): "
    }

    /// A done step that goes back: "What kind: An amount. Change it".
    public static func stepAccessibilityName(title: String, value: String?, changeLabel: String = DesignStrings.changeIt) -> String {
        let chosen = value.flatMap { $0.isEmpty ? nil : ": \($0)" } ?? ""
        return "\(title)\(chosen). \(changeLabel)"
    }

    // MARK: Friends and levels

    /// The like button: "Like, 3 likes"; "Like" while the count isn't known.
    public static func likeLabel(count: Int?) -> String {
        guard let words = feedFigureText(count: count, one: "like", many: "likes") else { return DesignStrings.like }
        return "\(DesignStrings.like), \(words)"
    }

    /// The replies button: "Replies, 1".
    public static func repliesLabel(count: Int?) -> String {
        guard let count else { return DesignStrings.replies }
        return "\(DesignStrings.replies), \(count)"
    }

    /// `FeedCard.jsx#Figure`: a count only read ("4 likes"); nil draws nothing.
    public static func feedFigureText(count: Int?, one: String, many: String) -> String? {
        guard let count else { return nil }
        return "\(count) \(count == 1 ? one : many)"
    }

    /// The reply field's prompt and name: "Reply to Mira".
    public static func replyLabel(to name: String?) -> String {
        guard let name, !name.isEmpty else { return DesignStrings.reply }
        return "\(DesignStrings.reply) to \(name)"
    }

    /// A standing read in one run: "Rank 3, You, 47.6 km"; one whose figure
    /// couldn't be read is its rank and name.
    public static func standingText(rank: Int, name: String, value: String, unit: String? = nil) -> String {
        let who = "\(DesignStrings.rank) \(rank), \(name)"
        return value.isEmpty ? who : "\(who), \(amountText(value: value, unit: unit))"
    }

    /// The card's figure: "Level 9".
    public static func levelText(_ level: Int) -> String {
        "Level \(level)"
    }

    /// `LevelCard.jsx`'s "340 XP to 10", in the locale's digits.
    public static func levelProgressText(level: Int, xpToNext: Int, nextLevel: Int? = nil, locale: Locale) -> String {
        "\(JSFormat.formatNum(Double(xpToNext), locale: locale)) XP to \(nextLevel ?? level + 1)"
    }

    /// The card's words in the order it shows them: "Level 9, Committed.
    /// 340 XP to 10.".
    public static func levelSummary(level: Int, title: String?, xpToNext: Int?, nextLevel: Int? = nil, locale: Locale) -> String {
        let rank = title.flatMap { $0.isEmpty ? nil : ", \($0)" } ?? ""
        let next = xpToNext.map {
            " \(levelProgressText(level: level, xpToNext: $0, nextLevel: nextLevel, locale: locale))."
        } ?? ""
        return "\(levelText(level))\(rank).\(next)"
    }

    /// The card's name when it opens something: its words, then its note.
    public static func levelLinkName(summary: String, note: String?) -> String {
        guard let note, !note.isEmpty else { return summary }
        return "\(summary) \(note)."
    }

    // MARK: The check-in

    /// What the next check-in on Home is doing (`CheckinHero.jsx`). The home
    /// model's `anytime` never reaches the hero; the web would read it as `due`.
    public enum HeroState: String, Sendable, CaseIterable {
        case due, upcoming, waiting, partial, catchup
    }

    /// The hero's big line. A caller's own `headline` replaces it.
    public static func heroHeadline(state: HeroState, remaining: Int = 0, done: Int = 0, total: Int = 0,
                                    nextTime: String? = nil) -> String {
        switch state {
        case .due: "\(remaining) to go"
        case .upcoming: nextTime.flatMap { $0.isEmpty ? nil : "Next at \($0)" } ?? "Nothing due"
        case .waiting: remaining > 1 ? "\(remaining) are waiting" : "One is waiting"
        case .partial: "\(done) of \(total) today"
        case .catchup: remaining > 1 ? "\(remaining) left from last night" : DesignStrings.catchUpTitle
        }
    }

    /// Start's word.
    public static func heroStartLabel(state: HeroState) -> String {
        switch state {
        case .due, .partial: DesignStrings.start
        case .upcoming: "Start now"
        case .waiting: "Answer now"
        case .catchup: DesignStrings.answerItNow
        }
    }

    /// Where a check-in is: "Question 3 of 6". A flow passes `noun` "Step".
    public static func progressValueText(current: Int, total: Int, noun: String = "Question") -> String {
        "\(noun) \(progressCountText(current: current, total: total))"
    }

    /// The printed count: "3 of 6".
    public static func progressCountText(current: Int, total: Int) -> String {
        let segments = ProgressSegments(total: total, current: current)
        return "\(segments.current) of \(segments.total)"
    }

    /// The iPad check-in's side column: "About Mood".
    public static func aboutLabel(_ tracker: String) -> String {
        "About \(tracker)"
    }

    /// A done card in the iPad queue that reopens: "Water, 8 of 8. Change it".
    public static func queueDoneLabel(name: String, reading: String?, selectLabel: String? = nil,
                                      doneLabel: String = DesignStrings.done) -> String {
        "\(name), \(reading ?? doneLabel). \(selectLabel ?? DesignStrings.changeIt)"
    }

    /// One that doesn't: "Water 8 of 8, done"; "Water, done" with no reading,
    /// where the web says "Water Done, done".
    public static func queueDoneText(name: String, reading: String?) -> String {
        guard let reading else { return "\(name), done" }
        return "\(name) \(reading), done"
    }

    // MARK: Charts

    /// A week of values, a day at a time: "Monday 8, Tuesday nothing, Sunday
    /// not yet" (`MiniBars.jsx`, `MiniLine.jsx`). A day is named by
    /// `longLabels`, else `labels`, else "Day 1". In bars a 0 is nothing;
    /// `zeroIsValue` is for a line, where only no value is.
    public static func barsText(values: [Double?], labels: [String]? = nil, longLabels: [String]? = nil,
                                today: Int? = nil, pending: Bool = false, zeroIsValue: Bool = false,
                                format: (Double) -> String = { jsNumberString($0) }) -> String {
        let todayIndex = today ?? values.count - 1
        func name(_ i: Int) -> String {
            for names in [longLabels, labels] {
                if let names, names.indices.contains(i) { return names[i] }
            }
            return "Day \(i + 1)"
        }
        return values.enumerated().map { i, value in
            guard let v = value, !v.isNaN, zeroIsValue || v > 0 else {
                return "\(name(i)) \(i == todayIndex && pending ? "not yet" : "nothing")"
            }
            return "\(name(i)) \(format(v))"
        }.joined(separator: ", ")
    }

    /// `DayBoxes.jsx`: "5 of 6 days done, today not yet"; a project's boxes
    /// are steps.
    public static func dayBoxesText(days: [DayBoxState], noun: String? = nil) -> String {
        let counts = DayBoxesCounts(days)
        let word = noun ?? (counts.todo > 0 ? "steps" : "days")
        return "\(counts.done) of \(counts.total) \(word) done\(counts.pending > 0 ? ", today not yet" : "")"
    }

    /// `Ring.jsx`: "5 of 8 today", "5 of 8 glasses today".
    public static func ringText(value: Double, max limit: Double, unit: String? = nil, locale: Locale) -> String {
        let words = { (n: Double) in JSFormat.formatFixed(n, 6, trim: true, locale: locale) }
        return "\(words(value)) of \(amountText(value: words(limit), unit: unit)) today"
    }

    /// `TrendLine.jsx`: "From 72.0 to 71.4", "No entries yet".
    public static func trendText(values: [Double?], format: (Double) -> String = { jsNumberString($0) }) -> String {
        let known = values.compactMap { $0 }
        guard let first = known.first, let last = known.last else { return "No entries yet" }
        return "From \(format(first)) to \(format(last))"
    }

    /// `HBar.jsx`: "Fiction 58%, Non-fiction 30%".
    public static func hbarText(segments: [HBarSegment], total: Double? = nil) -> String {
        zip(segments, HBarModel(segments: segments, total: total).shares)
            .map { "\($0.title) \($1)%" }
            .joined(separator: ", ")
    }

    /// "1st", "2nd", "3rd", "11th", "22nd".
    public static func ordinal(_ n: Int) -> String {
        if (11 ... 13).contains(n % 100) { return "\(n)th" }
        return switch n % 10 {
        case 1: "\(n)st"
        case 2: "\(n)nd"
        case 3: "\(n)rd"
        default: "\(n)th"
        }
    }

    /// `MonthGrid.jsx`: "October: entries on the 2nd, 4th, 7th. Today is the
    /// 18th"; `today` is nil for a month past and 0 for one ahead.
    public static func monthGridText(monthName: String?, done: [Int], today: Int?) -> String {
        let month = monthName.flatMap { $0.isEmpty ? nil : "\($0): " } ?? ""
        let days = Set(done).sorted().map(ordinal)
        let entries = days.isEmpty ? "no entries yet" : "entries on the \(days.joined(separator: ", "))"
        let end = today.flatMap { $0 == 0 ? nil : ". Today is the \(ordinal($0))" } ?? ""
        return month + entries + end
    }

    /// The name of a `RouteLine`: the caller's words, else "Route".
    public static func routeName(_ label: String?) -> String {
        label.flatMap { $0.isEmpty ? nil : $0 } ?? DesignStrings.route
    }

    // MARK: The ledger

    /// One day of a tracker's row in the week's ledger (`Ledger.jsx`). `sr`
    /// is a cell's own words: they replace the default ones, and follow a
    /// figure.
    public enum LedgerCell: Sendable, Hashable {
        /// "8", "40m".
        case value(String, sr: String? = nil)
        case done(sr: String? = nil)
        case note(sr: String? = nil)
        case nothing(sr: String? = nil)
        /// Still to come tonight.
        case pending(sr: String? = nil)
        /// Today's value so far.
        case partial(String, sr: String? = nil)
        /// A day still ahead.
        case future(sr: String? = nil)
    }

    /// A column of the ledger: "Mon", its name to a reader "Monday", today's
    /// "Today".
    public struct LedgerDay: Sendable, Hashable {
        public var short: String
        public var long: String
        public var isToday: Bool

        public init(short: String, long: String, isToday: Bool = false) {
            self.short = short
            self.long = long
            self.isToday = isToday
        }
    }

    /// What a cell says: "8", "5, so far", "Done", "Not yet".
    public static func ledgerCellText(_ cell: LedgerCell, words: LedgerWords = .default) -> String {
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

    /// A row's value: each day's cell and the summary ("Monday 8, Tuesday 7,
    /// Today 5, so far. This week: 4 days at 8"). A day with no cell is
    /// nothing.
    public static func ledgerRowText(cells: [LedgerCell], days: [LedgerDay], summary: String?,
                                     words: LedgerWords = .default,
                                     summaryLabel: String = DesignStrings.thisWeek) -> String {
        let week = days.enumerated().map { i, day in
            "\(day.long) \(ledgerCellText(cells.indices.contains(i) ? cells[i] : .nothing(), words: words))"
        }.joined(separator: ", ")
        let total = summary.flatMap { $0.isEmpty ? nil : "\(summaryLabel): \($0)" }
        return [week, total ?? ""].filter { !$0.isEmpty }.joined(separator: ". ")
    }

    /// The name of a ledger row or a tile: "Mood, off your profile".
    public static func offProfileName(_ name: String, offProfile: Bool, words: String = DesignStrings.offProfileSuffix) -> String {
        offProfile ? name + words : name
    }

    // MARK: Tracker rows

    /// A metric line as it is drawn: "Longest day 12.1 km · at least 10 km".
    public static func detailLineText(_ line: TrackerRowDetails.Line) -> String {
        "\(line.label) \(line.text)" + (target(of: line).map { " \u{B7} \($0)" } ?? "")
    }

    /// A tracker row read in one run: its name, its subtitle, then each
    /// metric line and how many more ("Run, 14.1 of 20 km this week, This
    /// month 47.6 km").
    public static func trackerRowSpokenName(name: String, subtitle: String?, details: TrackerRowDetails?) -> String {
        var parts = [name]
        if let subtitle, !subtitle.isEmpty { parts.append(subtitle) }
        if let details, !details.lines.isEmpty {
            for line in details.lines {
                parts.append("\(line.label) \(line.text)")
                if let target = target(of: line) { parts.append(target) }
            }
            if let more = details.more, !more.isEmpty { parts.append(more) }
        }
        return parts.joined(separator: ", ")
    }

    private static func target(of line: TrackerRowDetails.Line) -> String? {
        line.target.flatMap { $0.isEmpty ? nil : $0 }
    }
}
