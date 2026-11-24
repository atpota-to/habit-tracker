import Foundation

// utils/projectSteps.js (04 §2.18.2, §3.8): what a project's page, its
// settings and New tracker's project step read and change.
//
// - the steps in order with their linked state worked out (`Linked to Run ·
//   14.1 of 20 km`; a link to a tracker that is gone or has no goal is
//   broken), and the line each one prints;
// - the trackers a step can be linked to: a goal, not archived, not a
//   project, kept where the project is kept (the leak rule);
// - the draft edits the settings page and New tracker make before one Save
//   (add, rename, remove and put back, move, link and unlink);
// - the finish-by line and the pace.
//
// A linked step never carries `done` (its completion is the linked tracker's
// goal, derived, never stored); every edit here keeps that so.
//
// The stored dates (`doneAt`, `dueDate`, `startDate`, `targetDate`) are read
// as `new Date(x)` reads them: a string as `JSDate.parse` reads it, a number
// or a boolean as milliseconds, a list through its text (`stamp(_:)`).

/// The state a step's row draws (projectSteps.js#stepsModel `state`).
public enum StepState: String, Sendable, CaseIterable {
    case done, todo, linked, broken
}

/// One row of a project's steps: the resolved step, the line under its
/// title and the state it draws (JS `{ ...m, note, state }`).
public struct StepRow: Sendable, Hashable {
    public var resolved: ResolvedMilestone
    public var note: String
    public var state: StepState

    public init(resolved: ResolvedMilestone, note: String, state: StepState) {
        self.resolved = resolved
        self.note = note
        self.state = state
    }
}

/// projectSteps.js#stepsModel: the steps in the order they are drawn, and
/// the counts the head reads.
public struct StepsModel: Sendable, Hashable {
    public var rows: [StepRow]
    public var done: Int
    public var total: Int

    public init(rows: [StepRow], done: Int, total: Int) {
        self.rows = rows
        self.done = done
        self.total = total
    }
}

/// A tracker a step can be linked to (projectSteps.js#linkCandidates):
/// `goal` is its Goal row in words (`20 km a week`), `""` when it has none.
public struct LinkCandidate: Sendable, Hashable {
    public var uri: String
    public var name: String
    public var goal: String
    /// The tracker's `color` as stored, when it is a string.
    public var color: String?
    public var tracker: TrackerRef

    public init(uri: String, name: String, goal: String, color: String?, tracker: TrackerRef) {
        self.uri = uri
        self.name = name
        self.goal = goal
        self.color = color
        self.tracker = tracker
    }
}

/// A draft step's `trackerUri`, in the three states the JS keeps apart:
/// absent (`.unchanged`: a settings Save keeps the stored link, or none), a
/// URI (`.linked`), or an explicit `null` (`.unlinked`: a settings Save
/// unlinks the stored step, trackerForm.mergeMilestones).
public enum StepLink: Sendable, Hashable {
    case unchanged
    case linked(String)
    case unlinked

    /// The URI when linked. JS `m.trackerUri` where it is read as truthy:
    /// an empty URI is no link.
    public var uri: String? {
        if case .linked(let uri) = self, !uri.isEmpty { return uri }
        return nil
    }
}

/// One step of the draft the settings page and New tracker edit before a
/// Save (`{ id, title, done?, doneAt?, trackerUri?, ... }` in the JS).
///
/// `rest` holds every other key the row carries (`order`, `weight`,
/// `dueDate`, what this app does not know), and a `done` that is no bool
/// or a `doneAt` that is no string, as they were.
public struct StepDraft: Sendable, Hashable, JSONConvertible {
    public var id: String
    public var title: String
    public var done: Bool?
    public var doneAt: String?
    public var link: StepLink
    public var rest: JSONObject

