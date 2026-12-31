// A tracker's history, its newest route and its foot (docs/ios/port/
// 05-utils-trackers.md §2.5.5 to §2.5.7, §2.5.12;
// `src/utils/trackerPage.js#historyItems`, `#latestRoute`, `#mainAction`):
// every entry as a line, newest first, the drawing at the head of a workout's
// page, and what the page's foot offers.

import Foundation

/// A workout's newest route, for the head of its page.
public struct LatestRoute: Sendable, Hashable {
    public var entry: EntryRef
    public var route: RouteDrawing

    public init(entry: EntryRef, route: RouteDrawing) {
        self.entry = entry
        self.route = route
    }
}

/// What a foot's button does.
public enum FootActionKind: String, Sendable, Hashable, CaseIterable {
    // The main action.
    case unarchive, support, start, stop, sheet, milestone, library
    // The quick pick beside it (which may open the sheet too).
    case `repeat`, toggle, step, preset
}

public struct FootAction: Sendable, Hashable {
    public var kind: FootActionKind
    /// "Log Run", "5 km".
    public var label: String
    /// What it says aloud, starting with the words it shows; nil for its label.
    public var ariaLabel: String?
    /// The pick a `preset` writes (`TrackerPageLog.presetWrite`).
    public var preset: Preset?
    /// How much a `step` adds, a real number.
    public var step: Double?
    /// A `toggle`'s: done today.
    public var pressed: Bool?
    /// The step a `milestone` ticks.
    public var milestoneId: String?

    public init(kind: FootActionKind, label: String, ariaLabel: String? = nil, preset: Preset? = nil, step: Double? = nil,
                pressed: Bool? = nil, milestoneId: String? = nil) {
        self.kind = kind
        self.label = label
        self.ariaLabel = ariaLabel
        self.preset = preset
        self.step = step
        self.pressed = pressed
        self.milestoneId = milestoneId
    }
}

/// The foot of a tracker's page; nothing in it for no foot at all.
public struct PageFoot: Sendable, Hashable {
    public var main: FootAction?
    public var quick: FootAction?
    /// Why there is no main action, a sentence; "" when there is one (an
    /// archived tracker has both).
    public var reason: String

    public init(main: FootAction? = nil, quick: FootAction? = nil, reason: String = "") {
        self.main = main
        self.quick = quick
        self.reason = reason
    }
}

// MARK: - History

extension TrackerPage {
    /// `rowWords(fields, entry, tracker)`: a form's row in words: its name,
    /// its sets and reps as a pair, then the other columns: "Squat 5×5 · 80
    /// kg". `tracker` gives a measured column the person's units.
    public static func rowWords(_ fields: [FieldDef], _ e: EntryRef, tracker: TrackerRef? = nil, cal: JSCalendar,
                                locale: Locale, viewer: UnitsViewer) -> String {
        let schema = DatasetSchema(cal: cal, locale: locale, words: DateWords(locale: locale, cal: cal), viewer: viewer)
        return rowWords(fields, e, tracker, schema)
    }

    private static func rowWords(_ fields: [FieldDef], _ e: EntryRef, _ tracker: TrackerRef?, _ schema: DatasetSchema) -> String {
        let byKey = DatasetSchema.valuesByKey(e)
        func value(_ f: FieldDef) -> FieldValue? { byKey[CodeUnits(DatasetSchema.keyText(f))] }
        func said(_ f: FieldDef) -> String { schema.fieldDisplay(f, value(f), tracker: tracker) }
        func named(_ word: String) -> FieldDef? {
            fields.first {
                !DatasetSchema.hasType($0, "text") && (Units.isString($0.raw["key"], word)
                    || GoalText.jsLowerCase(Connections.text($0.raw["label"])) == word)
            }
        }
        func same(_ a: FieldDef, _ b: FieldDef?) -> Bool { Units.jsSame(a.raw["key"], b?.raw["key"]) }

        let namer = DatasetSchema.namingField(fields)
        var pair: (sets: FieldDef, reps: FieldDef)?
        if let sets = named("sets"), let reps = named("reps"),
           ![sets, reps].contains(where: { Units.isNullish(value($0)?.raw["value"]) }) { pair = (sets, reps) }
        let head = [namer.map { Connections.text(value($0)?.raw["text"]) } ?? "",
                    pair.map { "\(said($0.sets))×\(said($0.reps))" } ?? ""]
            .filter { !$0.isEmpty }.joined(separator: " ")
        let rest = fields.filter { f in
            !same(f, namer) && !(pair.map { same(f, $0.sets) || same(f, $0.reps) } ?? false)
        }.map(said)
        let words = ([head] + rest).filter { !$0.isEmpty }.joined(separator: " · ")
        return words.isEmpty ? "A row" : words
    }

