// Home's trackers (docs/ios/port/05-utils-trackers.md §2.10.5 to §2.10.7;
// `src/utils/homeModel.js`; vectors §5.8): what was logged so far today, the
// ones still to log, the line under each, and on a Monday the trackers whose
// goal counts by the week.
//
// A measured amount prints in its reader's units. A workout's day is the
// distance its rows carry, and "Done" while a private distance isn't read:
// never a figure short of what was logged.

import Foundation

/// A tracker with what it says beside its name: "So far today" and "A new
/// week".
public struct SoFarRow: Sendable, Hashable, Identifiable {
    public var uri: String
    public var name: String
    public var color: TrackerLabel
    public var glyph: GlyphName
    /// "Done · 07:12", "71.4 kg · 07:05", "1h 06m".
    public var value: String

    public var id: String { uri }

    public init(uri: String, name: String, color: TrackerLabel, glyph: GlyphName, value: String) {
        self.uri = uri
        self.name = name
        self.color = color
        self.glyph = glyph
        self.value = value
    }
}

/// "0 of 20 km · last week 20.0".
public typealias NewWeekRow = SoFarRow

/// Today's trackers, by whether anything was logged today.
public struct TodaySplit: Sendable, Hashable {
    public var todo: [TrackerRef]
    public var done: [TrackerRef]
    /// Both, in one order.
    public var all: [TrackerRef]

    public init(todo: [TrackerRef] = [], done: [TrackerRef] = [], all: [TrackerRef] = []) {
        self.todo = todo
        self.done = done
        self.all = all
    }
}

/// The list a row is in.
public enum TodayList: String, Sendable, Hashable { case todo, done }

/// One tracker's day in words.
public struct DayWords: Sendable, Hashable {
    public var text: String
    /// Whether the time it was logged belongs after it: not for a clock's.
    public var clock: Bool

    public init(text: String, clock: Bool) {
        self.text = text
        self.clock = clock
    }
}

public extension HomeModel {
    /// `dayWords(tracker, entries, key, …)`: "Done", "71.4 kg", "1h 06m", "A
    /// note"; nil with nothing logged that day.
    ///
    /// - Parameter partsState: whether the private parts are read, which a
    ///   workout's private distance waits for.
    static func dayWords(_ t: TrackerRef, _ entries: [EntryRef], _ key: String, partsState: PartsState? = nil, locale: Locale,
                         viewer: UnitsViewer) -> DayWords? {
        let list = onDay(entries, key)
        guard let last = list.last else { return nil }
        if Workout.isWorkout(t) { return DayWords(text: workoutDay(t, list, entries, partsState, viewer), clock: true) }
        switch t.substrate {
        case .time?: return DayWords(text: DurationText.formatDurationPadded(list.reduce(0) { $0 + $1.pageNumber }), clock: false)
        case .list?: return DayWords(text: list.count == 1 ? "A note" : "\(list.count) notes", clock: true)
        case .dataset?: return DayWords(text: "Done", clock: true)
        case .game?: return DayWords(text: "\(list.count) played", clock: true)
        case .project?, nil: return nil
        case .number?: break
        }
        let real = fromStored(last.pageNumber, scale: Scale.clamp(t.value["scale"]))
        switch t.inputWord() {
        case "toggle": return DayWords(text: real > 0 ? "Done" : "Not done", clock: true)
        case "rating":
            let word = ratingWord(t, real)
            return DayWords(text: word.isEmpty ? figure(real, t, locale) : word, clock: true)
        default:
            let unit = Connections.text(t.value["unit"])
            let text = Figures.measuredFigure(FigureHolder(t), real, viewer: viewer)
                ?? "\(figure(real, t, locale))\(unit.isEmpty ? "" : " \(unit)")"
            return DayWords(text: text, clock: true)
        }
    }