    public init(id: String, title: String = "", done: Bool? = nil, doneAt: String? = nil, link: StepLink = .unchanged,
                rest: JSONObject = [:]) {
        self.id = id
        self.title = title
        self.done = done
        self.doneAt = doneAt
        self.link = link
        self.rest = rest
    }

    /// A draft row as the JS holds it. `id` is the row's `id` as text
    /// (`String(x)`; `""` when it has none, which the JS's `m.id === id`
    /// would match with no id at all); `title` is `String(title ?? '')`, as
    /// every reader of a draft takes it; a `trackerUri` that is neither a
    /// string nor `null` stays in `rest`.
    public init(row: JSONObject) {
        var rest = row
        let id = rest.removeValue(forKey: "id")
        let title = rest.removeValue(forKey: "title")
        self.id = id.map { $0.isNull ? "null" : jsString($0) } ?? ""
        self.title = title.map { $0.isNull ? "" : jsString($0) } ?? ""
        done = rest["done"]?.boolValue
        if done != nil { rest["done"] = nil }
        doneAt = rest["doneAt"]?.stringValue
        if doneAt != nil { rest["doneAt"] = nil }
        switch rest.removeValue(forKey: "trackerUri") {
        case nil: link = .unchanged
        case .null?: link = .unlinked
        case .string(let uri)?: link = .linked(uri)
        case let other?:
            link = .unchanged
            rest["trackerUri"] = other
        }
        self.rest = rest
    }

    /// The row as the JS holds it: `rest`, then `id`, `title`, `done` and
    /// `doneAt` when set, and `trackerUri` as a URI or `null` (left out
    /// when unchanged).
    public var row: JSONObject {
        var out = rest
        out["id"] = .string(id)
        out["title"] = .string(title)
        if let done { out["done"] = .bool(done) }
        if let doneAt { out["doneAt"] = .string(doneAt) }
        switch link {
        case .unchanged: break
        case .linked(let uri): out["trackerUri"] = .string(uri)
        case .unlinked: out["trackerUri"] = .null
        }
        return out
    }

    public init?(json: JSONValue) {
        guard let row = json.objectValue else { return nil }
        self.init(row: row)
    }

    public var json: JSONValue {
        .object(row)
    }
}

/// projectSteps.js in one time zone and locale.
public struct ProjectSteps: Sendable {
    /// The project reader. Hand on the app's one model, so its warn-once
    /// state is shared (`ProjectModel.missingLinkCtx`).
    public let project: ProjectModel
    /// Date words in `project.cal`'s zone.
    public let words: DateWords
    public let dates: Dates
    /// The Goal row's words (`goalRowWords`) and the run-out.
    public let page: TrackerPage
    public let pace: Pace

    public static let maxSteps = 100, titleMax = 200, titleMaxBytes = 400

    public init(project: ProjectModel, locale: Locale) {
        self.project = project
        dates = Dates(cal: project.cal, locale: locale)
        words = dates.words
        page = TrackerPage(cal: project.cal, locale: locale)
        pace = Pace(cal: project.cal)
    }

    public init(cal: JSCalendar, locale: Locale, log: LogSink = .silent) {
        self.init(project: ProjectModel(cal: cal, log: log), locale: locale)
    }

    public var cal: JSCalendar { project.cal }

    // MARK: - Titles and links

    /// projectSteps.js#clampStepTitle: a step's title held to both of the
    /// lexicon's limits, trimmed: 200 grapheme clusters and 400 UTF-8 bytes
    /// (about 133 CJK characters), cut between clusters. A title over either
    /// would make the PDS refuse the whole project record.
    public static func clampStepTitle(_ s: String?) -> String {
        JSText.trim(JSText.clampText(JSText.trim(s ?? ""), graphemes: titleMax, bytes: titleMaxBytes))
    }