    /// `dayWords(key, now)`: a day as History names it: "Today", "Yesterday",
    /// "Thu 15" this month, "Tue 29 Sep" before it, with the year once it isn't
    /// this one; "" without a day. The import sheet's rows read it too. A day
    /// that can't be read is said as it is stored (the web's "undefined NaN").
    public static func dayWords(_ key: String?, now: Date, cal: JSCalendar) -> String {
        dayWords(key, PageReader(now: now, cal: cal, locale: Units.enUS, viewer: UnitsViewer(system: .metric, did: nil)))
    }

    private static func dayWords(_ key: String?, _ page: PageReader) -> String {
        guard let key, !key.isEmpty else { return "" }
        if JSText.utf8Equal(key, page.today) { return "Today" }
        if JSText.utf8Equal(key, page.yesterday) { return "Yesterday" }
        guard let day = page.dates.parseDayKey(key) else { return key }
        if key.utf8.prefix(7).elementsEqual(page.today.utf8.prefix(7)) { return page.dates.dayName(day) }
        let p = page.cal.parts(of: day)
        let year = p.year == page.cal.parts(of: page.now).year ? "" : " \(p.year)"
        return "\(page.dates.dayName(day)) \(Dates.monthShort[p.month0])\(year)"
    }

    /// Newest first: by day, then by when each started or was written.
    private static func newestFirst(_ entries: [EntryRef]) -> [EntryRef] {
        entries.map { e in
            (day: Connections.text(e.value["date"]),
             at: Analytics.truthyString(e.value["startedAt"]) ?? Analytics.truthyString(e.value["createdAt"]) ?? e.rkey, entry: e)
        }
        .stableSorted { a, b in
            let days = jsLocaleCompare(b.day, a.day)
            return days != 0 ? days < 0 : jsLocaleCompare(b.at, a.at) < 0
        }
        .map(\.entry)
    }

    /// `historyItems(tracker, entries, { now, limit })`: every entry as a line,
    /// newest first; at most `limit` of them. A workout's row that carries a
    /// route has its drawing, whatever the tracker's routes setting is now.
    public static func historyItems(_ t: TrackerRef, _ entries: [EntryRef], now: Date, limit: Int = .max, cal: JSCalendar,
                                    locale: Locale, viewer: UnitsViewer) -> [HistoryItem] {
        let page = PageReader(now: now, cal: cal, locale: locale, viewer: viewer)
        let words = page.dates.words
        let readings = Readings(cal: cal, locale: locale, words: words, viewer: viewer)
        let schema = DatasetSchema(cal: cal, locale: locale, words: words, viewer: viewer)
        let game = GameModel(locale: locale)
        let fields = (t.value["fields"]?.arrayValue ?? []).compactMap(FieldDef.init(json:))
        // The match in play reads "In play · 73–73", never like a finished one.
        let live = t.substrate == .game ? GameModel.liveMatchRkey(entries) : nil
        let workout = Workout.isWorkout(t)

        func dotted(_ parts: [String]) -> String { parts.filter { !$0.isEmpty }.joined(separator: " · ") }
        func reading(_ e: EntryRef) -> String {
            let v = e.value
            switch t.substrate {
            case .number?: return readings.figureFor(t, entry: e)
            case .time?:
                let from = Analytics.truthyString(v["startedAt"]), to = Analytics.truthyString(v["endedAt"])
                let span = from.flatMap { from in to.map { "\(page.dates.hhmm(from)) to \(page.dates.hhmm($0))" } }
                return dotted([DurationText.formatDurationPadded(e.pageNumber), Connections.text(v["choice"]), span ?? ""])
            case .list?: return Connections.text(v["choice"])
            case .dataset?: return workout ? Workout.rowFigure(t, e, locale: locale, viewer: viewer) ?? "" : rowWords(fields, e, t, schema)
            case .game?: return dotted([game.matchReading(t, e, liveRkey: live), GameModel.matchWho(t, e)])
            case .project?, nil: return ""
            }
        }
        var items: [HistoryItem] = []
        for e in newestFirst(entries) {
            if items.count >= limit { break }
            let v = e.value
            guard let date = e.pageDay else { continue }
            let at = t.substrate == .number ? ""
                : page.dates.hhmm(Analytics.truthyString(v["startedAt"]) ?? Analytics.truthyString(v["createdAt"]))
            let automatic = jsTruthy(v["auto"])
            items.append(HistoryItem(
                id: e.rkey.isEmpty ? date : e.rkey, entry: e, date: date, day: dayWords(date, page),
                // A number has none, and a session's reading carries it.
                time: t.substrate == .time ? "" : at, at: at, reading: reading(e), title: Connections.text(v["title"]),
                text: Connections.text(v["note"]),
                // A workout's automatic rows came from a file.
                flag: jsTruthy(v["backfill"]) || (automatic && workout) ? .imported : automatic ? .automatic : .none,
                images: (v["images"]?.arrayValue ?? []).compactMap(EntryImage.init(json:)),
                route: workout ? drawing(t, e, date, page) : nil))
        }
        return items
    }

