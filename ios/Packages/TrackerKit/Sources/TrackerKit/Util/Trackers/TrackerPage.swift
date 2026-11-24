import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

// utils/trackerPage.js (05 §1.5, §2.5): the words and figures a tracker's
// page, the board's inspector and the Trackers list print about one tracker.
//
// This first cut (unit 2g) is the head of the JS file, its lines 1 to 289:
// why one of your records is not in the store (`missingState`) and why
// someone else's could not be read (`remoteReadFailure`), who can see a
// tracker, its Goal row, the check-ins that ask for it, a foreign copy, a
// list's words, the period a reach figure counts over, and the local
// helpers beside them. Unit 2k2 adds the page itself (`heroModel`,
// `monthModel`, `shiftMonth`, `weekStats`, `rowWords`, `historyItems`,
// `mainAction` and their types) to this file.
//
// A record is read from its raw value, as the JS reads it: a word by the
// string it is (`=== 'reach'`), a figure as `Number(x)`. The scale is
// `TrackerValue.effectiveScale` (00 C-52), which differs from the JS's
// `scale || 0` only for a scale no client writes (`"2"`, `-1`).

// MARK: - A record of yours the store does not hold (05 §2.5.8)

/// What the store says about its loads (02: `status`, `loadedAt`,
/// `settledAt`). A snapshot makes the store `.ready` at once with
/// `loadedAt` nil; only a load whose every read answered sets `loadedAt`;
/// a failed or partial one sets only `settledAt`. A first load that fails
/// with no snapshot is `.error`.
///
/// The JS reads `loadedAt` and `settledAt` by truthiness. They are
/// `Date.now()` stamps there, never 0, so a stamp here is set or nil.
public struct LoadFacts: Sendable, Hashable {
    /// nil is the JS `status` absent, which reads as `wait`.
    public var status: LoadStatus?
    public var loadedAt: Date?
    public var settledAt: Date?

    public init(status: LoadStatus? = nil, loadedAt: Date? = nil, settledAt: Date? = nil) {
        self.status = status
        self.loadedAt = loadedAt
        self.settledAt = settledAt
    }
}

/// Why one of your own records is not in the store
/// (trackerPage.js#missingState). Only `gone` may say it is not there.
public enum MissingState: String, Sendable, CaseIterable {
    /// This session's load has not come back yet.
    case wait
    /// A whole load came back without it.
    case gone
    /// Nothing whole has loaded on this device, and it is offline.
    case offline
    /// The load came back failed or partial, so its absence proves
    /// nothing (Try again).
    case failed
}

/// Someone else's record whose public read threw
/// (trackerPage.js#remoteReadFailure).
public enum RemoteReadFailure: String, Sendable, CaseIterable {
    /// Something answered no: there is no such record or account.
    case missing
    /// Nothing answered, so Try again can help.
    case failed
}

// MARK: - Who can see it, the goal, the check-ins that ask (05 §2.5.1)

/// trackerPage.js#visibilityOf's `kind`.
public enum VisibilityKind: String, Sendable, CaseIterable {
    case `public`
    case offProfile = "off-profile"
    case space
}

/// The three visibility words (spec §7): `Public`, `Off your profile`,
/// `A private space`.
public struct VisibilityWords: Sendable, Hashable {
    public var kind: VisibilityKind
    public var word: String

    public init(kind: VisibilityKind, word: String) {
        self.kind = kind
        self.word = word
    }
}

/// The check-ins that ask for a tracker, and the row's words
/// (trackerPage.js#askedIn: `{ list, words, href, never }`).
public struct AskedIn: Sendable, Hashable {
    /// One check-in that lists the tracker: its id, its name without
    /// "check-in", and whether it is paused.
    public struct Item: Sendable, Hashable {
        public var id: String
        public var name: String
        public var paused: Bool

        public init(id: String, name: String, paused: Bool) {
            self.id = id
            self.name = name
            self.paused = paused
        }
    }

    /// Every check-in that lists the tracker, in the user's order.
    public var list: [Item]
    /// The row's value: `Evening check-in`, `Morning and Evening`,
    /// `3 check-ins`, `Not in a check-in`; `""` when `never`.
    public var words: String
    /// The one check-in to open, or nil for the list of check-ins.
    public var href: String?
    /// No check-in can ever ask for it (it logs itself, or it is in a
    /// space): the page has no "Asked in" row.
    public var never: Bool

