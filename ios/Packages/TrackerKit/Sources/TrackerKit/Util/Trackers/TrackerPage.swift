// A tracker's page (docs/ios/port/05-utils-trackers.md §2.5;
// `src/utils/trackerPage.js`). Here: the Goal row's words (2.5.1), which 04's
// `ProjectSteps` lists a step's trackers by; why a record isn't here (2.5.8,
// §5.5; `#missingState`, `#remoteReadFailure`), where a failed load is never
// read as none and only a whole load may say a record is gone; a history
// line's types; and the goal's pace (2.5.14, §5.5.2): the figures it prints
// in, its few words for a check-in's card and the lists, and the page's Pace
// and Checkpoints sections. The rest of the page, by file: `TrackerPageHead`
// (the head's figure and a workout's week), `TrackerPageMetrics` (the tiles,
// and which of them repeat the head), `TrackerPageMonth` (the calendar and
// This week), `TrackerPageHistory` (the lines, the last route, the foot),
// `TrackerPageWords` (who sees it, what asks for it, someone else's) and
// `TrackerPageReader` (what they all read an entry through).

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

/// The store's own fields a screen reads an absence from (02): `loadedAt` is
/// set only by a load whose every read answered, `settledAt` by any load that
/// came back, partial and failed ones too. A snapshot sets neither.
public struct LoadFacts: Sendable, Hashable {
    /// nil reads as a load still out.
    public var status: LoadStatus?
    public var loadedAt: Date?
    public var settledAt: Date?

    public init(status: LoadStatus?, loadedAt: Date?, settledAt: Date?) {
        self.status = status
        self.loadedAt = loadedAt
        self.settledAt = settledAt
    }
}

/// Why one of your own records is not in the store.
public enum MissingState: String, Sendable, CaseIterable {
    /// The load is still out.
    case wait
    /// A whole load came back without it.
    case gone
    /// Nothing whole has loaded on this device, and it is offline.
    case offline
    /// The load failed, or came back in part.
    case failed
}

/// Why someone else's record didn't come: something answered no, or nothing
/// answered (so Try again can help).
public enum RemoteReadFailure: String, Sendable, CaseIterable { case missing, failed }

/// What fills an entry in, as a line of History says it: "" when you did.
public enum HistoryFlag: String, Sendable, CaseIterable {
    case none = "", automatic = "Automatic", imported = "Imported"
}

/// A stored route ready to draw.
public struct RouteDrawing: Sendable, Hashable {
    /// Google's encoded polyline.
    public var polyline: String
    /// "Route of the run on Saturday, 10.2 km".
    public var label: String
    /// It is kept in the private part (the JS's `private`).
    public var isPrivate: Bool

    public init(polyline: String, label: String, isPrivate: Bool) {
        self.polyline = polyline
        self.label = label
        self.isPrivate = isPrivate
    }
}

/// One line of a tracker's history (§2.5.6). `TrackerPage.historyItems`
/// makes them; `EntryActions` reads one's day.
public struct HistoryItem: Sendable, Hashable, Identifiable {
    /// The entry's rkey, else its day.
    public var id: String
    public var entry: EntryRef
    /// "YYYY-MM-DD".
    public var date: String
    /// "Today", "Thu 15".
    public var day: String
    /// The clock time the line shows; "" where the reading carries it.
    public var time: String
    /// The time that tells two entries of a day apart; "" for a number.
    public var at: String
    public var reading: String
    public var title: String
    public var text: String
    public var flag: HistoryFlag
    public var images: [EntryImage]
    public var route: RouteDrawing?

    public init(id: String, entry: EntryRef, date: String, day: String, time: String, at: String, reading: String,
                title: String, text: String, flag: HistoryFlag, images: [EntryImage], route: RouteDrawing? = nil) {
        self.id = id
        self.entry = entry
        self.date = date
        self.day = day
        self.time = time
        self.at = at
        self.reading = reading
        self.title = title
        self.text = text
        self.flag = flag
        self.images = images
        self.route = route
    }
}