    /// projectSteps.js#canLinkFrom: can a record kept in `dest` (a space
    /// URI, or nil for the public repo) name `uri`? A public project names
    /// only public trackers; a project in a space names public ones and its
    /// own space's. An empty `dest` is the public repo.
    public static func canLinkFrom(_ dest: String?, _ uri: String) -> Bool {
        guard let target = SpaceURI.spaceOf(uri) else { return true }
        guard let dest, !dest.isEmpty else { return false }
        return JSText.utf8Equal(target, dest)
    }

    /// projectSteps.js#linkCandidates: the trackers a step can be linked
    /// to, by name (`localeCompare`): a goal to meet, not archived, not a
    /// project, not the project itself, kept where the project is kept.
    public func linkCandidates(_ t: [TrackerRef], projectUri: String? = nil, space: String? = nil) -> [LinkCandidate] {
        t.filter { tracker in
            !(projectUri.map { JSText.utf8Equal(tracker.uri, $0) } ?? false) && tracker.substrate != .project
                && !tracker.tracker.isArchived && tracker.hasActiveGoal && Self.canLinkFrom(space, tracker.uri)
        }
        .map { tracker in
            LinkCandidate(uri: tracker.uri, name: jsTruthyText(tracker.value["name"]) ?? "Untitled",
                          goal: page.goalRowWords(tracker) ?? "", color: tracker.value["color"]?.stringValue, tracker: tracker)
        }
        .stableSorted { jsLocaleCompare($0.name, $1.name) < 0 }
    }

    // MARK: - A step's line

    /// projectSteps.js#goalWords: the goal engine's label as a step's line
    /// reads it, `14.1 / 20 km` as `14.1 of 20 km` and `13 day streak` as
    /// `13-day streak`. Trimmed, then the two replacements, each at its
    /// first place only:
    /// - `/^(\S+) \/ (\S+)/` → `$1 of $2`;
    /// - `/\b(\d+) (day|week|month) streak\b/` → `$1-$2 streak`, where `\d`
    ///   is an ASCII digit and `\b` stands between an ASCII word character
    ///   (`[A-Za-z0-9_]`) and anything else.
    static func goalWords(_ label: String?) -> String {
        var s = Array(JSText.trim(label ?? "").unicodeScalars)
        let space: Unicode.Scalar = " "

        // /^(\S+) \/ (\S+)/: the run of non-space at the start, " / ", and
        // the run after it.
        var i = 0
        while i < s.count, !JSText.isWhitespace(s[i]) { i += 1 }
        // The match keeps both runs as they are, so only " / " changes.
        if i > 0, i + 3 < s.count, s[i] == space, s[i + 1] == "/", s[i + 2] == space, !JSText.isWhitespace(s[i + 3]) {
            s = Array(s[0..<i]) + Array(" of ".unicodeScalars) + Array(s[(i + 3)...])
        }

        // /\b(\d+) (day|week|month) streak\b/, its leftmost match.
        func isDigit(_ c: Unicode.Scalar) -> Bool { c.value >= 0x30 && c.value <= 0x39 }
        func isWord(_ c: Unicode.Scalar) -> Bool {
            isDigit(c) || (c.value >= 0x41 && c.value <= 0x5A) || (c.value >= 0x61 && c.value <= 0x7A) || c == "_"
        }
        func has(_ word: String, at k: Int) -> Bool {
            let w = Array(word.unicodeScalars)
            return k + w.count <= s.count && Array(s[k..<(k + w.count)]) == w
        }
        var start = 0
        while start < s.count {
            defer { start += 1 }
            // \b before a digit: the start, or no word character before it.
            guard isDigit(s[start]), start == 0 || !isWord(s[start - 1]) else { continue }
            var k = start
            while k < s.count, isDigit(s[k]) { k += 1 }
            guard k < s.count, s[k] == space else { continue }
            guard let unit = ["day", "week", "month"].first(where: { has($0, at: k + 1) }) else { continue }
            let after = k + 1 + unit.unicodeScalars.count
            guard has(" streak", at: after) else { continue }
            let end = after + 7
            // \b after the `k` of streak: the end, or no word character.
            guard end == s.count || !isWord(s[end]) else { continue }
            let replaced = Array(s[start..<k]) + Array("-\(unit) streak".unicodeScalars)
            s = Array(s[0..<start]) + replaced + Array(s[end...])
            break
        }
        var out = String.UnicodeScalarView()
        out.append(contentsOf: s)
        return String(out)
    }

