// A project's steps (docs/ios/port/04-utils-core.md §1.17, §2.18.2, §3.8;
// `src/utils/projectSteps.js`): the steps in order with the line each one
// prints, the trackers a step can be linked to, the finish-by line and the
// pace, and the draft edits the settings page and New tracker make before one
// Save. A linked step never carries `done`; every edit here keeps that so.
//
// THE CLOCK. `stepsModel` takes `now` for the linked goals where the JS falls
// back to the real clock; `ctx.now`, when set, wins, as in the JS.
//
// THE PACE. A stored start or finish-by that doesn't parse gives no pace (04
// §2.15), where the JS prints "Behind the pace for …" from a NaN share.

import Foundation

public enum StepState: String, Sendable, Hashable { case done, todo, linked, broken }

/// A step as its page draws it.
public struct StepRow: Sendable, Hashable {
    public var resolved: ResolvedMilestone
    /// The line under its title, `""` for none.
    public var note: String
    public var state: StepState

    public init(resolved: ResolvedMilestone, note: String, state: StepState) {
        self.resolved = resolved
        self.note = note
        self.state = state
    }
}

/// The steps in order and the counts the head reads.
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

/// A tracker a step can be linked to.
public struct LinkCandidate: Sendable, Hashable, Identifiable {
    public var uri: String
    public var name: String
    /// Its goal in words, "20 km a week".
    public var goal: String
    public var color: String?
    public var tracker: TrackerRef

    public var id: String { uri }

    public init(uri: String, name: String, goal: String, color: String?, tracker: TrackerRef) {
        self.uri = uri
        self.name = name
        self.goal = goal
        self.color = color
        self.tracker = tracker
    }
}

/// A draft step's link: `unlinked` (the JS's `trackerUri: null`) tells a Save
/// to unlink the stored step, `unchanged` (no key) leaves it as it was.
public enum StepLink: Sendable, Hashable {
    case unchanged, linked(String), unlinked

    /// The tracker it names; nil for neither, or an empty one.
    public var uri: String? {
        if case .linked(let uri) = self, !uri.isEmpty { return uri }
        return nil
    }
}

/// A step in a draft; `rest` keeps the stored step's other keys.
public struct StepDraft: Sendable, Hashable, Identifiable {
    public var id: String
    public var title: String
    /// nil on a linked step, which never carries one.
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
}

public struct ProjectSteps: Sendable {
    public let project: ProjectModel
    public let words: DateWords
    public let dates: Dates

    public init(project: ProjectModel, words: DateWords, dates: Dates) {
        self.project = project
        self.words = words
        self.dates = dates
    }

    /// `MAX_STEPS`: the most steps a project holds.
    public static let maxSteps = 100
    /// `STEP_TITLE_MAX`, `STEP_TITLE_MAX_BYTES`: a title's graphemes and its
    /// UTF-8 bytes (about 133 CJK characters).
    public static let titleMax = 200
    public static let titleMaxBytes = 400

    private static func clamp(_ s: String) -> String { JSText.clampText(s, graphemes: titleMax, bytes: titleMaxBytes) }

    /// `clampStepTitle(s)`: a title held to both of the lexicon's limits,
    /// trimmed: one over either would make the PDS refuse the whole project.
    public static func clampStepTitle(_ s: String?) -> String {
        JSText.trim(clamp(JSText.trim(s ?? "")))
    }

    // MARK: Linking

    /// `canLinkFrom(dest, uri)`: can a record kept in `dest` (a space, or nil
    /// for the public repo) name `uri`? The leak rule: a public project names
    /// only public trackers.
    public static func canLinkFrom(_ dest: String?, _ uri: String) -> Bool {
        guard let target = SpaceURI.spaceOf(uri), !target.isEmpty else { return true }
        return JSText.utf8Equal(target, dest ?? "")
    }

    /// `linkCandidates(trackers, { projectUri, space })`: the trackers a step
    /// can be linked to, by name: a goal to meet, not archived, not a project,
    /// kept where the project is.
    public func linkCandidates(_ trackers: [TrackerRef], projectUri: String?, space: String?, now: Date) -> [LinkCandidate] {
        trackers.compactMap { t -> LinkCandidate? in
            guard projectUri.map({ JSText.utf8Equal($0, t.uri) }) != true, t.substrate != .project,
                  !jsTruthy(t.value["archivedAt"]), t.hasActiveGoal, Self.canLinkFrom(space, t.uri) else { return nil }
            let name = Connections.text(t.value["name"])
            let goal = TrackerPage.goalRowWords(t, now: now, cal: dates.cal, locale: words.locale,
                                                viewer: project.engine.viewer) ?? ""
            return LinkCandidate(uri: t.uri, name: name.isEmpty ? "Untitled" : name, goal: goal,
                                 color: t.value["color"]?.stringValue, tracker: t)
        }
        .stableSorted { jsLocaleCompare($0.name, $1.name) < 0 }
    }

    // MARK: The lines