    /// `soFarToday(input)`: what was logged today, in the check-ins' order
    /// then the rest, less what a check-in will still ask (`pending`),
    /// projects and archived trackers.
    static func soFarToday(trackers: [TrackerRef] = [], entriesByTracker: [String: [EntryRef]] = [:], config: CheckinsValue? = nil,
                           pending: Set<String> = [], now: Date, cal: JSCalendar, partsState: PartsState? = nil, locale: Locale,
                           viewer: UnitsViewer) -> [SoFarRow] {
        let key = cal.dayKey(now)
        return inCheckinOrder(trackers, config).compactMap { t in
            guard isLive(t), !pending.contains(t.uri), t.substrate != .project else { return nil }
            let entries = entriesByTracker[t.uri] ?? []
            guard let words = dayWords(t, entries, key, partsState: partsState, locale: locale, viewer: viewer) else { return nil }
            guard words.clock else { return row(t, words.text) }
            let last = onDay(entries, key).compactMap { stamp($0, cal) }.filter { JSDate.parseMs($0, cal: cal) != nil }.max(by: Analytics.precedes)
            guard let at = last.flatMap({ JSDate.parse($0, cal: cal) }) else { return row(t, words.text) }
            return row(t, "\(words.text) · \(CheckinModel(cal: cal).hhmm(at) ?? "")")
        }
    }

    /// When an entry was written, as `stampOf` reads it; nil for its own day's
    /// noon in UTC. That is what a day's figure carries when another app's
    /// records or Apple Health filled it in, and it keeps it when it is changed
    /// by hand since: no time anything was logged. What came by itself with a
    /// time of its own (a workout, a night, a reading) is stamped with that.
    private static func stamp(_ e: EntryRef, _ cal: JSCalendar) -> String? {
        let stamp = ["updatedAt", "createdAt", "endedAt"].lazy.compactMap { Analytics.truthyString(e.value[$0]) }.first
        guard Analytics.truthyString(e.value["startedAt"]) == nil else { return stamp }
        return Dates.isDayStamp(stamp, day: e.value["date"]?.stringValue, cal: cal) ? nil : stamp
    }

    /// `todayTrackers(input)`: today's trackers for Home without a check-in
    /// due (D-15). One filled in for you, by another app or by Health, is
    /// never "to log": it shows once it has something today.
    ///
    /// - Parameter device: a tracker's entry in this device's Health links, by
    ///   its URI.
    static func todayTrackers(trackers: [TrackerRef] = [], entriesByTracker: [String: [EntryRef]] = [:], config: CheckinsValue? = nil,
                              now: Date, cal: JSCalendar, device: (_ uri: String) -> HealthDeviceEntry?) -> TodaySplit {
        let key = cal.dayKey(now)
        return todayTrackers(trackers, config, device: device) { uri in
            entriesByTracker[uri]?.contains { Units.isString($0.value["date"], key) } ?? false
        }
    }

    /// The same, by whether each has an entry of today's.
    internal static func todayTrackers(_ trackers: [TrackerRef], _ config: CheckinsValue?, device: (_ uri: String) -> HealthDeviceEntry?,
                                       hasEntry: (_ uri: String) -> Bool) -> TodaySplit {
        var out = TodaySplit()
        for t in inCheckinOrder(trackers, config) where isLive(t) && t.substrate != .project {
            let logged = hasEntry(t.uri)
            if !logged, Connections.logsItself(t, device: device(t.uri)) { continue }
            if logged { out.done.append(t) } else { out.todo.append(t) }
            out.all.append(t)
        }
        return out
    }

    /// `steadySplit(today, pins)`: the two lists during one visit: a row you
    /// pressed stays in the list it was in (`pins`, by URI), so logging moves
    /// nothing under your finger; the next visit sorts afresh.
    static func steadySplit(_ today: TodaySplit?, pins: [String: TodayList] = [:]) -> TodaySplit {
        guard let today else { return TodaySplit() }
        let done = Set(today.done.map(\.uri)), all = today.all.isEmpty ? today.todo + today.done : today.all
        var out = TodaySplit(all: all)
        for t in all {
            if (pins[t.uri] ?? (done.contains(t.uri) ? .done : .todo)) == .done { out.done.append(t) } else { out.todo.append(t) }
        }
        return out
    }

    // MARK: A row