    /// projectSteps.js#linkedLine: a linked step's line, `Linked to Run ·
    /// 14.1 of 20 km`, or `Done · linked to Meditate · 13-day streak` once
    /// its goal is met; why the link is broken or still loading
    /// (`ProjectModel.linkedNote`) when it cannot say.
    public static func linkedLine(_ m: ResolvedMilestone, trackers: [TrackerRef]) -> String {
        let linked = m.trackerUri.flatMap { uri in trackers.first { JSText.utf8Equal($0.uri, uri) } }
        guard m.linked, let linked, !m.indeterminate, !m.broken else { return ProjectModel.linkedNote(m, trackers: trackers) }
        let line = ["Linked to \(jsTruthyText(linked.value["name"]) ?? "a tracker")", goalWords(m.goalStatus?.label)]
            .filter { !$0.isEmpty }.joined(separator: " · ")
        return m.done ? "Done · " + lowerFirst(line) : line
    }

    /// projectSteps.js#stepNote: the line a step prints under its title: a
    /// linked step's line (or why its link is broken), else `Done 15 Oct`,
    /// else `Due 27 Oct`, else `""`.
    public func stepNote(_ m: ResolvedMilestone, trackers: [TrackerRef]) -> String {
        if m.linked { return Self.linkedLine(m, trackers: trackers) }
        let raw = m.milestone.raw
        if m.done, let doneAt = Self.stamp(raw["doneAt"]) { return "Done \(dates.shortDate(dates.isoToDate(doneAt)))" }
        if let dueDate = Self.stamp(raw["dueDate"]) { return "Due \(dates.shortDate(dates.isoToDate(dueDate)))" }
        return ""
    }

    // MARK: - The steps, the finish and the pace

    /// projectSteps.js#stepsModel: a project's steps in the order they are
    /// drawn (`ProjectModel.stepsInOrder`), each with its line and its
    /// state, and the counts the head reads.
    ///
    /// A linked goal is judged at `ctx.now`; without one the JS's goal
    /// engine reads its own clock, which is `now` here.
    public func stepsModel(_ p: TrackerRef, ctx: ProjectContext, now: Date) -> StepsModel {
        let resolved = project.resolveMilestones(p, trackers: ctx.trackers, entriesByTracker: ctx.entriesByTracker, now: ctx.now ?? now)
        let rows = ProjectModel.stepsInOrder(resolved).map { m in
            let state: StepState = m.linked ? (m.broken ? .broken : m.done ? .done : .linked) : m.done ? .done : .todo
            return StepRow(resolved: m, note: stepNote(m, trackers: ctx.trackers), state: state)
        }
        return StepsModel(rows: rows, done: rows.filter(\.resolved.done).count, total: rows.count)
    }

    /// projectSteps.js#stepsMeta: `5 of 9`, or `""` with no steps.
    public static func stepsMeta(_ m: StepsModel?) -> String {
        guard let m, m.total != 0 else { return "" }
        return "\(m.done) of \(m.total)"
    }

    /// projectSteps.js#finishByWords: the finish-by row, `28 Nov · 6 weeks
    /// left`, or `Not set`.
    public func finishByWords(_ p: TrackerRef, now: Date) -> (value: String, set: Bool) {
        guard let td = Self.stamp(p.value["targetDate"]) else { return ("Not set", false) }
        let left = page.goalText.runOut(td, now: now)
        return ([dates.shortDate(dates.isoToDate(td)), left].filter { !$0.isEmpty }.joined(separator: " · "), true)
    }