    public init(list: [Item], words: String, href: String?, never: Bool) {
        self.list = list
        self.words = words
        self.href = href
        self.never = never
    }
}

/// What a list's entries are called, by how it is logged
/// (trackerPage.js#listWords): `one`, `many`, and `none`, the sentence for
/// a list with nothing yet.
public struct ListWords: Sendable, Hashable {
    public var one: String
    public var many: String
    public var none: String

    public init(one: String, many: String, none: String) {
        self.one = one
        self.many = many
        self.none = none
    }
}

/// The period a reach figure counts over (trackerPage.js#goalScopeOf); nil
/// is all time. Named `PageGoalScope` because 01's `GoalScope` is the
/// lexicon's `current`/`overall` (00 §5).
public enum PageGoalScope: String, Sendable, CaseIterable {
    case day, week, month
}

// MARK: - TrackerPage

/// trackerPage.js in one time zone and locale.
///
/// The functions that read no calendar and no locale are `static`. Make
/// one `TrackerPage` from the calendar and locale a screen already has:
/// it holds nothing else.
public struct TrackerPage: Sendable {
    public let cal: JSCalendar
    public let locale: Locale
    /// The goal clause the Goal row is cut from.
    public let goalText: GoalText
    /// Day keys and day words in `cal`'s zone.
    public let dates: Dates

    public init(cal: JSCalendar, locale: Locale) {
        self.cal = cal
        self.locale = locale
        self.goalText = GoalText(cal: cal, locale: locale)
        self.dates = Dates(cal: cal, locale: locale)
    }

    // MARK: A record of yours the store does not hold

    /// trackerPage.js#missingState: why one of your own records (a tracker
    /// at its link, a board in `?board=`, a tracker's settings) is not in
    /// the store.
    ///
    /// - `.error` is `failed`, or `offline` when the device is offline;
    /// - any status but `.ready` (none included) is `wait`;
    /// - a whole load this session (`loadedAt`) is `gone`;
    /// - offline, with nothing whole loaded, is `offline`;
    /// - a load that came back failed or partial (`settledAt`) is
    ///   `failed`, else `wait`.
    ///
    /// The JS reads only `online === false` as offline (`undefined` and
    /// `null` read online): pass `true` for those.
    public static func missingState(_ facts: LoadFacts, online: Bool) -> MissingState {
        if facts.status == .error { return online ? .failed : .offline }
        if facts.status != .ready { return .wait }
        if facts.loadedAt != nil { return .gone }
        if !online { return .offline }
        return facts.settledAt != nil ? .failed : .wait
    }

    /// trackerPage.js#remoteReadFailure: someone else's record whose public
    /// read threw. `.missing` when something answered no (its PDS has no
    /// such record, 400 or 404; the PLC directory has no such account or a
    /// tombstone, 404 or 410; a handle that no longer resolves; a DID this
    /// app cannot resolve, or one with no PDS); `.failed` when nothing
    /// answered (a network error, a server error, a timeout, a page that is
    /// not JSON).
    ///
    /// The status is `XRPCError.status` or `HTTPStatusError.status` when
    /// it is not 0, else the first `HTTP nnn` in the error's words (the
    /// resolver's own errors carry it only there: `PLC directory lookup
    /// failed: HTTP 404`), read as the JS regex `/HTTP (\d{3})\b/` reads
    /// it. A status is `.failed` when it is no answer (`isTransientStatus`:
    /// 500 and up, 408, 429), else `.missing`. With no status, the errors
    /// that stand for the JS's `TypeError` (a failed fetch), `AbortError`,
    /// `TimeoutError` and `SyntaxError` (a page that is not JSON) are
    /// `.failed`: `URLError`, `CancellationError`, `DecodingError` and
    /// `JSONSyntaxError`, which `TrackerJSON.decode` throws for a page that
    /// is not JSON (every public read parses its answer with it). Anything
    /// else is `.missing` (05 §2.5.8).
    public static func remoteReadFailure(_ error: any Error) -> RemoteReadFailure {
        let status: Int
        let message: String
        if let e = error as? XRPCError {
            (status, message) = (e.status ?? 0, e.message)
        } else if let e = error as? HTTPStatusError {
            (status, message) = (e.status ?? 0, e.message)
        } else {
            (status, message) = (0, String(describing: error))
        }
        let read = status != 0 ? status : httpStatus(in: message) ?? 0
        if read != 0 { return isTransientStatus(read) ? .failed : .missing }
        if error is URLError || error is CancellationError || error is DecodingError || error is JSONSyntaxError { return .failed }
        return .missing
    }