    /// `rowReading(tracker, entries, now, ctx)`: a yes or no reads its streak
    /// or today, a clock today's time when there is some, a workout and the
    /// Books and Films with no goal their row on Trackers; anything else is
    /// `Readings.trackerReading`.
    static func rowReading(_ t: TrackerRef, _ entries: [EntryRef], now: Date, ctx: ProjectContext? = nil, viewer: UnitsViewer,
                           cal: JSCalendar, locale: Locale) -> String {
        if let words = TrackerPage.workoutRowWords(t, entries, now: now, cal: cal, locale: locale, context: ctx, viewer: viewer) {
            return zeroOf(words)
        }
        if t.goal == nil, Library.libraryOf(t) != nil { return Library.libraryRowWords(t, entries: entries, now: now, cal: cal) }
        let key = cal.dayKey(now), today = onDay(entries, key), words = DateWords(locale: locale, cal: cal)
        let dates = Dates(cal: cal, words: words)
        switch (t.substrate, t.inputWord()) {
        case (.number?, "toggle"):
            let week = Kept.weekSummary(t, entries: entries, window: dates.weekWindow(anchor: now, now: now), now: now, cal: cal,
                                        locale: locale, viewer: viewer, ctx: ctx)
            if week.hasSuffix("-day streak") { return week }
            return today.last.map { $0.pageNumber > 0 ? "Done today" : "Not done today" } ?? "Not done yet"
        case (.time?, _):
            let seconds = today.reduce(0) { $0 + $1.pageNumber }
            if seconds > 0 { return "\(DurationText.formatDurationPadded(seconds)) today" }
        case (.number?, "rating"):
            if today.isEmpty { return "Not rated yet" }
        case (.number?, "value"):
            // A measurement with no target and nothing today reads its last
            // value, not a week's sum ("0.0 kg this week" would be false).
            guard today.isEmpty, !t.hasTarget("reach") else { break }
            guard let last = entries.last, let day = last.pageDay,
                  let said = dayWords(t, [last], day, locale: locale, viewer: viewer) else { return "Nothing logged yet" }
            return "Last \(said.text) \(day == CheckinModel(cal: cal).addDays(key, -1) ? "yesterday" : "on \(dates.dayName(day))")"
        default: break
        }
        return zeroOf(Readings(cal: cal, locale: locale, words: words, viewer: viewer).trackerReading(t, entries: entries, now: now, ctx: ctx))
    }