    /// How many lines `historyItems` has with no limit, without writing them:
    /// the entries with a day.
    public static func historyCount(_ entries: [EntryRef]) -> Int { entries.count { $0.pageDay != nil } }

    /// A routed row's line and its name, its day in a route's words ("Route of
    /// the run on Thursday, 10.2 km") whatever the line beside it prints; nil
    /// without a route. The owner's reading: a private one comes from its part.
    private static func drawing(_ t: TrackerRef, _ e: EntryRef, _ date: String, _ page: PageReader) -> RouteDrawing? {
        guard let route = FieldPrivacy.routeOf(e) else { return nil }
        let distance = Workout.rowReading(t, e, viewer: page.viewer)?.distanceText ?? ""
        return RouteDrawing(
            polyline: route.polyline ?? "",
            label: Workout.routeLabel(Workout.sportEntry(of: t), day: page.dates.routeDayWords(date, now: page.now), distance: distance),
            isPrivate: FieldPrivacy.routeIsPrivate(e))
    }

    /// `latestRoute(tracker, entries, { now })`: the newest row's route while
    /// routes are on; nil when they are off, for a tracker that isn't a
    /// workout, or with no route to draw. Never for someone else's rows.
    public static func latestRoute(_ t: TrackerRef, _ entries: [EntryRef], now: Date, cal: JSCalendar, locale: Locale,
                                   viewer: UnitsViewer) -> LatestRoute? {
        guard Workout.isWorkout(t), Workout.routesOf(t) != nil else { return nil }
        let page = PageReader(now: now, cal: cal, locale: locale, viewer: viewer)
        for e in newestFirst(entries.filter { FieldPrivacy.routeOf($0) != nil }) {
            guard let date = e.pageDay, let route = drawing(t, e, date, page) else { continue }
            return LatestRoute(entry: e, route: route)
        }
        return nil
    }
}

// MARK: - The foot

extension TrackerPage {
    /// What fills a tracker in, so nothing is logged by hand.
    enum FilledBy { case records, health }

    /// Another app's records (a number tracker's connection), or Apple Health
    /// on this device; nil for a tracker logged by hand, one that saves what is
    /// logged to Apple Health beside filling in too.
    static func filledBy(_ t: TrackerRef, device: HealthDeviceEntry?) -> FilledBy? {
        if Connections.hasConnection(t) { return t.substrate == .number ? .records : nil }
        return Connections.logsItself(t, device: device) && !HealthGate.takesInput(t, device: device) ? .health : nil
    }

