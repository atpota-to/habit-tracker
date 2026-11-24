import Foundation

// utils/timeTracking.js (04 §1.14, §2.16.2): what a time tracker's page,
// its foot and the running clock's strip read. The week by category with
// the running session counted as it runs; today's sessions as rows; a
// double stop (one clock stopped on two devices) as a choice of stops; and
// the category editor's rules, at the store's limits (64 categories of 40
// graphemes and 80 UTF-8 bytes each: `DraftLimits`, utils/trackerDraft.js).
//
// Copy follows the web's spec §7: durations `1h 06m`
// (`DurationText.formatDurationPadded`), 24-hour times through
// `Dates.hhmm`.
//
// Strings are compared as JS compares them, by code unit
// (`JSText.utf8Equal`): "é" and "e" + U+0301 are two categories. Where the
// JS reads a record's value that is not the kind it expects, the reading is
// narrower here, as `Analytics` reads it: a `choice`, `note`, `startedAt`
// or `endedAt` that is no string is none, and a tracker's `categories`
// keeps its strings (a `categories` that is no list is none). A tracker's
// `name` is any truthy value, as its text (`String(x)`).

/// One category's time this week (`weekByCategory`).
public struct CategoryWeek: Sendable, Hashable {
    /// The category, or `No category` for the sessions with none.
    public var label: String
    public var seconds: Double
    /// `1h 24m`.
    public var display: String

    public init(label: String, seconds: Double, display: String) {
        self.label = label
        self.seconds = seconds
        self.display = display
    }
}

/// One of today's sessions as a row (`todaySessions`).
public struct TimeSessionRow: Sendable, Hashable {
    /// The rkey, else `<startedAt>-<index>` (`null-0` with no start).
    public var id: String
    public var rkey: String
    public var entry: EntryRef
    public var seconds: Double
    /// `17:30 to 18:07`, the start alone, or `A session`.
    public var title: String
    /// The category and the note, joined by ` · `; nil with neither.
    public var subtitle: String?
    /// `37m`.
    public var value: String
    /// What a menu button on the row is named by: `the 17:30 session`.
    public var label: String

    public init(id: String, rkey: String, entry: EntryRef, seconds: Double, title: String, subtitle: String?, value: String,
                label: String) {
        self.id = id
        self.rkey = rkey
        self.entry = entry
        self.seconds = seconds
        self.title = title
        self.subtitle = subtitle
        self.value = value
        self.label = label
    }
}

/// The running clock as the strip and a tracker's page read it
/// (`clockModel`).
public struct ClockModel: Sendable, Hashable {
    /// The clock's tracker's URI.
    public var uri: String
    /// The tracker's name, or `A tracker` when it is not loaded or has none.
    public var name: String
    public var category: String?
    /// The tracker's categories, `[]` when it is not loaded.
    public var categories: [String]
    /// Whole seconds since the clock started.
    public var seconds: Int
    /// `19:14`: when it started, `""` for a start that is no date.
    public var since: String
    /// Whether it runs on the tracker of the page asking.
    public var mine: Bool
    /// Whether its tracker is among those handed in.
    public var known: Bool

    public init(uri: String, name: String, category: String?, categories: [String], seconds: Int, since: String, mine: Bool,
                known: Bool) {
        self.uri = uri
        self.name = name
        self.category = category
        self.categories = categories
        self.seconds = seconds
        self.since = since
        self.mine = mine
        self.known = known
    }
}

/// One choice of a clock's category (`categoryChoices`): `value` `""` is no
/// category.
public struct CategoryChoice: Sendable, Hashable {
    public var value: String
    public var label: String

    public init(value: String, label: String) {
        self.value = value
        self.label = label
    }
}

/// One stop of a double stop: `Stopped at 20:30`, `1h 06m`.
public struct ConflictOption: Sendable, Hashable {
    /// The session's rkey.
    public var value: String
    public var title: String
    public var description: String

    public init(value: String, title: String, description: String) {
        self.value = value
        self.title = title
        self.description = description
    }
}

/// A double stop as a choice (`conflictChoice`).
public struct ConflictChoice: Sendable, Hashable {
    /// `<trackerUri>::<startedAt>`.
    public var id: String
    /// `19:05`, or `the same time` for a start that is no date.
    public var startText: String
    public var text: String
    /// One per stop, in the conflict's order.
    public var options: [ConflictOption]

    public init(id: String, startText: String, text: String, options: [ConflictOption]) {
        self.id = id
        self.startText = startText
        self.text = text
        self.options = options
    }