    /// projectSteps.js#paceLine: the pace against the finish-by date, `On
    /// pace for 28 Nov.` or `Behind the pace for 28 Nov.` (the share done
    /// against the share of time gone), `Past 28 Nov, with steps to go.`
    /// once that date has gone; `""` without a start and a finish, with no
    /// steps, while a linked goal cannot be told, or once every step is done.
    ///
    /// The JS hands `projectProgress` no moment (its goal engine reads its
    /// own clock) and `projectPace` this `now`; here both read `now`, and
    /// `ctx.now` is not read, as the JS does not read it.
    public func paceLine(_ p: TrackerRef, ctx: ProjectContext, now: Date) -> String {
        guard let start = Self.stamp(p.value["startDate"]), let td = Self.stamp(p.value["targetDate"]) else { return "" }
        let progress = project.projectProgress(p, trackers: ctx.trackers, entriesByTracker: ctx.entriesByTracker, now: now)
        // !p.total || p.indeterminate || p.percent >= 1
        guard progress.total != 0, !progress.total.isNaN, !progress.indeterminate, !(progress.percent >= 1) else { return "" }
        let paced = pace.projectPace(startDate: start, targetDate: td, actualPct: progress.percent, today: now)
        guard paced.hasPace else { return "" }
        let when = dates.shortDate(dates.isoToDate(td))
        if let end = JSDate.parse(td, cal: cal), JSTime.ms(end) < JSTime.ms(now) { return "Past \(when), with steps to go." }
        return paced.onPace == true ? "On pace for \(when)." : "Behind the pace for \(when)."
    }

    // MARK: - The draft (settings, New tracker)

    /// projectSteps.js#addStep: a step at the end, unless the draft holds
    /// `maxSteps` already. A blank title is fine in a draft: it is named
    /// before saving. A linked step carries no `done`; a manual one starts
    /// not done.
    public static func addStep(_ s: [StepDraft], id: String, title: String = "", trackerUri: String? = nil) -> [StepDraft] {
        guard s.count < maxSteps else { return s }
        if let uri = trackerUri, !uri.isEmpty { return s + [StepDraft(id: id, title: title, link: .linked(uri))] }
        return s + [StepDraft(id: id, title: title, done: false)]
    }

    /// projectSteps.js#renameStep: every step with this id renamed to the
    /// raw words held to the title's limits (trimmed only when saved).
    public static func renameStep(_ s: [StepDraft], id: String, title: String?) -> [StepDraft] {
        s.map { m in
            guard JSText.utf8Equal(m.id, id) else { return m }
            var m = m
            m.title = JSText.clampText(title ?? "", graphemes: titleMax, bytes: titleMaxBytes)
            return m
        }
    }

    /// projectSteps.js#removeStep: the draft without the step (every step
    /// with its id), the first one removed, and its place, so it can be put
    /// back; the draft as it was, nil and -1 when no step has the id.
    public static func removeStep(_ s: [StepDraft], id: String) -> (steps: [StepDraft], removed: StepDraft?, index: Int) {
        guard let index = s.firstIndex(where: { JSText.utf8Equal($0.id, id) }) else { return (s, nil, -1) }
        return (s.filter { !JSText.utf8Equal($0.id, id) }, s[index], index)
    }

    /// projectSteps.js#restoreStep: a removed step put back where it was
    /// (held to the draft's ends; no index, or a negative one, is the end),
    /// unless a step with its id is there already.
    public static func restoreStep(_ s: [StepDraft], removed: StepDraft?, index: Int?) -> [StepDraft] {
        guard let removed, !s.contains(where: { JSText.utf8Equal($0.id, removed.id) }) else { return s }
        let wanted = index.flatMap { $0 >= 0 ? $0 : nil } ?? s.count
        let at = max(0, min(s.count, wanted))
        var out = s
        out.insert(removed, at: at)
        return out
    }