    /// `goalWords(label)`: the engine's "14.1 / 20 km" and "13 day streak" as
    /// the app reads them, "14.1 of 20 km" and "13-day streak". A figure may
    /// hold a space of its own ("1 000 / 2 000 km" in some locales), which
    /// the JS's `/^(\S+) \/ (\S+)/` leaves alone.
    static func goalWords(_ label: String?) -> String {
        var s = Array(JSText.trim(label ?? "").unicodeScalars)
        if let gap = s.firstIndex(where: JSText.isWhitespace), gap > 0, gap + 3 < s.count,
           s[gap] == " ", s[gap + 1] == "/", s[gap + 2] == " ", !JSText.isWhitespace(s[gap + 3]) {
            s.replaceSubrange(gap ..< gap + 3, with: Array(" of ".unicodeScalars))
        }
        func digit(_ u: Unicode.Scalar) -> Bool { ("0" ... "9").contains(u) }
        /// JS `\w`.
        func word(_ u: Unicode.Scalar) -> Bool { digit(u) || ("a" ... "z").contains(u) || ("A" ... "Z").contains(u) || u == "_" }
        let tails = ["day", "week", "month"].map { Array(" \($0) streak".unicodeScalars) }
        for i in s.indices where digit(s[i]) && (i == 0 || !word(s[i - 1])) {
            let end = s[i...].firstIndex { !digit($0) } ?? s.count
            for tail in tails where s[end...].starts(with: tail) {
                let after = end + tail.count
                if after < s.count, word(s[after]) { continue }
                s[end] = "-"
                return text(s)
            }
        }
        return text(s)
    }

    private static func text(_ s: [Unicode.Scalar]) -> String {
        var out = String.UnicodeScalarView()
        out.append(contentsOf: s)
        return String(out)
    }

    /// A line's first character lowered (`charAt(0).toLowerCase()`): one
    /// UTF-16 unit, so an astral letter stays as it is.
    private static func lowerFirst(_ s: String) -> String {
        guard let first = s.unicodeScalars.first, first.value <= 0xFFFF else { return s }
        return GoalText.jsLowerCase(String(first)) + String(Substring(s.unicodeScalars.dropFirst()))
    }

    /// `linkedLine(m, trackers)`: "Linked to Run · 14.1 of 20 km", "Done ·
    /// linked to Meditate · 13-day streak" once its goal is met, or why the
    /// link is broken or still loading.
    public static func linkedLine(_ m: ResolvedMilestone, trackers: [TrackerRef]) -> String {
        guard m.linked, !m.indeterminate, !m.broken, let linked = ProjectModel.linkedTracker(m.milestone, trackers) else {
            return ProjectModel.linkedNote(m, trackers: trackers)
        }
        let goal = goalWords(m.goalStatus?.label)
        let line = "Linked to \(ProjectModel.linkedName(linked))\(goal.isEmpty ? "" : " · \(goal)")"
        return m.done ? "Done · \(lowerFirst(line))" : line
    }

    /// `shortDate(isoToDate(x))` over a raw stored date.
    private func dayWords(_ raw: JSONValue?) -> String {
        GoalText.jsNewDate(raw, cal: dates.cal).map { dates.shortDate(dates.dayKey($0)) } ?? ""
    }

    /// `stepNote(m, trackers)`: the line under a step's title: its link's,
    /// else "Done Oct 15", else "Due Oct 27", else `""`.
    public func stepNote(_ m: ResolvedMilestone, trackers: [TrackerRef]) -> String {
        if m.linked { return Self.linkedLine(m, trackers: trackers) }
        let step = m.milestone.raw
        if m.done, jsTruthy(step["doneAt"]) { return "Done \(dayWords(step["doneAt"]))" }
        return jsTruthy(step["dueDate"]) ? "Due \(dayWords(step["dueDate"]))" : ""
    }

    /// `stepsModel(project, ctx)`: the steps in order, each with its line and
    /// its state, and the counts the head reads. The store's moves read the
    /// same order (`ProjectModel.stepsInOrder`).
    public func stepsModel(_ p: TrackerRef, ctx: ProjectContext, now: Date) -> StepsModel {
        let steps = project.resolveMilestones(p, trackers: ctx.trackers, entriesByTracker: ctx.entriesByTracker,
                                              now: ctx.now ?? now, partsState: ctx.partsState)
        let rows = ProjectModel.stepsInOrder(steps) { $0.milestone.raw["order"] }.map { m in
            StepRow(resolved: m, note: stepNote(m, trackers: ctx.trackers),
                    state: m.linked && m.broken ? .broken : m.done ? .done : m.linked ? .linked : .todo)
        }
        return StepsModel(rows: rows, done: rows.count(where: \.resolved.done), total: rows.count)
    }

    /// `stepsMeta(model)`: "5 of 9", `""` with no steps.
    public static func stepsMeta(_ m: StepsModel?) -> String {
        guard let m, m.total > 0 else { return "" }
        return "\(m.done) of \(m.total)"
    }

    /// `finishByWords(project, now)`: the finish-by row, "Nov 28 · 6 weeks
    /// left", or "Not set".
    public func finishByWords(_ p: TrackerRef, now: Date) -> (value: String, set: Bool) {
        let target = p.value["targetDate"]
        guard jsTruthy(target) else { return ("Not set", false) }
        let left = GoalText.runOut(raw: target, now: now, cal: dates.cal)
        return ([dayWords(target), left].filter { !$0.isEmpty }.joined(separator: " · "), true)
    }