    /// `trackerSubtitle(tracker, entries, now, ctx, …)`: the line under a
    /// row: its reading, its goal's pace (D-30), then "automatic" for one
    /// filled in for you, and who can see it when that isn't public.
    ///
    /// - Parameters:
    ///   - device: its entry in this device's Health links.
    ///   - offProfile: false where the screen already says which are off your
    ///     profile.
    static func trackerSubtitle(_ t: TrackerRef, _ entries: [EntryRef], now: Date, ctx: ProjectContext? = nil, offProfile: Bool = true,
                                device: HealthDeviceEntry?, viewer: UnitsViewer, cal: JSCalendar, locale: Locale) -> String {
        var reading = rowReading(t, entries, now: now, ctx: ctx, viewer: viewer, cal: cal, locale: locale)
        let auto = " · auto"
        if Connections.hasConnection(t), reading.hasSuffix(auto) { reading.removeLast(auto.count) }
        var bits = [reading, TrackerPage.paceClause(t, entries, now: now, cal: cal, locale: locale, partsState: ctx?.partsState,
                                                    line: reading, viewer: viewer)]
        // Books and Films are logged by hand through their sheet.
        if Connections.logsItself(t, device: device), Library.libraryOf(t) == nil { bits.append("automatic") }
        if TrackerPage.inSpace(t) {
            bits.append("private space")
        } else if offProfile, isOffProfile(t) {
            bits.append("off your profile")
        }
        return bits.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    // MARK: A new week

    /// `newWeekReadings(input)`: on a Monday, each tracker whose goal counts
    /// by the week, with this week so far and last week's: "0 of 20 km · last
    /// week 20.0". None on another day.
    static func newWeekReadings(trackers: [TrackerRef] = [], entriesByTracker: [String: [EntryRef]] = [:], config: CheckinsValue? = nil,
                                now: Date, cal: JSCalendar, partsState: PartsState? = nil, locale: Locale,
                                viewer: UnitsViewer) -> [NewWeekRow] {
        guard cal.parts(of: now).weekday0 == 1 else { return [] }
        let dates = Dates(cal: cal, words: DateWords(locale: locale, cal: cal))
        func keys(_ anchor: Date) -> Set<String> { Set(dates.weekWindow(anchor: anchor, now: now).cols.map(\.key)) }
        let this = keys(now), last = keys(dates.shiftWeek(now, by: -1))
        return inCheckinOrder(trackers, config).compactMap { t in
            guard isLive(t), t.hasActiveGoal, let g = t.goal?.raw,
                  Units.isString(g["cadence"]?.objectValue?["frequency"], "weekly") || Units.isString(g["period"], "week") else { return nil }
            let entries = entriesByTracker[t.uri] ?? []
            let value = Workout.isWorkout(t)
                ? newWorkoutWeek(t, entries, now, cal, partsState, locale, viewer)
                : newWeek(t, g, entries.filter { $0.pageDay.map(this.contains) ?? false },
                          entries.filter { $0.pageDay.map(last.contains) ?? false }, locale, viewer)
            return value.map { row(t, $0) }
        }
    }

    /// A workout's row's week: a streak counts its rows; nothing while a
    /// private distance waits.
    private static func newWorkoutWeek(_ t: TrackerRef, _ entries: [EntryRef], _ now: Date, _ cal: JSCalendar, _ partsState: PartsState?,
                                       _ locale: Locale, _ viewer: UnitsViewer) -> String? {
        func week(_ offset: Int) -> WorkoutWeek? {
            TrackerPage.workoutWeek(t, entries, now: now, cal: cal, locale: locale, weekOffset: offset,
                                    context: ProjectContext(trackers: [], entriesByTracker: [:], partsState: partsState ?? PartsState()), viewer: viewer)
        }
        guard let this = week(0), let last = week(-1) else { return nil }
        if let s = this.streak { return "\(s.done) of \(s.of) · last week \(last.streak?.done ?? 0)" }
        guard let g = this.goal, let d = last.distance else { return nil }
        return "\(zeroOf("\(g.current) of \(g.target)")) · last week \(d.value)"
    }

    private static func newWeek(_ t: TrackerRef, _ g: JSONObject, _ this: [EntryRef], _ last: [EntryRef], _ locale: Locale,
                                _ viewer: UnitsViewer) -> String? {
        let streak = Units.isString(g["type"], "streak"), reach = Units.isString(g["type"], "reach")
        if streak || reach && Units.isString(g["basis"], "count") {
            let typed = Analytics.numberOr0(streak ? g["cadence"]?.objectValue?["timesPerPeriod"] : g["targetValue"])
            let target = typed == 0 && streak ? 1 : typed
            guard target != 0 else { return nil }
            func count(_ list: [EntryRef]) -> Int {
                let kept = t.substrate == .number ? list.filter { $0.pageNumber > 0 } : list
                return streak ? Set(kept.compactMap(\.pageDay)).count : kept.count
            }
            return "\(count(this)) of \(jsNumberString(target)) · last week \(count(last))"
        }
        guard reach, Units.isString(g["aggregation"], "sum"), !Units.isNullish(g["targetValue"]) else { return nil }
        if t.substrate == .time {
            let clock = DurationText.formatDurationPadded
            func sum(_ list: [EntryRef]) -> Double { list.reduce(0) { $0 + $1.pageNumber } }
            return "\(clock(sum(this))) of \(clock(Analytics.numberOr0(g["targetValue"]))) · last week \(clock(sum(last)))"
        }
        guard t.substrate == .number else { return nil }
        let scale = Scale.clamp(t.value["scale"]), holder = FigureHolder(t)
        func sum(_ list: [EntryRef]) -> Double { list.reduce(0) { $0 + fromStored($1.pageNumber, scale: scale) } }
        let target = fromStored(Analytics.numberOr0(g["targetValue"]), scale: scale)
        if let of = Figures.measuredFigure(holder, target, FigureOpts(trim: true), viewer: viewer) {
            func bare(_ n: Double) -> String { Figures.measuredFigure(holder, n, FigureOpts(bare: true), viewer: viewer) ?? "" }
            return "\(zeroOf("\(bare(sum(this))) of \(of)")) · last week \(bare(sum(last)))"
        }
        // This week's figure as its row reads it ("5.0"), the target as short
        // as it is true ("20").
        let unit = Connections.text(t.value["unit"]), said = figure(target, t, locale)
        // Only `toFixed`'s text, which a scale gives, has a decimal "." to
        // trim to: a locale's grouping keeps its zeros ("1.000", I-28).
        let short = jsNumber(t.value["scale"]) > 0 ? trimmed(said) : said
        return "\(zeroOf("\(figure(sum(this), t, locale)) of \(short)\(unit.isEmpty ? "" : " \(unit)")")) · last week \(figure(sum(last), t, locale))"
    }

    /// `s.replace(/\.?0+$/, '')` for a figure with a point.
    private static func trimmed(_ s: String) -> String {
        guard s.contains(".") else { return s }
        let kept = s[...(s.lastIndex { $0 != "0" } ?? s.startIndex)]
        return String(kept.last == "." ? kept.dropLast() : kept)
    }
}

// MARK: - Shared

extension HomeModel {
    static func row(_ t: TrackerRef, _ value: String) -> SoFarRow {
        SoFarRow(uri: t.uri, name: name(t), color: TrackerLabels.colorIdOf(t), glyph: TrackerGlyph.name(for: t), value: value)
    }