/// The goal's figure and its pace, for a line that prints neither (a
/// check-in card's): "15 of 24 books", "7 books behind the pace".
public struct PaceReading: Sendable, Hashable {
    public var figure: String
    /// "" where the pace says nothing: met, or the plan's first day.
    public var pace: String

    public init(figure: String, pace: String) {
        self.figure = figure
        self.pace = pace
    }
}

/// A page's Pace section.
public struct PaceSection: Sendable, Hashable {
    /// The goal's figure, "3 of 10 notes"; "" where the head prints it.
    public var meta: String
    /// The pace, "3 notes behind the pace for Dec 31."; "" where the head
    /// says it.
    public var line: String
    /// At this rate, To get there, Reached.
    public var rows: [GoalPace.PaceRow]
    /// The dates Start again would run between; nil when it isn't offered
    /// (the JS key absent).
    public var again: String?

    public init(meta: String, line: String, rows: [GoalPace.PaceRow], again: String? = nil) {
        self.meta = meta
        self.line = line
        self.rows = rows
        self.again = again
    }
}

/// A page's Checkpoints section: a row each, in the goal's order.
public struct CheckpointsSection: Sendable, Hashable {
    /// The goal's figure where neither the head nor Pace prints it.
    public var meta: String
    public var rows: [GoalPace.CheckpointWords]

    public init(meta: String, rows: [GoalPace.CheckpointWords]) {
        self.meta = meta
        self.rows = rows
    }
}

/// What a tracker's page says of its goal's plan, and what its owner can do
/// there.
public struct GoalPlanSections: Sendable, Hashable {
    public var pace: PaceSection?
    public var checkpoints: CheckpointsSection?
    /// The plan can start again: its date gone by, or a total met early.
    public var restart: Bool
    /// A checkpoint can be added: not met, room for one, none still ahead.
    public var addNext: Bool

    public init(pace: PaceSection?, checkpoints: CheckpointsSection?, restart: Bool, addNext: Bool) {
        self.pace = pace
        self.checkpoints = checkpoints
        self.restart = restart
        self.addNext = addNext
    }
}

public enum TrackerPage {
    /// `goalRowWords(tracker)` (2.5.1): the Goal row's value, the goal in a
    /// few words: "20 km a week", "24 books in all by Dec 31", "No goal" for
    /// an open tracker; nil for a project, which has steps, not a goal.
    public static func goalRowWords(_ t: TrackerRef, now: Date, cal: JSCalendar, locale: Locale,
                                    viewer: UnitsViewer) -> String? {
        if t.substrate == .project { return nil }
        let text = GoalText(cal: cal, locale: locale, words: DateWords(locale: locale, cal: cal), viewer: viewer)
        guard let clause = text.goalClause(t, now: now), !clause.isEmpty else { return "No goal" }
        let words = Units.hasPrefix(clause, "goal ") ? String(clause.dropFirst(5)) : clause
        // A latest-value target says "a day" only when it is a per-day
        // benchmark; a weight to come down to is just "70 kg".
        let daily = Units.isString(t.goal?.raw["type"], "reach") && latestPerDay(t.goal)
        return GoalPace.cap(daily ? "\(words) a day" : words)
    }

    /// `latestPerDay(goal)`: a latest reading climbed to day by day ("8
    /// glasses a day"): it isn't one to come down to, and it counts by the day.
    public static func latestPerDay(_ g: Goal?) -> Bool {
        guard let g = g?.raw, !jsTruthy(g["aggregation"]) || Units.isString(g["aggregation"], "latest"),
              !Units.isString(g["direction"], "decrease") else { return false }
        return Units.isString(g["cadence"]?.objectValue?["frequency"], "daily") || Units.isString(g["period"], "day")
    }

    /// `missingState`: only `.gone` may say the record is not there.
    public static func missingState(_ facts: LoadFacts, online: Bool) -> MissingState {
        if facts.status == .error { return online ? .failed : .offline }
        guard facts.status == .ready else { return .wait }
        if facts.loadedAt != nil { return .gone }
        if !online { return .offline }
        // A load that came back failed or partial proves nothing by absence.
        return facts.settledAt != nil ? .failed : .wait
    }

