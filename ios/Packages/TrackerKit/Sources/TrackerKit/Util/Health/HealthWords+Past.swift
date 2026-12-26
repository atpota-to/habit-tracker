// What the link sheet's "How far back?" says, and the list of past workouts
// (docs/ios/port/26-health-history.md §1). A tracker's section says the rest,
// in `HealthWords.section` and `actionLabel`.

import Foundation

extension HealthWords {
    // MARK: The step (§1.2)

    public static let pastTitle = "How far back?"
    /// Over the date row.
    public static let pastFirstDay = "First day"
    /// The error toast.
    public static let pastNoAnswer = "Apple Health didn’t answer. Try again."

    /// Over the cards: "Steps from Apple Health", "Runs from Apple Health".
    public static func pastLegend(_ p: HealthPreset) -> String {
        "\(p.sport == nil ? title(p) : capitalized(plural(p))) from \(name)"
    }

    /// `description` is "" for none.
    public static func pastCard(_ card: HealthPastCard, _ p: HealthPreset, _ c: Context) -> HealthCardWords {
        let from = "From \(day(card.firstDay, c))"
        return switch card.range {
        case .now: HealthCardWords(title: from, description: "")
        // A workout tracker linked before today starts with its window.
        case .start: HealthCardWords(title: p.sport == nil || card.firstDay == c.today ? "From today" : from, description: "")
        case .year: HealthCardWords(title: "The last 12 months", description: from)
        case .all: HealthCardWords(title: "Everything \(name) shares", description: from)
        case .day: HealthCardWords(title: "From a day you pick", description: "")
        }
    }

    /// A limited window, then what goes and what stays (§1.2 parts 3 and 4).
    public static func pastNotes(_ step: HealthPastStep, _ p: HealthPreset, tracker: String, _ c: Context) -> [String] {
        let leaving = step.leaving(today: step.today, cal: step.cal), staying = step.staying(today: step.today, cal: step.cal)
        return [
            step.limitedFrom.map { limited(p, from: $0, c) },
            leaving == 0 ? nil : "\(pastCount(leaving, p, earlier: true)) \(leaving == 1 ? "leaves" : "leave") \(named(tracker)) on \(device(c.device)). \(name) keeps \(them(leaving)).",
            staying == 0 ? nil : "The \(pastCount(staying, p)) already copied into \(named(tracker)) \(staying == 1 ? "stays" : "stay") there.",
        ].compactMap { $0 }
    }

    /// - Parameter count: how many workouts; 0 for days and sessions.
    public static func pastBox(from: String, count: Int, _ p: HealthPreset, _ c: Context) -> HealthCardWords {
        let stay = count == 1 ? "it stays" : "they stay"
        return HealthCardWords(
            title: "Also copy the \(p.sport == nil ? "earlier \(pastPlural(p))" : pastCount(count, p))",
            description: "From \(day(from, c)). Left off, \(stay) on \(device(c.device)). \(whileOpen("copied", count))")
    }

    /// - Parameter box: the box's number while it is on, else 0.
    public static func pastPrimary(_ step: HealthPastStep, box: Int, _ p: HealthPreset, _ c: Context) -> String {
        let added = step.added(today: step.today, cal: step.cal).count
        if p.sport != nil {
            if box > 0 { return "\(added > 0 ? "Bring in and copy" : "Copy") \(pastCount(box, p))" }
            if added > 0 { return "Bring in \(pastCount(added, p))" }
        }
        return step.was == nil ? next : "Save"
    }

    // MARK: The list (§1.3)

    /// The list's legend, and announced; for 0, that there are none (§1.3).
    public static func pastFound(_ n: Int, _ p: HealthPreset) -> String {
        n == 0 ? "\(name) shares no \(pastPlural(p)) from those days." : "\(pastCount(n, p)) found"
    }

    /// Announced.
    public static func pastTicked(_ n: Int, _ p: HealthPreset) -> String {
        n == 0 ? "None ticked" : "\(pastCount(n, p)) ticked"
    }

    /// - Parameter areTicked: all of the listed ones are.
    public static func pastTickAll(_ areTicked: Bool) -> String { areTicked ? "Untick all" : "Tick all" }