    /// `paceLine(project, ctx, now)`: "On pace for Nov 28." or "Behind the
    /// pace for Nov 28.", the share done against the share of time gone;
    /// `""` without a start and a finish, or once every step is done.
    public func paceLine(_ p: TrackerRef, ctx: ProjectContext, now: Date) -> String {
        let cal = dates.cal
        guard jsTruthy(p.value["startDate"]), jsTruthy(p.value["targetDate"]),
              let start = GoalText.jsNewDate(p.value["startDate"], cal: cal),
              let target = GoalText.jsNewDate(p.value["targetDate"], cal: cal) else { return "" }
        let progress = project.projectProgress(p, trackers: ctx.trackers, entriesByTracker: ctx.entriesByTracker,
                                               now: now, partsState: ctx.partsState)
        if progress.total == 0 || progress.indeterminate || progress.percent >= 1 { return "" }
        let when = dates.shortDate(dates.dayKey(target))
        if JSEpoch.ms(target) < JSEpoch.ms(now) { return "Past \(when), with steps to go." }
        let pace = Pace(cal: cal).projectPace(startDate: start, targetDate: target, actualPct: progress.percent, today: now)
        return pace.onPace == true ? "On pace for \(when)." : "Behind the pace for \(when)."
    }

    // MARK: The draft

    private static func index(_ steps: [StepDraft], _ id: String) -> Int? {
        steps.firstIndex { JSText.utf8Equal($0.id, id) }
    }

    /// `addStep(steps, { id, title, trackerUri })`: a step at the end (a blank
    /// title is fine in a draft); unchanged at `maxSteps`.
    public static func addStep(_ s: [StepDraft], id: String, title: String = "", trackerUri: String? = nil) -> [StepDraft] {
        guard s.count < maxSteps else { return s }
        guard let trackerUri, !trackerUri.isEmpty else { return s + [StepDraft(id: id, title: title, done: false)] }
        return s + [StepDraft(id: id, title: title, link: .linked(trackerUri))]
    }

    /// `renameStep(steps, id, title)`: the words as typed, held to the
    /// limits; trimmed when saved.
    public static func renameStep(_ s: [StepDraft], id: String, title: String?) -> [StepDraft] {
        edit(s, id) { $0.title = clamp(title ?? "") }
    }

    /// `removeStep(steps, id)`: the step taken out, and where it was, so it
    /// can be put back (-1 when it isn't there).
    public static func removeStep(_ s: [StepDraft], id: String) -> (steps: [StepDraft], removed: StepDraft?, index: Int) {
        guard let i = index(s, id) else { return (s, nil, -1) }
        return (s.filter { !JSText.utf8Equal($0.id, id) }, s[i], i)
    }

    /// `restoreStep(steps, removed, index)`: a removed step put back where it
    /// was, or at the end, unless it is there already.
    public static func restoreStep(_ s: [StepDraft], removed: StepDraft?, index at: Int?) -> [StepDraft] {
        guard let removed, index(s, removed.id) == nil else { return s }
        var out = s
        out.insert(removed, at: at.map { $0 >= 0 ? min($0, s.count) : s.count } ?? s.count)
        return out
    }

    /// `moveStep(steps, id, dir)`: one step up (-1) or down (1); unchanged at
    /// an end.
    public static func moveStep(_ s: [StepDraft], id: String, dir: Int) -> [StepDraft] {
        guard let i = index(s, id), s.indices.contains(i + dir) else { return s }
        var out = s
        out.swapAt(i, i + dir)
        return out
    }

    /// `linkStep(steps, id, trackerUri)`: linked, a step finishes when that
    /// goal is met, so it loses any `done` it had; unlinked with `""`, it is
    /// one you tick, not done.
    public static func linkStep(_ s: [StepDraft], id: String, trackerUri: String?) -> [StepDraft] {
        edit(s, id) { m in
            guard let trackerUri, !trackerUri.isEmpty else {
                m.link = .unlinked
                m.done = false
                return
            }
            m.link = .linked(trackerUri)
            m.done = nil
            m.doneAt = nil
            if clampStepTitle(m.title).isEmpty { m.title = "" }
        }
    }

    private static func edit(_ s: [StepDraft], _ id: String, _ change: (inout StepDraft) -> Void) -> [StepDraft] {
        var out = s
        for i in out.indices where JSText.utf8Equal(out[i].id, id) { change(&out[i]) }
        return out
    }

    /// `linkedTitle(candidate)`: a linked step's title when it has none: the
    /// tracker and its goal, "Run 20 km a week".
    public static func linkedTitle(_ c: LinkCandidate?) -> String {
        guard let c else { return "" }
        return [c.name, lowerFirst(c.goal)].filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// `untitled(m)`: is its title blank where it would save as a
    /// placeholder? A linked step may be blank.
    public static func untitled(_ s: StepDraft) -> Bool {
        clampStepTitle(s.title).isEmpty && s.link.uri == nil
    }
}
