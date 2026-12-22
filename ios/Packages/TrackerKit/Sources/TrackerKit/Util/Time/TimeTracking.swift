// Time tracking (`src/utils/timeTracking.js`; docs/ios/port/04-utils-core.md
// §1.14, §2.16.2, §3.8, vectors §5.15): what a time tracker's page, its foot
// and the running clock strip read.
//
//   - the week by category, with the running session counted as it runs;
//   - today's sessions as rows ("17:30 to 18:07", "Fiction · note", "37m");
//   - a double stop (one clock stopped on two devices) as a choice of stops;
//   - the category editor's rules: rename, remove, move, put back, and what
//     is wrong with a row (blank, said twice, too long), at the store's
//     limits (64 categories, 40 characters and 80 bytes each).
//
// Durations read "1h 06m" and times are the 24-hour wall clock. Categories
// are told apart by code units, as JS strings are; the editor's repeats
// ignore case as JS `toLowerCase` does.

import Foundation

/// A row of `weekByCategory`: the category ("No category" for none), its
/// seconds, and the seconds in words.
public struct CategoryWeek: Sendable, Hashable {
    public var label: String
    public var seconds: Double
    public var display: String

    public init(label: String, seconds: Double, display: String) {
        self.label = label
        self.seconds = seconds
        self.display = display
    }
}

/// A session as a row of `todaySessions`: `title` "17:30 to 18:07",
/// `subtitle` its category and note, `value` "37m", `label` the words a menu
/// is named by ("the 17:30 session").
public struct SessionRow: Sendable, Hashable {
    public var id: String
    public var rkey: String
    public var entry: EntryRef
    public var seconds: Double
    public var title: String
    public var subtitle: String?
    public var value: String
    public var label: String