    /// Why one can't be ticked; nil when it can.
    public static func pastRow(_ standing: HealthPastWorkout.Standing) -> String? {
        switch standing {
        case .offered: nil
        case .here: "Already here."
        case .elsewhere(let tracker): JSText.trim(tracker).isEmpty ? "Already in another tracker." : "Already in \(named(tracker))."
        case .deletedHere: "You deleted it here."
        }
    }

    /// The list couldn't be read.
    public static func pastUnread(_ p: HealthPreset) -> String { "Couldn’t read your \(pastPlural(p)) from \(name)." }

    // MARK: A later change (§1.4)

    /// The one line where nothing is shared from before the start (§1.4).
    public static func pastNothing(_ step: HealthPastStep, _ p: HealthPreset, _ c: Context) -> String {
        let start = p.sport == nil || step.start == c.today ? "today" : day(step.start, c)
        return "\(name) shares no \(plural(p)) from before \(start) with this app."
    }

    /// `HealthSectionAction.stopPast`'s toast.
    public static func pastStopped(_ p: HealthPreset?) -> String {
        "Earlier \(pastPlural(p)) are no longer copied in. Those already copied stay."
    }

    /// While some of the past is still to come (§1.4's table, the first that
    /// applies); nil once all of it is here.
    static func pastLeft(_ past: HealthPastStanding, _ p: HealthPreset, _ c: Context) -> String? {
        if past.isReading { return "Earlier \(pastPlural(p)) are still being read. They’re read while the app is open." }
        guard past.left > 0 else { return nil }
        let left = "\(pastCount(past.left, p, earlier: true)) left"
        if past.isBringingIn { return "\(left) to bring in. \(whileOpen("read", past.left))" }
        guard past.isCopying else { return nil }
        guard let until = past.resumesAt else { return "\(left) to copy in. \(whileOpen("copied", past.left))" }
        return "\(left) to copy in. Your host limits how much can be saved at a time. It goes on \(at(until, c)) if \(AppInfo.name) is still open."
    }

    /// "at about 15:40", with its day when that isn't today, as
    /// `AccountDeletionWords.limit` puts it.
    private static func at(_ until: Date, _ c: Context) -> String {
        let cal = c.dates.cal, day = cal.dayKey(until), clock = "at about \(c.dates.string(until, .hourMinute))"
        if c.today.isEmpty || !Analytics.precedes(c.today, day) { return clock }
        if day == CheckinModel(cal: cal).addDays(c.today, 1) { return "tomorrow \(clock)" }
        return "on \(c.dates.string(until, .weekdayLong)) \(clock)"
    }

    // MARK: The outcome (§1.5)

    /// `HealthSectionAction.stopPast`'s toast.
    public static func pastStopped(_ p: HealthPreset?) -> String {
        "Earlier \(pastPlural(p)) are no longer copied in. Those already copied stay."
    }

    /// The outcome's row (§1.5).
    /// - Parameter past: the step, when its box was ticked.
    public static func copyingRow(_ p: HealthPreset, past: HealthPastStep?, _ c: Context) -> HealthRowWords {
        guard let past, past.copyPast else { return copyingRow(p) }
        guard p.sport != nil else { return HealthRowWords(figuresTitle(p), "Copied in from \(day(past.firstDay, c))") }
        let copied = past.added(today: past.today, cal: past.cal).count
        return HealthRowWords(figuresTitle(p), "\(copyingRow(p).value), and \(pastCount(copied, p, earlier: true))")
    }

    // MARK: Parts

    /// "days", "sessions" or "runs", after "earlier"; "days" where the type
    /// isn't given.
    static func pastPlural(_ p: HealthPreset?) -> String {
        guard let p else { return "days" }
        return p.sport != nil ? plural(p) : p.isEvent ? "sessions" : "days"
    }

    /// "214 runs", "1 session"; "12 earlier days".
    static func pastCount(_ n: Int, _ p: HealthPreset, earlier: Bool = false) -> String {
        let one = p.sport != nil ? noun(p) : p.isEvent ? "session" : "day", word = earlier ? "earlier " : ""
        return count(n, word + one, word + pastPlural(p))
    }

    private static func them(_ n: Int) -> String { n == 1 ? "it" : "them" }

    /// "They’re copied while the app is open."
    static func whileOpen(_ done: String, _ n: Int) -> String { "\(n == 1 ? "It’s" : "They’re") \(done) while the app is open." }
}