    /// `dropFor(keep)`: the rkeys of the other stops, the sessions to
    /// delete when `keep` is the one kept.
    public func dropFor(_ keep: String) -> [String] {
        options.filter { !JSText.utf8Equal($0.value, keep) }.map(\.value)
    }
}

/// `removeCategory`'s answer: the list without the row, and what Undo puts
/// back (`removed` nil and `index` -1 when `i` was no row).
public struct RemovedCategory: Sendable, Hashable {
    public var list: [String]
    public var removed: String?
    public var index: Int

    public init(list: [String], removed: String?, index: Int) {
        self.list = list
        self.removed = removed
        self.index = index
    }
}

/// utils/timeTracking.js in one time zone.
public struct TimeTracking: Sendable {
    public let cal: JSCalendar
    public let dates: Dates
    private let analytics: Analytics

    /// `NO_CATEGORY`: what the strip and the foot call a session without a
    /// category.
    public static let noCategory = "No category"
    /// `MAX_CATEGORIES`, re-exported from the draft's limits.
    public static let maxCategories = DraftLimits.maxCategories
    /// `CATEGORY_MAX_CHARS`, re-exported from the draft's limits (a category
    /// is also held to `DraftLimits.categoryMaxBytes` UTF-8 bytes).
    public static let categoryMaxChars = DraftLimits.categoryMaxChars

    public init(cal: JSCalendar, locale: Locale) {
        self.cal = cal
        self.dates = Dates(cal: cal, locale: locale)
        self.analytics = Analytics(cal: cal, locale: locale)
    }

    // MARK: - The week

    /// `weekEntries(entries, now)`: the entries of the Monday week `now` is
    /// in, by their `date` (an entry carries its local day). A date is
    /// compared as JS compares it (`jsOrder`); one that is missing or no
    /// day is out.
    public func weekEntries(_ e: [EntryRef], now: Date) -> [EntryRef] {
        let (from, to) = weekKeys(now)
        return e.filter { inWeek($0.value["date"], from, to) }
    }

    /// `weekByCategory(entries, now, { running, trackerUri })`: this week by
    /// category, most first, the sessions with no category under
    /// `No category`, and none of 0 seconds or less.
    ///
    /// A clock running on `trackerUri` counts its elapsed time (to `now`) in
    /// its category, when it started this week: its session will belong to
    /// the day it started.
    public func weekByCategory(_ e: [EntryRef], now: Date, running: RunningClock? = nil, trackerUri: String? = nil) -> [CategoryWeek] {
        var list = weekEntries(e, now: now)
        if let running, let trackerUri, !trackerUri.isEmpty, JSText.utf8Equal(running.trackerUri, trackerUri),
           let started = JSDate.parse(running.startedAt, cal: cal) {
            let secs = Clocks.elapsedSeconds(running.startedAt, now: now, cal: cal)
            let day = cal.dayKey(started)
            let (from, to) = weekKeys(now)
            if secs > 0, inWeek(.string(day), from, to) {
                var value: JSONObject = ["date": .string(day), "value": .int(secs)]
                if let category = running.category, !category.isEmpty { value["choice"] = .string(category) }
                list.append(RepoRecord(uri: "", rkey: "", collection: TrackerCollection.entry.nsid, value: value))
            }
        }
        return analytics.durationByCategory(list, now: now)
            .filter { $0.seconds > 0 }
            .map { CategoryWeek(label: $0.label ?? Self.noCategory, seconds: $0.seconds,
                                display: DurationText.formatDurationPadded($0.seconds)) }
    }

    /// The first and last day keys of `now`'s Monday week.
    private func weekKeys(_ now: Date) -> (from: String, to: String) {
        let cols = dates.weekWindow(anchor: now, now: now).cols
        return (cols[0].key, cols[cols.count - 1].key)
    }

    /// `e?.value?.date >= from && e?.value?.date <= to`.
    private func inWeek(_ date: JSONValue?, _ from: String, _ to: String) -> Bool {
        guard let date else { return false }
        return jsOrder(date, .string(from)).atLeast && jsOrder(date, .string(to)).atMost
    }

    // MARK: - Sessions

    /// `todaySessions(entries, now)`: `now`'s day's sessions as rows, in the
    /// order they started.
    public func todaySessions(_ e: [EntryRef], now: Date) -> [TimeSessionRow] {
        analytics.sessionsForDay(e, dates.dayKey(now)).enumerated().map { i, x in
            let from = dates.hhmm(x.startedAt)
            let to = dates.hhmm(x.endedAt)
            let title = !from.isEmpty && !to.isEmpty ? "\(from) to \(to)" : (from.isEmpty ? "A session" : from)
            let parts = [x.category, x.note].compactMap { $0 }.filter { !$0.isEmpty }
            return TimeSessionRow(
                id: x.rkey.isEmpty ? "\(x.startedAt ?? "null")-\(i)" : x.rkey,
                rkey: x.rkey, entry: x.entry, seconds: x.seconds, title: title,
                subtitle: parts.isEmpty ? nil : parts.joined(separator: " · "),
                value: DurationText.formatDurationPadded(x.seconds),
                label: from.isEmpty ? "this session" : "the \(from) session")
        }
    }