    /// `sourceName(collection)`: what a connected tracker counts, "your Bluesky
    /// posts", or "another app" for a collection the app can't name. A
    /// check-in's setup says it too.
    public static func sourceName(_ collection: String?) -> String {
        Connections.knownSource(collection).map { "your \($0.name)" } ?? "another app"
    }

    /// The same for a whole connection: "your Bluesky followers", or "records
    /// that name you" (`Connections.isLinked`).
    public static func sourceName(connection: JSONObject?) -> String {
        if let known = Connections.knownSource(of: connection) { return "your \(known.name)" }
        return Connections.isLinked(connection) ? "records that name you" : "another app"
    }

    /// `remoteReadFailure`: someone else's record whose public read threw. An
    /// answer of no is `.missing`: its PDS has no such record, the directory
    /// no such account, the handle resolves to nobody. No answer at all (the
    /// network, a server failing, a page that isn't JSON, a PDS's 404 that
    /// doesn't say the record isn't there) is `.failed`.
    public static func remoteReadFailure(_ error: any Error) -> RemoteReadFailure {
        if let e = error as? XRPCError, e.status == 404, !e.isRecordNotFound { return .failed }
        let (status, message): (Int?, String) = switch error {
        case let e as XRPCError: (e.status, e.message)
        case let e as HTTPStatusError: (e.status, e.message)
        default: (nil, String(describing: error))
        }
        if let answered = [status, statusNamed(in: message)].compactMap(\.self).first(where: { $0 != 0 }) {
            return isTransientStatus(answered) ? .failed : .missing
        }
        switch error {
        case is URLError, is CancellationError, is DecodingError, is OrderedJSON.ParseError: return .failed
        default: return .missing
        }
    }

    /// `/HTTP (\d{3})\b/`: the resolver's errors carry their status in words.
    private static func statusNamed(in message: String) -> Int? {
        var rest = Array(message.utf8)[...]
        let mark = Array("HTTP ".utf8)
        while let found = rest.firstRange(of: mark) {
            rest = rest[found.upperBound...]
            let digits = rest.prefix(3)
            guard digits.count == 3, digits.allSatisfy({ (0x30...0x39).contains($0) }) else { continue }
            if let next = rest.dropFirst(3).first, isWordByte(next) { continue }
            return digits.reduce(0) { $0 * 10 + Int($1 - 0x30) }
        }
        return nil
    }

    /// `\w`, as JS reads it.
    private static func isWordByte(_ b: UInt8) -> Bool {
        switch b {
        case 0x30...0x39, 0x41...0x5A, 0x5F, 0x61...0x7A: true
        default: false
        }
    }
}

// MARK: - The goal's pace (2.5.14)