    /// projectSteps.js#moveStep: the step with this id swapped with its
    /// neighbour, up (`dir` -1) or down (+1); the draft as it was at an end
    /// or when no step has the id.
    public static func moveStep(_ s: [StepDraft], id: String, dir: Int) -> [StepDraft] {
        guard let i = s.firstIndex(where: { JSText.utf8Equal($0.id, id) }) else { return s }
        let (j, overflow) = i.addingReportingOverflow(dir)
        guard !overflow, j >= 0, j < s.count else { return s }
        var out = s
        out.swapAt(i, j)
        return out
    }

    /// projectSteps.js#linkStep: every step with this id linked to a
    /// tracker (it finishes when that goal is met, so it loses any `done`
    /// and `doneAt`, and keeps its title only when that has words), or,
    /// with no URI or an empty one, unlinked: a step you tick, not done,
    /// with a link of `null`, which tells a settings Save to unlink the
    /// stored step.
    public static func linkStep(_ s: [StepDraft], id: String, trackerUri: String?) -> [StepDraft] {
        s.map { m in
            guard JSText.utf8Equal(m.id, id) else { return m }
            var m = m
            if let uri = trackerUri, !uri.isEmpty {
                m.done = nil
                m.doneAt = nil
                m.rest["done"] = nil
                m.rest["doneAt"] = nil
                m.rest["trackerUri"] = nil
                m.link = .linked(uri)
                if clampStepTitle(m.title).isEmpty { m.title = "" }
            } else {
                m.rest["trackerUri"] = nil
                m.rest["done"] = nil
                m.link = .unlinked
                m.done = false
            }
            return m
        }
    }

    /// projectSteps.js#linkedTitle: a linked step's title when it has none,
    /// the tracker's goal worded (`Run 20 km a week`), so a step never saves
    /// as "Milestone".
    public static func linkedTitle(_ c: LinkCandidate?) -> String {
        guard let c else { return "" }
        return [c.name, c.goal.isEmpty ? "" : lowerFirst(c.goal)].filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// projectSteps.js#untitled: is a step's title blank where it would
    /// save as a placeholder? A linked step may be blank.
    public static func untitled(_ s: StepDraft) -> Bool {
        // A `trackerUri` that is no string is kept in `rest`, and is a link
        // to the JS when truthy.
        clampStepTitle(s.title).isEmpty && s.link.uri == nil && !jsTruthy(s.rest["trackerUri"])
    }

    // MARK: - Helpers

    /// JS `s.charAt(0).toLowerCase() + s.slice(1)`: the first UTF-16 unit
    /// lowered. Half of a surrogate pair lowers to itself, so a first
    /// character outside the BMP is left as it is.
    static func lowerFirst(_ s: String) -> String {
        guard let first = s.unicodeScalars.first, first.value <= 0xFFFF else { return s }
        return JSText.lowercased(String(first)) + String(s.unicodeScalars.dropFirst())
    }

    /// A stored date as text `JSDate.parse` reads at the moment JS `new
    /// Date(x)` reads, or nil when the value is falsy (the JS's `if (x)`).
    /// A string is itself; a number or a boolean is milliseconds, written as
    /// `toISOString()` writes the moment (a number past what a Date holds is
    /// text no date has, and one past the year 9999 is written in a form
    /// `JSDate.parse` does not read, where the JS has a date); a list is its
    /// `String(x)`; an object is text that is no date.
    static func stamp(_ x: JSONValue?) -> String? {
        guard let x, jsTruthy(x) else { return nil }
        switch x {
        case .string(let text): return text
        case .array: return jsString(x)
        case .int, .double, .bool:
            let ms = jsNumber(x)
            guard ms.isFinite, abs(ms) <= JSTime.maxMs else { return "Invalid Date" }
            return ISOTime.string(JSTime.date(ms: ms.rounded(.towardZero) + 0))
        case .object, .null: return "Invalid Date"
        }
    }
}