    // MARK: - The running clock

    /// `clockModel(running, trackers, { trackerUri })`: the running clock,
    /// or nil when there is none (or it names no tracker). `mine` is whether
    /// it runs on `trackerUri`, the page asking; `seconds` run to `now`.
    public func clockModel(_ running: RunningClock?, trackers: [TrackerRef], trackerUri: String? = nil, now: Date) -> ClockModel? {
        guard let running, !running.trackerUri.isEmpty else { return nil }
        let t = trackers.first { JSText.utf8Equal($0.uri, running.trackerUri) }
        return ClockModel(
            uri: running.trackerUri,
            name: jsTruthyText(t?.value["name"]) ?? "A tracker",
            category: running.category.flatMap { $0.isEmpty ? nil : $0 },
            categories: t?.tracker.categories ?? [],
            seconds: Clocks.elapsedSeconds(running.startedAt, now: now, cal: cal),
            since: dates.hhmm(running.startedAt),
            mine: trackerUri.map { !$0.isEmpty && JSText.utf8Equal(running.trackerUri, $0) } ?? false,
            known: t != nil)
    }

    /// `stopWords(seconds, name)`: what a Stop says once the session is
    /// saved, `Logged 42m of Reading`, or `Logged 42m` with no name.
    public static func stopWords(_ seconds: Double, name: String?) -> String {
        let figure = "Logged \(DurationText.formatDurationPadded(seconds))"
        guard let name, !name.isEmpty else { return figure }
        return "\(figure) of \(name)"
    }

    /// `categoryChoices(categories, current)`: a clock's category choices,
    /// the tracker's own in order, a category the running session still
    /// carries (removed since) first, and `No category` (value `""`) last.
    public static func categoryChoices(_ categories: [String], current: String?) -> [CategoryChoice] {
        var list = categories
        if let current, !current.isEmpty, !list.contains(where: { JSText.utf8Equal($0, current) }) {
            list.insert(current, at: 0)
        }
        return list.map { CategoryChoice(value: $0, label: $0) } + [CategoryChoice(value: "", label: noCategory)]
    }

    /// `startCategory(categories, { picked, last })`: the category a new
    /// session starts in. The one picked (`""` is a pick of none; a pick no
    /// longer listed falls to the first); else `last` (`lastCategoryFor`,
    /// `ClockWords.lastCategoryFor`) when the tracker still has it; else its
    /// first; else none (`""`).
    public static func startCategory(_ categories: [String], picked: String? = nil, last: String? = nil) -> String {
        let listed = { (c: String) in categories.contains { JSText.utf8Equal($0, c) } }
        if let picked {
            return picked.isEmpty || listed(picked) ? picked : (categories.first ?? "")
        }
        if let last, !last.isEmpty, listed(last) { return last }
        return categories.first ?? ""
    }

    // MARK: - Double stops

    /// `segmentsFit(trackWidth, widths, { max })`: whether the choices fit
    /// one segmented row, each word on one line. `widths` are the words'
    /// widths in points; the track is `trackWidth` wide with 4 of padding
    /// and gaps of 4, its segments equal, each padding its words 12 a side
    /// (4 in a track 360 or narrower). At most `max` segments. (A SwiftUI
    /// `ViewThatFits` may decide instead; this keeps the web's rule.)
    public static func segmentsFit(trackWidth: Double, widths: [Double], max: Int = 4) -> Bool {
        let n = widths.count
        guard n > 0, n <= max, trackWidth > 0 else { return false }
        let pad: Double = trackWidth <= 360 ? 4 : 12
        let seg = (trackWidth - 8 - 4 * Double(n - 1)) / Double(n)
        return widths.allSatisfy { $0 + 2 * pad + 2 <= seg }
    }

    /// `liveConflicts(stored, trackerUri, entries)`: a tracker's double
    /// stops as its sessions stand now. Only the stops the store flagged on
    /// that tracker (`stored`, `state.timerConflicts`), each found again in
    /// the live entries, so a session deleted since is never offered and a
    /// stop with fewer than two sessions left is gone.
    public static func liveConflicts(_ stored: [SessionConflict], trackerUri: String, entries: [EntryRef]) -> [SessionConflict] {
        let flagged = Set(stored.filter { JSText.utf8Equal($0.trackerUri, trackerUri) }.map { Array($0.startedAt.utf8) })
        guard !flagged.isEmpty else { return [] }
        return Analytics.findSessionConflicts([trackerUri: entries]).filter { flagged.contains(Array($0.startedAt.utf8)) }
    }