    /// JS `Number(/HTTP (\d{3})\b/.exec(message)?.[1]) || 0`: the three
    /// digits after the first `HTTP ` that has three ASCII digits and then
    /// no ASCII word character (`HTTP 4040` and `HTTP 404x` do not match).
    /// nil for none, and for `000`.
    static func httpStatus(in message: String) -> Int? {
        let bytes = Array(message.utf8)
        let head = Array("HTTP ".utf8)
        let isDigit = { (b: UInt8) in b >= 0x30 && b <= 0x39 }
        let isWord = { (b: UInt8) in isDigit(b) || (b >= 0x41 && b <= 0x5A) || (b >= 0x61 && b <= 0x7A) || b == 0x5F }
        var start = 0
        while start + head.count + 3 <= bytes.count {
            defer { start += 1 }
            guard bytes[start..<(start + head.count)].elementsEqual(head) else { continue }
            let digits = bytes[(start + head.count)..<(start + head.count + 3)]
            guard digits.allSatisfy(isDigit) else { continue }
            let after = start + head.count + 3
            if after < bytes.count, isWord(bytes[after]) { continue }
            let value = digits.reduce(0) { $0 * 10 + Int($1 - 0x30) }
            return value == 0 ? nil : value
        }
        return nil
    }

    // MARK: Who can see it, the goal, the check-ins that ask

    /// trackerPage.js#sourceName: where a connected tracker's numbers come
    /// from, in plain words (spec §2.6: never an NSID): `your Bluesky
    /// posts` for an app this app knows (`Connections.knownSource`), else
    /// `another app`.
    public static func sourceName(_ collection: String?) -> String {
        guard let source = Connections.knownSource(collection) else { return "another app" }
        return "your \(source.name)"
    }

    /// trackerPage.js#inSpace: the tracker is in a space (a permissioned
    /// repo): its `space` is set, or its URI is a space's.
    public static func inSpace(_ t: TrackerRef?) -> Bool {
        guard let t else { return false }
        if let space = t.space, !space.isEmpty { return true }
        return SpaceURI.isSpace(t.uri)
    }

    /// trackerPage.js#visibilityOf: the three visibility words (spec §7).
    /// New trackers start off your profile, so anything not marked public
    /// reads that way. "A private space" is always shown with
    /// `SpaceCopy.notEncrypted` beside it.
    public static func visibilityOf(_ t: TrackerRef?) -> VisibilityWords {
        if inSpace(t) { return VisibilityWords(kind: .space, word: "A private space") }
        if t?.value["visibility"]?.stringValue == "public" { return VisibilityWords(kind: .public, word: "Public") }
        return VisibilityWords(kind: .offProfile, word: "Off your profile")
    }

    /// trackerPage.js#goalRowWords: the Goal row's value (D6 `20 km a
    /// week`), the goal clause without its `goal `, capitalised; `No goal`
    /// for an open tracker; nil for a project, which has steps, not a goal.
    ///
    /// A latest-value reach target says `a day` only when it is a per-day
    /// benchmark (`8 glasses a day`, `latestPerDay`); a weight to come down
    /// to is just `70 kg`.
    public func goalRowWords(_ t: TrackerRef) -> String? {
        if t.substrate == .project { return nil }
        guard let clause = goalText.goalClause(t), !clause.isEmpty else { return "No goal" }
        // clause.replace(/^goal /, '')
        var words = clause.hasPrefix("goal ") ? String(clause.dropFirst(5)) : clause
        if let g = t.value["goal"]?.objectValue, g["type"]?.stringValue == "reach", Self.latestPerDay(Goal(raw: g)) {
            words += " a day"
        }
        return Self.cap(words)
    }