extension TrackerPage {
    /// `goalFigureWords(tracker, goal)`: the formatter a goal's pace and
    /// checkpoints print in, each figure without its sign ("3 books behind").
    /// A clock's are durations (its rate's period picked in hours), a measured
    /// goal's in the reader's units, a count's in the tracker's nouns ("1
    /// note", "3 matches"), a yes/no's in days; else a free-text figure at the
    /// tracker's places ("10.0 km"), its unit the owner's own word, singular
    /// for one only where the app wrote it. `goal` is `t.goal` for the JS's
    /// default argument; `locale` is the device's (`toLocaleString`).
    public static func goalFigureWords(_ t: TrackerRef, goal: Goal?, locale: Locale,
                                       viewer: UnitsViewer) -> GoalFigureFormatter {
        let sub = t.substrate
        if sub == .time {
            return GoalFigureFormatter(text: { n, _ in DurationText.formatDurationPadded(jsRound(magnitude(n))) },
                                       amount: { magnitude($0) / 3600 })
        }
        let holder = FigureHolder(t)
        if let opts = FigureHelpers.goalFigureOpts(holder, goal: goal?.raw) {
            return GoalFigureFormatter(text: { n, o in
                let real = magnitude(n)
                let printed: String?
                if o.bare || o.trim {
                    var how = opts
                    how.bare = o.bare
                    if o.trim { how.trim = true }
                    printed = Figures.measuredFigure(holder, real, how, viewer: viewer)
                } else {
                    printed = FigureHelpers.measuredChange(holder, from: 0, to: real, opts, viewer: viewer)?.text
                }
                return printed ?? JSFormat.formatNum(real, locale: locale)
            }, amount: { n in
                Figures.recordToDisplay(holder, .double(magnitude(n)), opts, viewer: viewer) ?? magnitude(n)
            })
        }
        let whole = GoalPace.countsWhole(t, goal)
        let counted = Units.isString(goal?.raw["basis"], "count") || sub == .list || sub == .game
        let one: String, many: String, places: Double
        if counted {
            (one, many) = GoalText.countNouns(t)
            places = 0
        } else if sub == .dataset {
            let column = goalColumn(t, goal)
            one = Connections.text(column?["unit"])
            many = one
            places = column.map { Analytics.numberOr0($0["scale"]) } ?? 2
        } else {
            one = Connections.text(t.value["unit"])
            many = one
            places = whole ? 0 : Analytics.numberOr0(t.value["scale"])
        }
        let toggle = sub == .number && t.inputMethod == .toggle
        return GoalFigureFormatter(text: { n, o in
            let p = o.places.map { max(Double($0), whole ? 0 : places) } ?? places
            let k = pow(10, max(0, min(3, p)))
            let real = jsRound(magnitude(n) * k) / k
            let text = if o.places != nil || counted {
                JSFormat.formatNum(real, locale: locale)
            } else if o.trim {
                Readings.fmtShort(real, scale: places, locale: locale, viewer: viewer)
            } else {
                Readings.fmtReal(real, scale: places, locale: locale, viewer: viewer)
            }
            if o.bare { return text }
            var noun = real == 1 ? one : many
            if sub == .number {
                noun = Connections.unitFor(t, real)
                // A yes/no's total counts the days it was done.
                if noun.isEmpty, toggle { noun = real == 1 ? "day" : "days" }
            }
            return noun.isEmpty ? text : "\(text) \(noun)"
        }, amount: magnitude)
    }

    /// `Math.abs(Number(n) || 0)`.
    private static func magnitude(_ n: Double) -> Double { n.isNaN ? 0 : abs(n) }

    /// The column a field goal reads.
    private static func goalColumn(_ t: TrackerRef, _ g: Goal?) -> JSONObject? {
        guard let g = g?.raw, Units.isString(g["basis"], "field"),
              case .array(let columns)? = t.value["fields"] else { return nil }
        return columns.lazy.compactMap(\.objectValue).first { Units.jsSame($0["key"], g["key"]) }
    }

    /// `headCarriesGoal(tracker)`: whether a tracker's head prints its goal's
    /// figure. A number tracker's reach does ("7 of 24 books"); a journal's, a
    /// form's and a game's head is the week, so their Pace or Checkpoints
    /// section carries it instead.
    public static func headCarriesGoal(_ t: TrackerRef) -> Bool {
        guard t.substrate == .number, let g = t.goal?.raw else { return false }
        return Units.isString(g["type"], "reach") && !Units.isNullish(g["targetValue"])
    }

    /// `paceReading(tracker, entries, opts)`: the goal's figure and its pace.
    /// nil with no plan, entries not loaded (nil), a goal waiting for private
    /// parts (`ProjectModel.goalPartsHold`; nil `partsState` is none read yet),
    /// or a reading goal with no reading. The pace says a date gone by as
    /// "past Dec 31" where the line already prints the goal's figure
    /// (`carriesFigure`, or a `line` holding "of 24 books"), else with what is
    /// left ("9 books to go, past Dec 31").
    public static func paceReading(_ t: TrackerRef, _ entries: [EntryRef]?, now: Date, cal: JSCalendar, locale: Locale,
                                   partsState: PartsState? = nil, carriesFigure: Bool = false, line: String? = nil,
                                   viewer: UnitsViewer) -> PaceReading? {
        guard let entries, GoalPace.hasPlan(t, cal: cal),
              ProjectModel.goalPartsHold(t, entries: entries, partsState: partsState ?? PartsState()) == nil,
              let plan = GoalPace.goalPlan(t, entries: entries, now: now, cal: cal, viewer: viewer), !plan.noReading
        else { return nil }
        let fig = goalFigureWords(t, goal: t.goal, locale: locale, viewer: viewer)
        let target = fig(plan.target, trim: true)
        let carries = carriesFigure || line.map { JSText.includes($0, "of \(target)") } == true
        return PaceReading(figure: plan.current.map { "\(fig($0, bare: true)) of \(target)" } ?? "",
                           pace: GoalPace.paceShort(plan, fig: fig, now: now, cal: cal, locale: locale, carriesFigure: carries))
    }