    /// `conflictChoice(conflict)`: a double stop as a choice of stops, each
    /// `Stopped at 20:30` with its length.
    public func conflictChoice(_ c: SessionConflict) -> ConflictChoice {
        let n = c.sessions.count
        let start = dates.hhmm(c.startedAt)
        let startText = start.isEmpty ? "the same time" : start
        let text = "The session that started at \(startText) was stopped on \(n == 2 ? "two" : String(n)) devices. "
            + "Keep the stop that's right; the other \(n == 2 ? "goes" : "ones go")."
        return ConflictChoice(
            id: "\(c.trackerUri)::\(c.startedAt)", startText: startText, text: text,
            options: c.sessions.map { stop in
                let end = dates.hhmm(stop.endedAt)
                return ConflictOption(value: stop.rkey, title: "Stopped at \(end.isEmpty ? "an unknown time" : end)",
                                      description: DurationText.formatDurationPadded(stop.seconds))
            })
    }

    // MARK: - The categories

    /// `norm(s)`: the words trimmed as JS trims.
    private static func norm(_ s: String?) -> String {
        JSText.trim(s ?? "")
    }

    /// `norm(s).toLowerCase()`, as its UTF-8 bytes: the key `same` compares.
    private static func folded(_ s: String?) -> [UInt8] {
        Array(JSText.lowercased(norm(s)).utf8)
    }

    /// `categoryIssues(list)`: what is wrong with each category row, in
    /// words, `""` when nothing. A blank row; a name an earlier row already
    /// has (by its trimmed words in lower case); a name over 40 graphemes or
    /// 80 UTF-8 bytes (`Drafts.clampCategory`). The store drops a blank and a
    /// repeat when it saves; the editor says so first.
    public static func categoryIssues(_ list: [String]) -> [String] {
        var earlier: Set<[UInt8]> = []
        return list.map { c in
            let t = norm(c)
            let key = folded(c)
            defer { earlier.insert(key) }
            if t.isEmpty { return "Name it, or remove it." }
            if earlier.contains(key) { return "\(t) is there already." }
            if !JSText.utf8Equal(Drafts.clampCategory(t), t) { return "Up to \(categoryMaxChars) characters." }
            return ""
        }
    }

    /// `renameCategory(list, i, text)`: the row at `i` takes the raw words
    /// (cleaned when saved); nil is `""`.
    public static func renameCategory(_ list: [String], at i: Int, to text: String?) -> [String] {
        list.enumerated().map { j, c in j == i ? (text ?? "") : c }
    }

    /// `removeCategory(list, i)`: the list without the row at `i`, with what
    /// to put back; the list as it is for an `i` that is no row.
    public static func removeCategory(_ list: [String], at i: Int) -> RemovedCategory {
        guard list.indices.contains(i) else { return RemovedCategory(list: list, removed: nil, index: -1) }
        var rest = list
        let removed = rest.remove(at: i)
        return RemovedCategory(list: rest, removed: removed, index: i)
    }

    /// `restoreCategory(list, removed, index)`: a removed category put back
    /// at `index`, held to the list's ends (nil: the end). Not when nothing
    /// was removed, or when a category of the same name (trimmed, in any
    /// case) is there, unless the removed one is blank.
    public static func restoreCategory(_ list: [String], removed: String?, index: Int?) -> [String] {
        guard let removed else { return list }
        let key = folded(removed)
        if !norm(removed).isEmpty, list.contains(where: { folded($0) == key }) { return list }
        let at = Swift.max(0, Swift.min(list.count, index ?? list.count))
        var out = list
        out.insert(removed, at: at)
        return out
    }

    /// `moveCategory(list, i, dir)`: the row at `i` swapped with the one
    /// `dir` away (-1 up, +1 down); the list as it is when either is no row.
    public static func moveCategory(_ list: [String], at i: Int, by dir: Int) -> [String] {
        let (j, overflow) = i.addingReportingOverflow(dir)
        guard !overflow, list.indices.contains(i), list.indices.contains(j) else { return list }
        var out = list
        out.swapAt(i, j)
        return out
    }

    /// `canAddCategory(list)`: fewer than 64.
    public static func canAddCategory(_ list: [String]) -> Bool {
        list.count < maxCategories
    }
}