    /// trackerPage.js#askedIn: the check-ins that ask for `t`, in the
    /// user's order, and the row's words.
    ///
    /// A check-in lists the tracker when it has a truthy `id` and a
    /// `trackers` list that holds the tracker's URI. A paused check-in asks
    /// for nothing: it counts only when nothing else asks, and then the
    /// words say so. A tracker that logs itself (a `connection`, whatever
    /// its substrate, or an Apple Health link that reads:
    /// `Connections.logsItself`, 00 C-8) or lives in a space is `never`
    /// asked: the page has no row for it (check-ins skip one that logs
    /// itself and cannot hold one in a space, which are public records).
    /// `healthDevice` is this device's Apple Health state, nil where it has
    /// none: a sensitive type's link is kept only there.
    public static func askedIn(_ t: TrackerRef, checkins: [CheckinDef] = [], healthDevice: HealthDeviceState?) -> AskedIn {
        let list = checkins.compactMap { c -> AskedIn.Item? in
            let raw = c.raw
            guard let id = raw["id"], jsTruthy(id), let trackers = raw["trackers"]?.arrayValue,
                  trackers.contains(where: { $0.stringValue.map { JSText.utf8Equal($0, t.uri) } ?? false })
            else { return nil }
            return AskedIn.Item(id: jsString(id), name: bareCheckinName(raw["name"]), paused: raw["paused"] == .bool(true))
        }
        let active = list.filter { !$0.paused }
        let asking = active.isEmpty ? list : active
        let paused = active.isEmpty && !list.isEmpty
        if Connections.logsItself(t, device: healthDevice?.trackers[t.uri]) || inSpace(t) {
            return AskedIn(list: list, words: "", href: nil, never: true)
        }
        var words = "Not in a check-in"
        if asking.count == 1 {
            let name = asking[0].name
            words = (name.isEmpty ? "A check-in" : "\(name) check-in") + (paused ? ", paused" : "")
        } else if asking.count == 2, !paused, asking.allSatisfy({ !$0.name.isEmpty }) {
            words = "\(asking[0].name) and \(asking[1].name)"
        } else if asking.count > 1 {
            words = "\(asking.count) \(paused ? "paused check-ins" : "check-ins")"
        }
        return AskedIn(list: list, words: words, href: asking.count == 1 ? asking[0].id : nil, never: false)
    }

    /// trackerPage.js's `bareCheckinName`: `Morning check-in` and `Morning`
    /// both name the Morning check-in. `String(name || '')`, trimmed, with
    /// one `check-in` or `checkin` at its end dropped (any case, the spaces
    /// before it too: `/\s*check-?in$/i`), trimmed again.
    static func bareCheckinName(_ name: JSONValue?) -> String {
        let text = JSText.trim(jsTruthyText(name) ?? "")
        var scalars = Array(text.unicodeScalars)
        // The suffix, matched from the end: "in", then "-" or not, then "check", ASCII any case.
        func lowered(_ s: Unicode.Scalar) -> Unicode.Scalar {
            s.value >= 0x41 && s.value <= 0x5A ? Unicode.Scalar(s.value + 0x20) ?? s : s
        }
        func ends(with word: String, at end: Int) -> Bool {
            let w = Array(word.unicodeScalars)
            guard end >= w.count else { return false }
            return zip(scalars[(end - w.count)..<end], w).allSatisfy { lowered($0) == $1 }
        }
        var end = scalars.count
        guard ends(with: "in", at: end) else { return text }
        end -= 2
        if end > 0, scalars[end - 1] == "-" { end -= 1 }
        guard ends(with: "check", at: end) else { return text }
        end -= 5
        while end > 0, JSText.isWhitespace(scalars[end - 1]) { end -= 1 }
        scalars.removeSubrange(end...)
        var view = String.UnicodeScalarView()
        view.append(contentsOf: scalars)
        return JSText.trim(String(view))
    }