    /// `paceClause(tracker, entries, opts)`: the pace in a few words for a line
    /// that names the tracker elsewhere (Trackers' row, a board's tile, Home's
    /// rows, a check-in's card and summary): "on pace", "3 books behind the
    /// pace"; "" where `paceReading` says nothing.
    public static func paceClause(_ t: TrackerRef, _ entries: [EntryRef]?, now: Date, cal: JSCalendar, locale: Locale,
                                  partsState: PartsState? = nil, carriesFigure: Bool = false, line: String? = nil,
                                  viewer: UnitsViewer) -> String {
        paceReading(t, entries, now: now, cal: cal, locale: locale, partsState: partsState, carriesFigure: carriesFigure,
                    line: line, viewer: viewer)?.pace ?? ""
    }

    /// `goalPlanSections(tracker, entries, { now })`: the page's Pace and
    /// Checkpoints sections, each nil when it has nothing to say; nil with no
    /// plan, entries not loaded, or nothing to say and nothing to do. The page
    /// holds them itself while `goalPartsHold` says so.
    public static func goalPlanSections(_ t: TrackerRef, _ entries: [EntryRef]?, now: Date, cal: JSCalendar,
                                        locale: Locale, viewer: UnitsViewer) -> GoalPlanSections? {
        guard let plan = GoalPace.goalPlan(t, entries: entries, now: now, cal: cal, viewer: viewer) else { return nil }
        let fig = goalFigureWords(t, goal: t.goal, locale: locale, viewer: viewer)
        let head = headCarriesGoal(t)
        let soFar = head ? "" : plan.current.map { "\(fig($0, bare: true)) of \(fig(plan.target, trim: true))" } ?? ""
        var pace: PaceSection?
        if plan.end != nil {
            let line = head ? "" : GoalPace.paceLine(plan, fig: fig, now: now, cal: cal, locale: locale)
            let rows = GoalPace.paceRows(plan, fig: fig, now: now, cal: cal, locale: locale)
            if !line.isEmpty || !rows.isEmpty { pace = PaceSection(meta: soFar, line: line, rows: rows) }
        }
        // Start again stands on Pace with what it would do, so there is always
        // a Pace section to hold it, even where the head says the rest.
        let restart = GoalPace.canStartAgain(plan)
        let again = restart ? GoalPace.startAgainWords(t, now: now, cal: cal, locale: locale) : ""
        if !again.isEmpty {
            var section = pace ?? PaceSection(meta: soFar, line: "", rows: [])
            section.again = again
            pace = section
        }
        let checkpoints = plan.checkpoints.isEmpty ? nil : CheckpointsSection(
            meta: pace == nil ? soFar : "",
            rows: plan.checkpoints.map { GoalPace.checkpointRow(plan, $0, fig: fig, now: now, cal: cal, locale: locale) })
        let ahead = plan.checkpoints.contains { $0.state == .next || $0.state == .later }
        let addNext = !plan.met && !restart && !ahead && GoalPace.checkpointsOf(t.goal).count < GoalPace.maxCheckpoints
        if pace == nil, checkpoints == nil, !restart, !addNext { return nil }
        return GoalPlanSections(pace: pace, checkpoints: checkpoints, restart: restart, addNext: addNext)
    }
}