    static func onDay(_ entries: [EntryRef], _ key: String) -> [EntryRef] { entries.filter { Units.isString($0.value["date"], key) } }

    /// `value.visibility !== 'public'`.
    static func isOffProfile(_ t: TrackerRef) -> Bool { !Units.isString(t.value["visibility"], "public") }

    /// Nothing yet toward a target reads "0 of 20 km", not the scale's "0.0 of
    /// 20 km".
    static func zeroOf(_ text: String) -> String {
        guard text.hasPrefix("0.0") else { return text }
        let rest = text.dropFirst(2).drop { $0 == "0" }
        return rest.hasPrefix(" of ") ? "0\(rest)" : text
    }

    /// `figure(n, scale)`: at the tracker's own places, three at most.
    static func figure(_ n: Double, _ t: TrackerRef, _ locale: Locale) -> String {
        figure(n, scale: jsTruthy(t.value["scale"]) ? jsNumber(t.value["scale"]) : 0, locale)
    }

    static func figure(_ n: Double, scale: Double, _ locale: Locale) -> String {
        guard n.isFinite else { return "" }
        return scale > 0 ? jsToFixed(n, Int(min(scale, 3))) : JSFormat.formatReading(n, unit: "", dash: "", locale: locale)
    }

    /// The scale's word for a rating: "Good"; "" without one.
    static func ratingWord(_ t: TrackerRef, _ real: Double) -> String {
        let range = t.value["rating"]?.objectValue, low = jsNumber(range?["min"])
        let i = jsRound(real) - (low.isFinite ? low : 1)
        guard let labels = range?["labels"]?.arrayValue, i >= 0, i < Double(labels.count), i == i.rounded() else { return "" }
        return Analytics.truthyString(labels[Int(i)]) ?? ""
    }

    /// A workout's day: the distance its rows carry, else "Done".
    private static func workoutDay(_ t: TrackerRef, _ list: [EntryRef], _ entries: [EntryRef], _ partsState: PartsState?,
                                   _ viewer: UnitsViewer) -> String {
        guard t.column("distance") != nil else { return "Done" }
        if FieldPrivacy.privateFieldKeys(t).contains("distance"),
           FieldPrivacy.privatePartsHold(t, entries: entries, state: partsState ?? PartsState()) != nil { return "Done" }
        guard let stored = distance(list.map { $0.value["fields"]?.arrayValue ?? [] }) else { return "Done" }
        let said = Figures.measuredFigureStored(FigureHolder(t), stored, FigureOpts(field: .column("distance")), viewer: viewer) ?? ""
        return said.isEmpty ? "Done" : said
    }

    /// The distance rows' columns carry, summed as stored; nil when none does.
    static func distance(_ rows: [[JSONValue]]) -> Double? {
        rows.reduce(nil) { sum, fields in
            let value = fields.first { Units.isString($0.objectValue?["key"], "distance") }?.objectValue?["value"]
            guard !Units.isNullish(value), case let n = jsNumber(value), n.isFinite else { return sum }
            return (sum ?? 0) + n
        }
    }

    /// The trackers in the check-ins' order, each once, then the rest as the
    /// store holds them.
    static func inCheckinOrder(_ trackers: [TrackerRef], _ config: CheckinsValue?) -> [TrackerRef] {
        let byUri = CheckinModel.byUri(trackers)
        var seen: Set<String> = []
        let asked = list(config).flatMap { $0.trackers ?? [] }.compactMap { uri in
            byUri[uri].flatMap { seen.insert(uri).inserted ? $0 : nil }
        }
        return asked + trackers.filter { !seen.contains($0.uri) }
    }
}