    /// trackerPage.js#foreignCopy: someone else's tracker record (its
    /// value), ready to copy as your own ("Track this too", D15): the same
    /// setup without the parts that act for its owner. `share` would post
    /// to your Bluesky on their schedule, `engagement` is their choice of
    /// who may reply, and a step linked to one of their trackers could
    /// never be ticked here, so each step loses `trackerUri`, `done` and
    /// `doneAt` and is `done: false`. `copyTracker` then drops timestamps
    /// and visibility.
    ///
    /// A step that is not an object becomes `{ done: false }`. (The JS
    /// spreads a string step into index keys, `"0"`, `"1"`, and the
    /// elements of a list step the same way; no client writes one.)
    public static func foreignCopy(_ record: JSONObject?) -> JSONObject {
        var rest = record ?? [:]
        rest["share"] = nil
        rest["engagement"] = nil
        if let steps = rest["milestones"]?.arrayValue {
            rest["milestones"] = .array(steps.map { m in
                var step = m.objectValue ?? [:]
                step["trackerUri"] = nil
                step["doneAt"] = nil
                step["done"] = .bool(false)
                return .object(step)
            })
        }
        return rest
    }

    /// trackerPage.js#listWords: what a list's entries are called, by its
    /// input method (`note` when it has none): a pick-a-word list's picks,
    /// a journal's entries, else notes.
    public static func listWords(_ t: TrackerRef?) -> ListWords {
        let input = jsTruthyText(t?.value["inputMethod"]) ?? "note"
        if input == "choice" { return ListWords(one: "pick", many: "picks", none: "Nothing picked yet.") }
        if input == "composer" { return ListWords(one: "entry", many: "entries", none: "No entries yet.") }
        return ListWords(one: "note", many: "notes", none: "No notes yet.")
    }

    // MARK: The period a figure counts over

    /// `SCOPE_LABEL`: a scope as the head's label.
    static let scopeLabel: [String: String] = ["day": "Today", "week": "This week", "month": "This month", "year": "This year"]
    /// `SCOPE_WORDS`: a scope in a sentence.
    static let scopeWordTable: [String: String] = ["day": "today", "week": "this week", "month": "this month", "year": "this year"]
    /// `FREQ_SCOPE`: a cadence's frequency as the scope it counts over.
    static let freqScope: [String: String] = ["daily": "day", "weekly": "week", "monthly": "month", "yearly": "year"]

    /// trackerPage.js#latestPerDay: is a latest-value target a per-day
    /// benchmark (Water's `8 glasses a day`)? Only one that climbs, so the
    /// day starts at 0 and works up to it, with a daily cadence or a day
    /// period. A target to come down to (`direction: decrease`, `70 kg`) is
    /// a reading that holds until the next one, whatever cadence the record
    /// carries (05 §0 fact 6). False for any aggregation but `latest` (none
    /// is `latest`).
    public static func latestPerDay(_ g: Goal?) -> Bool {
        guard let g = g?.raw else { return false }
        guard aggregationIsLatest(g) else { return false }
        if g["direction"]?.stringValue == "decrease" { return false }
        return g["cadence"]?.objectValue?["frequency"]?.stringValue == "daily" || g["period"]?.stringValue == "day"
    }

    /// trackerPage.js#goalScopeOf: the period a reach goal's figure counts
    /// over, exactly as the goal engine scopes it: a latest reading is
    /// `day` when `latestPerDay`, else all time; a sum or a mean is its
    /// `period` when its `scope` is `current` and the period is a day, a
    /// week or a month, else all time (nil). The head, the board tile, the
    /// list row and the log sheet all read this (05 §0 fact 5).
    public static func goalScopeOf(_ g: Goal?) -> PageGoalScope? {
        guard let goal = g else { return nil }
        let raw = goal.raw
        if aggregationIsLatest(raw) { return latestPerDay(goal) ? .day : nil }
        guard raw["scope"]?.stringValue == "current", let period = raw["period"]?.stringValue else { return nil }
        return PageGoalScope(rawValue: period)
    }

    /// trackerPage.js#scopeWords: `today`, `this week`, `this month`,
    /// `this year`, `""` for all time.
    public static func scopeWords(_ scope: PageGoalScope?) -> String {
        scope.flatMap { scopeWordTable[$0.rawValue] } ?? ""
    }

    /// `(g.aggregation || 'latest') === 'latest'`.
    private static func aggregationIsLatest(_ g: JSONObject) -> Bool {
        guard let aggregation = g["aggregation"], jsTruthy(aggregation) else { return true }
        return aggregation.stringValue == "latest"
    }