    public init(id: String, rkey: String, entry: EntryRef, seconds: Double, title: String, subtitle: String?,
                value: String, label: String) {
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

/// The running clock as the strip and the page read it (`clockModel`).
public struct ClockModel: Sendable, Hashable {
    public var uri: String
    public var name: String
    public var category: String?
    public var categories: [String]
    public var seconds: Int
    /// The wall clock it started at, `"19:14"`.
    public var since: String
    /// It runs on the tracker whose page is asking.
    public var mine: Bool
    /// Its tracker is loaded.
    public var known: Bool

    public init(uri: String, name: String, category: String?, categories: [String], seconds: Int, since: String,
                mine: Bool, known: Bool) {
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

/// A category a clock offers: `""` is "No category".
public struct CategoryChoice: Sendable, Hashable {
    public var value: String
    public var label: String

    public init(value: String, label: String) {
        self.value = value
        self.label = label
    }
}

/// One stop of a double stop: its session's rkey, "Stopped at 20:30" and its
/// length.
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
    public var id: String
    public var startText: String
    public var text: String
    public var options: [ConflictOption]

    public init(id: String, startText: String, text: String, options: [ConflictOption]) {
        self.id = id
        self.startText = startText
        self.text = text
        self.options = options
    }

    /// `dropFor(keep)`: the other stops' rkeys, the sessions to delete.
    public func dropFor(_ keep: String) -> [String] {
        options.map(\.value).filter { !JSText.utf8Equal($0, keep) }
    }
}

/// `removeCategory`'s answer: the list left, and what to put back where
/// (nil and -1 when there was nothing to remove).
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

/// `timeTracking.js` in one zone.
public struct TimeTracking: Sendable {
    public let cal: JSCalendar
    public let dates: Dates

    public init(cal: JSCalendar, dates: Dates) {
        self.cal = cal
        self.dates = dates
    }

    private var analytics: Analytics { Analytics(cal: cal, words: dates.words) }

    /// `NO_CATEGORY`: a session without one.
    public static let noCategory = "No category"
    /// `MAX_CATEGORIES`: a time tracker holds at most this many.
    public static let maxCategories = 64
    /// `CATEGORY_MAX_CHARS`: each at most this many graphemes…
    public static let categoryMaxChars = 40
    /// `CATEGORY_MAX_BYTES`: …and at most this many UTF-8 bytes.
    static let categoryMaxBytes = 80

    // MARK: The week

    /// `weekEntries(entries, now)`: the entries of the Monday week `now` is
    /// in (an entry carries its local day).
    public func weekEntries(_ e: [EntryRef], now: Date) -> [EntryRef] {
        let week = thisWeek(now)
        return e.filter { entry in
            guard case .string(let date)? = entry.value["date"] else { return false }
            return week.holds(date)
        }
    }

    /// The first and last day keys of `now`'s week.
    private func thisWeek(_ now: Date) -> DaySpan {
        let cols = dates.weekWindow(anchor: now, now: now).cols
        return DaySpan(from: cols[0].key, to: cols[cols.count - 1].key)
    }

    /// Two day keys, compared as JS compares strings.
    private struct DaySpan {
        let from: String
        let to: String

        func holds(_ day: String) -> Bool {
            !Analytics.precedes(day, from) && !Analytics.precedes(to, day)
        }
    }

    /// `weekByCategory(entries, now, { running, trackerUri })`: this week by
    /// category, most first, a session with none under "No category". A clock
    /// running on this tracker counts its elapsed time in its category when
    /// it started this week (its session will belong to the day it started).
    public func weekByCategory(_ e: [EntryRef], now: Date, running: RunningClock? = nil,
                               trackerUri: String? = nil) -> [CategoryWeek] {
        var list = weekEntries(e, now: now)
        if let running, let trackerUri, !trackerUri.isEmpty, JSText.utf8Equal(running.trackerUri, trackerUri),
           let started = JSDate.parse(running.startedAt, cal: cal) {
            let seconds = Clocks.elapsedSeconds(running.startedAt, now: now, cal: cal)
            let day = cal.dayKey(started)
            if seconds > 0, thisWeek(now).holds(day) {
                var value: JSONObject = ["date": .string(day), "value": .int(seconds)]
                if let category = running.category, !category.isEmpty { value["choice"] = .string(category) }
                list.append(EntryRef(uri: "", rkey: "", collection: TrackerCollection.entry.nsid, value: value))
            }
        }
        return analytics.durationByCategory(list, now: now)
            .filter { $0.seconds > 0 }
            .map { group in
                let label = group.label ?? ""
                return CategoryWeek(label: label.isEmpty ? Self.noCategory : label, seconds: group.seconds,
                                    display: DurationText.formatDurationPadded(group.seconds))
            }
    }

    // MARK: Sessions

    /// `todaySessions(entries, now)`: today's sessions as rows, in the order
    /// they started.
    public func todaySessions(_ e: [EntryRef], now: Date) -> [SessionRow] {
        analytics.sessionsForDay(e, cal.dayKey(now)).enumerated().map { i, session in
            let from = dates.hhmm(session.startedAt)
            let to = dates.hhmm(session.endedAt)
            let about = [session.category, session.note].compactMap(\.self).filter { !$0.isEmpty }
            return SessionRow(
                id: session.rkey.isEmpty ? "\(session.startedAt ?? "null")-\(i)" : session.rkey,
                rkey: session.rkey, entry: session.entry, seconds: session.seconds,
                title: !from.isEmpty && !to.isEmpty ? "\(from) to \(to)" : from.isEmpty ? "A session" : from,
                subtitle: about.isEmpty ? nil : about.joined(separator: " · "),
                value: DurationText.formatDurationPadded(session.seconds),
                label: from.isEmpty ? "this session" : "the \(from) session")
        }
    }

    // MARK: The running clock

    /// `clockModel(running, trackers, { trackerUri, nowMs })`: the running
    /// clock, or nil for none. `trackerUri` is the page asking (`mine`).
    public func clockModel(_ running: RunningClock?, trackers: [TrackerRef], trackerUri: String? = nil,
                           now: Date) -> ClockModel? {
        guard let running, !running.trackerUri.isEmpty else { return nil }
        let t = trackers.first { JSText.utf8Equal($0.uri, running.trackerUri) }
        let name = t.flatMap { Analytics.truthyString($0.value["name"]) }
        return ClockModel(uri: running.trackerUri, name: name ?? "A tracker",
                          category: (running.category ?? "").isEmpty ? nil : running.category,
                          categories: t?.tracker.categories ?? [],
                          seconds: Clocks.elapsedSeconds(running.startedAt, now: now, cal: cal),
                          since: dates.hhmm(running.startedAt),
                          mine: trackerUri.map { !$0.isEmpty && JSText.utf8Equal(running.trackerUri, $0) } ?? false,
                          known: t != nil)
    }

    /// `stopWords(seconds, name)`: "Logged 42m of Reading", what a Stop says
    /// once the session is saved.
    public static func stopWords(_ seconds: Double, name: String?) -> String {
        let logged = "Logged \(DurationText.formatDurationPadded(seconds))"
        guard let name, !name.isEmpty else { return logged }
        return "\(logged) of \(name)"
    }

    /// `categoryChoices(categories, current)`: the choices a clock offers:
    /// the tracker's own in order, a category the running session still
    /// carries (removed since) first, and "No category" last.
    public static func categoryChoices(_ categories: [String], current: String?) -> [CategoryChoice] {
        TimeEntryForm.categoryOptions(categories, current: current).map { CategoryChoice(value: $0, label: $0) }
            + [CategoryChoice(value: "", label: noCategory)]
    }

    /// `startCategory(categories, { picked, last })`: the category a new
    /// session starts in: the one picked (`""` for none), else the last
    /// session's while the tracker has it, else its first, else `""`.
    public static func startCategory(_ categories: [String], picked: String? = nil, last: String? = nil) -> String {
        func has(_ c: String) -> Bool { categories.contains { JSText.utf8Equal($0, c) } }
        if let picked { return picked.isEmpty || has(picked) ? picked : categories.first ?? "" }
        if let last, !last.isEmpty, has(last) { return last }
        return categories.first ?? ""
    }

    /// `segmentsFit(trackWidth, widths, { max })`: do the choices fit one
    /// segmented row, each word on one line? `widths` are the words' widths;
    /// the track has 4 pt of padding and 4 pt gaps, its segments are equal,
    /// and a segment pads its words 12 pt a side (4 in a track 360 pt or
    /// narrower). Past `max` segments, or when a word would wrap, a menu.
    public static func segmentsFit(trackWidth: Double, widths: [Double], max: Int = 4) -> Bool {
        let n = widths.count
        guard n > 0, n <= max, trackWidth > 0 else { return false }
        let pad: Double = trackWidth <= 360 ? 4 : 12
        let segment = (trackWidth - 8 - 4 * Double(n - 1)) / Double(n)
        return widths.allSatisfy { $0 + 2 * pad + 2 <= segment }
    }

    // MARK: Double stops

    /// `liveConflicts(stored, trackerUri, entries)`: a tracker's double stops
    /// as its sessions stand now: the ones the store flagged on it, each
    /// re-read from the live entries, so a session deleted since is never
    /// offered and a stop with one session left has nothing to choose.
    public static func liveConflicts(_ stored: [SessionConflict], trackerUri: String,
                                     entries: [EntryRef]) -> [SessionConflict] {
        let flagged = stored.filter { JSText.utf8Equal($0.trackerUri, trackerUri) }.map(\.startedAt)
        guard !flagged.isEmpty else { return [] }
        return Analytics.findSessionConflicts([trackerUri: entries]).filter { conflict in
            flagged.contains { JSText.utf8Equal($0, conflict.startedAt) }
        }
    }

    /// `conflictChoice(conflict)`: a double stop as a choice of stops.
    public func conflictChoice(_ c: SessionConflict) -> ConflictChoice {
        let time = dates.hhmm(c.startedAt)
        let startText = time.isEmpty ? "the same time" : time
        let two = c.sessions.count == 2
        return ConflictChoice(
            id: "\(c.trackerUri)::\(c.startedAt)", startText: startText,
            text: "The session that started at \(startText) was stopped on "
                + "\(two ? "two" : String(c.sessions.count)) devices. Keep the stop that's right; "
                + "the other \(two ? "goes" : "ones go").",
            options: c.sessions.map { stop in
                let end = dates.hhmm(stop.endedAt)
                return ConflictOption(value: stop.rkey, title: "Stopped at \(end.isEmpty ? "an unknown time" : end)",
                                      description: DurationText.formatDurationPadded(stop.seconds))
            })
    }

    // MARK: The categories

    /// `norm(s).toLowerCase()`: how the editor tells a repeat.
    private static func folded(_ s: String) -> [UInt8] {
        Array(GoalText.jsLowerCase(JSText.trim(s)).utf8)
    }

    /// `categoryIssues(list)`: what is wrong with each row, in words (`""`
    /// when nothing): a blank row, a name said twice (the second one), a name
    /// over the limits. The store drops a blank and a repeat when it saves;
    /// the editor says so first.
    public static func categoryIssues(_ list: [String]) -> [String] {
        var said: Set<[UInt8]> = []
        return list.map { row in
            let t = JSText.trim(row)
            guard !t.isEmpty else { return "Name it, or remove it." }
            guard said.insert(folded(row)).inserted else { return "\(t) is there already." }
            let held = JSText.clampText(t, graphemes: categoryMaxChars, bytes: categoryMaxBytes)
            return JSText.utf8Equal(held, t) ? "" : "Up to \(categoryMaxChars) characters."
        }
    }

    /// `renameCategory(list, i, text)`: the raw words, cleaned when saved.
    public static func renameCategory(_ list: [String], at i: Int, to text: String?) -> [String] {
        guard list.indices.contains(i) else { return list }
        var next = list
        next[i] = text ?? ""
        return next
    }

    /// `removeCategory(list, i)`: the list without it, and what to put back.
    public static func removeCategory(_ list: [String], at i: Int) -> RemovedCategory {
        guard list.indices.contains(i) else { return RemovedCategory(list: list, removed: nil, index: -1) }
        var next = list
        let removed = next.remove(at: i)
        return RemovedCategory(list: next, removed: removed, index: i)
    }

    /// `restoreCategory(list, removed, index)`: a removed category put back at
    /// `index` (nil: the end), unless one of that name is there (a blank
    /// always goes back).
    public static func restoreCategory(_ list: [String], removed: String?, index: Int?) -> [String] {
        guard let removed else { return list }
        let name = folded(removed)
        if !name.isEmpty, list.contains(where: { folded($0) == name }) { return list }
        var next = list
        next.insert(removed, at: max(0, min(list.count, index ?? list.count)))
        return next
    }

    /// `moveCategory(list, i, dir)`: up (-1) or down (+1); unchanged at an
    /// end.
    public static func moveCategory(_ list: [String], at i: Int, by dir: Int) -> [String] {
        guard list.indices.contains(i), list.indices.contains(i + dir) else { return list }
        var next = list
        next.swapAt(i, i + dir)
        return next
    }

    /// `canAddCategory(list)`: fewer than 64.
    public static func canAddCategory(_ list: [String]) -> Bool {
        list.count < maxCategories
    }
}