    /// `mainAction(tracker, entries, running, { ctx, now })`: the main action,
    /// a quick pick beside it, or why there is none. `running` is the store's
    /// clock; `context` carries a project's linked trackers; `device` is the
    /// tracker's entry in this device's Health links (nil for none), which may
    /// fill it in as a connection does.
    public static func mainAction(_ t: TrackerRef, _ entries: [EntryRef], running: RunningClock?, device: HealthDeviceEntry?,
                                  now: Date, cal: JSCalendar, locale: Locale, context: ProjectContext? = nil,
                                  viewer: UnitsViewer) -> PageFoot {
        let page = PageReader(now: now, cal: cal, locale: locale, viewer: viewer)
        let name = t.nameWord(or: "This tracker")
        if jsTruthy(t.value["archivedAt"]) {
            return PageFoot(main: FootAction(kind: .unarchive, label: "Unarchive"), reason: "Archived. Unarchive it to log again.")
        }
        // Past the free limit (D-43): what makes room for it. A clock already
        // running can still be stopped.
        if let limit = t.overLimit {
            if t.substrate == .time, let running, JSText.utf8Equal(running.trackerUri, t.uri) {
                return PageFoot(main: FootAction(kind: .stop, label: "Stop"))
            }
            return PageFoot(main: FootAction(kind: .support, label: LimitsWords.support), reason: LimitsWords.readOnly(limit))
        }
        // Books and Films are kept in their app, added from the page.
        if let library = Library.libraryOf(t) {
            return PageFoot(main: FootAction(kind: .library, label: Library.info(library).words.add))
        }
        if filledBy(t, device: device) != nil {
            // The page's Counts row names the source, so this doesn't.
            return PageFoot(reason: "It logs itself, so there’s nothing to log by hand.")
        }
        func sheet(_ label: String) -> FootAction { FootAction(kind: .sheet, label: label) }
        switch t.substrate {
        case .time?:
            let mine = running.map { JSText.utf8Equal($0.trackerUri, t.uri) } ?? false
            return PageFoot(main: mine ? FootAction(kind: .stop, label: "Stop") : FootAction(kind: .start, label: "Start"),
                            quick: FootAction(kind: .sheet, label: "Add past", ariaLabel: "Add past session for \(name)"))
        case .list?:
            let label = switch t.inputWord(or: "note") {
            case "choice": "Pick one"
            case "composer": "Write an entry"
            default: "Add a note"
            }
            return PageFoot(main: sheet(label))
        case .dataset?:
            let last = DatasetSchema.lastSession(entries)
            let noun = Workout.sportOf(t)?.noun
            let what = noun ?? "session"
            let whose = last.date.flatMap { page.dates.parseDayKey($0) }.map { "\(page.dates.weekdayName($0))’s \(what)" }
            return PageFoot(
                main: sheet("Log \(noun.map { "a \($0)" } ?? name)"),
                quick: last.rows.isEmpty ? nil
                    : FootAction(kind: .repeat, label: "Same again", ariaLabel: "Same again: \(whose ?? "the last \(what)")"))
        case .game?:
            return PageFoot(main: sheet("Log a match"))
        case .project?:
            // Every step done or linked, or none yet: no foot.
            guard let next = steps(t, page, context).first(where: { !$0.done && !$0.linked })?.milestone.raw else { return PageFoot() }
            return PageFoot(main: FootAction(kind: .milestone,
                                             label: "Mark \(Analytics.truthyString(next["title"]) ?? "the next step") done",
                                             milestoneId: next["id"]?.stringValue))
        case .number?, nil:
            let input = t.inputWord()
            // The verb the list's one-tap word uses.
            return PageFoot(main: sheet("\(input == "rating" ? "Rate" : "Log") \(name)"), quick: quickPick(t, entries, name, input, page))
        }
    }

    private static func quickPick(_ t: TrackerRef, _ entries: [EntryRef], _ name: String, _ input: String,
                                  _ page: PageReader) -> FootAction? {
        switch input {
        case "toggle":
            let done = (entries.stored(on: page.today) ?? 0) >= 1
            return FootAction(kind: .toggle, label: done ? "Done" : "Mark done",
                              ariaLabel: done ? "Done: \(name) today. Undo" : "Mark done: \(name) today", pressed: done)
        case "counter":
            let own = jsNumber(t.value["entry"]?.objectValue?["step"])
            let step = own > 0 ? own : 1
            let figure = JSFormat.formatNum(step, locale: page.locale)
            return FootAction(kind: .step, label: "+\(figure)", ariaLabel: "Add \(figure) to \(name)", step: step)
        case "value", "timer":
            guard let pick = (t.value["presets"]?.arrayValue ?? []).lazy.compactMap(\.objectValue)
                .first(where: { !Units.isNullish($0["value"]) }) else { return nil }
            let label = pickLabel(pick, PageAmount(t, page))
            // A summing goal adds the pick to today, and its name says so.
            let adds = (Units.isString(t.goal?.raw["type"], "reach") && Units.isString(t.goal?.raw["aggregation"], "sum"))
                || Units.isString(pick["op"], "add")
            return FootAction(kind: .preset, label: label,
                              ariaLabel: adds ? "Add \(label) to \(name) today" : "Log \(label) for \(name) today",
                              preset: Preset(raw: pick))
        default:
            return nil
        }
    }

    /// A quick pick's own name, else its figure in the person's units: "5 km",
    /// and "+0.5 km" for one that adds (it stores a difference, so it reads as
    /// one, in °F too).
    private static func pickLabel(_ pick: JSONObject, _ amount: PageAmount) -> String {
        let adds = Units.isString(pick["op"], "add")
        guard Figures.isMeasured(amount.holder) else {
            let own = Connections.text(pick["label"])
            if !own.isEmpty { return own }
            let n = fromStored(jsNumber(pick["value"]), scale: amount.scale)
            return (adds ? "+" : "") + amount.withUnit(amount.short(n), of: n)
        }
        if let own = Figures.pickName(amount.holder, label: pick["label"]) { return own }
        let trim = FigureOpts(trim: true), viewer = amount.reader.viewer
        if adds {
            let real = fromStored(Analytics.numberOr0(pick["value"]), scale: Figures.recordScale(amount.holder))
            return FigureHelpers.measuredChange(amount.holder, from: 0, to: real, trim, viewer: viewer).map { $0.sign + $0.text } ?? ""
        }
        return Figures.measuredFigureStored(amount.holder, pick["value"], trim, viewer: viewer) ?? ""
    }
}