    /// trackerPage.js's `lastDayWord`: a day key as the head says it,
    /// against `now`: `today`, `yesterday`, the weekday within the week
    /// before (`Thursday`), else the short date (`Oct 2`). `""` for none.
    /// The days are the local midnights' difference rounded, so a change of
    /// clocks between them is no matter. A key after today is a weekday; a
    /// key that is no day is its short date, `""`.
    func lastDayWord(_ key: String?, now: Date) -> String {
        guard let key, !key.isEmpty else { return "" }
        let today = dates.dayKey(now)
        if JSText.utf8Equal(key, today) { return "today" }
        if JSText.utf8Equal(key, dates.dayKey(cal.addingDays(-1, to: now))) { return "yesterday" }
        guard let day = dates.parseDayKey(key), let midnight = dates.parseDayKey(today) else { return dates.shortDate(key) }
        let days = jsRound((JSTime.ms(midnight) - JSTime.ms(day)) / JSTime.msPerDay)
        return days < 7 ? dates.weekdayName(key) : dates.shortDate(key)
    }

    // MARK: The local helpers (05 §2.5 preamble, §2.0.1)

    /// `` `${n} ${n === 1 ? one : many}` ``: the count as JS writes a
    /// number, ungrouped.
    static func plural(_ n: Int, _ one: String, _ many: String) -> String {
        "\(n) \(n == 1 ? one : many)"
    }

    /// The same for a count held as a double.
    static func plural(_ n: Double, _ one: String, _ many: String) -> String {
        "\(jsNumberString(n)) \(n == 1 ? one : many)"
    }

    /// `` `${s}${unit ? ` ${unit}` : ''}` ``.
    static func withUnit(_ s: String, _ unit: String?) -> String {
        guard let unit, !unit.isEmpty else { return s }
        return "\(s) \(unit)"
    }

    /// `s[0].toUpperCase() + s.slice(1)`: the first UTF-16 code unit upper-
    /// cased (`ß` becomes `SS`); a character past the Basic Multilingual
    /// Plane is two code units there, the first half of which has no upper
    /// case, so it stays as it is. `""` stays `""`.
    static func cap(_ s: String) -> String {
        guard let first = s.unicodeScalars.first, first.value <= 0xFFFF else { return s }
        var out = first.properties.uppercaseMapping
        out.unicodeScalars.append(contentsOf: s.unicodeScalars.dropFirst())
        return out
    }

    /// `t?.value?.scale || 0`, through `effectiveScale` (00 C-52).
    static func scaleOf(_ t: TrackerRef?) -> Int {
        t?.tracker.effectiveScale ?? 0
    }

    /// `t?.value?.unit || ''`.
    static func unitOf(_ t: TrackerRef?) -> String {
        jsTruthyText(t?.value["unit"]) ?? ""
    }

    /// `t?.value?.name || 'This tracker'`.
    static func nameOf(_ t: TrackerRef?) -> String {
        jsTruthyText(t?.value["name"]) ?? "This tracker"
    }

    /// `realOf`: an entry's real figure, `fromStored(Number(value), scale)`
    /// when that is a finite number, else nil (`Number(undefined)` is NaN,
    /// so no `value` is nil; `null` is 0).
    static func realOf(_ e: EntryRef?, scale: Int) -> Double? {
        let v = jsNumber(e?.value["value"])
        return v.isFinite ? fromStored(v, scale: scale) : nil
    }

    /// `onDay`: the entries whose `date` is `key` (`===`, so a string of
    /// the same code units).
    static func onDay(_ entries: [EntryRef], _ key: String) -> [EntryRef] {
        entries.filter { $0.value["date"]?.stringValue.map { JSText.utf8Equal($0, key) } ?? false }
    }

    /// `inWeek`: the entries dated in `now`'s Monday-to-Sunday week, by
    /// their `date` text. A date that is not a string is passed over (the
    /// JS compares a number with the week's keys as numbers, which never
    /// holds).
    func inWeek(_ entries: [EntryRef], now: Date) -> [EntryRef] {
        let w = dates.weekWindow(anchor: now, now: now)
        guard let from = w.cols.first?.key, let to = w.cols.last?.key else { return [] }
        return entries.filter { e in
            guard let d = e.value["date"]?.stringValue else { return false }
            return jsTextAtLeast(d, from) && jsTextAtLeast(to, d)
        }
    }
}
