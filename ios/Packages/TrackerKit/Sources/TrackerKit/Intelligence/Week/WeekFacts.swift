// The week that ended last, in figures
// (docs/ios/port/22-foundation-models.md §11.3): what `Your week` says on You,
// and all the on-device model is told of it. A tracker's own engines work each
// figure out, in the owner's units, so the model only ever puts a figure into
// a sentence, and `WeekReflection` turns down one that isn't here.
//
// The week is a whole one, Monday to Sunday, so its words stay as they are
// until a log is added to it.

import Foundation

public struct WeekFacts: Sendable, Hashable {
    /// One tracker's week, or one check-in's.
    public struct Fact: Sendable, Hashable, Identifiable {
        public var id: String
        public var name: String
        /// "3 days", "14.2 km", "goal 15 km a week, 0.8 km short".
        public var said: [String]
        /// How many of its days had something.
        public var days: Int

        /// "3 days, 14.2 km".
        public var words: String { said.joined(separator: ", ") }
        /// "Run: 3 days, 14.2 km".
        public var line: String { "\(name): \(words)" }
    }

    /// Something the person wrote that week.
    public struct Note: Sendable, Hashable {
        public var name: String
        public var text: String
        public var line: String { "\(name): \(text)" }
    }

    /// Its Monday, which names it.
    public let monday: String
    /// "Oct 5 to Oct 11".
    public let dates: String
    /// The trackers in the person's order, then the check-ins.
    public let facts: [Fact]
    /// The newest first. Only the model reads them.
    public let notes: [Note]

    /// As long as a note is read.
    static let noteLength = 280
    static let maxNotes = 20
    /// How many the card lists with no model to write it.
    static let listed = 4

    /// Those the card lists: the ones with the most days, in the person's order.
    public var main: [Fact] {
        let most = facts.enumerated().sorted { ($1.element.days, $0.offset) < ($0.element.days, $1.offset) }.prefix(Self.listed)
        return most.sorted { $0.offset < $1.offset }.map(\.element)
    }

    /// Nothing was logged: there is no card.
    public var isEmpty: Bool { facts.isEmpty }
    /// What it was written from: a reflection of other figures is an old one.
    public var signature: String { facts.map(\.line).joined(separator: "\n") }

    /// - Parameter context: Every tracker, the entries with the private parts
    ///   joined in, and whether those are read: this stays on the device.
    public init(_ context: ProjectContext, checkins: CheckinsValue? = nil, occurrences: [OccurrenceRecord] = [], now: Date, cal: JSCalendar,
                locale: Locale, viewer: UnitsViewer) {
        let week = PageReader(now: now, cal: cal, locale: locale, viewer: viewer).weeksAway(-1)
        let days = week.week()
        // Its Sunday's last moment, so that every engine reads the whole week
        // and nothing after it.
        let end = week.dates.parseDayKey(days.to).map { cal.addingDays(1, to: $0).addingTimeInterval(-1) } ?? week.now
        let page = PageReader(now: end, cal: cal, locale: locale, viewer: viewer)
        monday = days.from
        dates = "\(page.dates.shortDate(days.from)) to \(page.dates.shortDate(days.to))"

        var facts: [Fact] = [], written: [(day: String, at: Int, note: Note)] = []
        for t in context.trackers where !jsTruthy(t.value["archivedAt"]) {
            let all = (context.entriesByTracker[t.uri] ?? []).filter { $0.pageDay.map { !Analytics.precedes(days.to, $0) } ?? false }
            let entries = page.inWeek(all), name = t.nameWord(or: "Tracker")
            let reader = WeekReader(t: t, all: all, week: entries, page: page, context: context)
            if let fact = reader.fact() { facts.append(Fact(id: t.uri, name: name, said: fact, days: reader.days)) }
            for e in entries {
                let text = JSText.collapseWS([e.value["title"]?.stringValue, e.value["note"]?.stringValue].compactMap(\.self).joined(separator: " "))
                guard !text.isEmpty else { continue }
                written.append((e.pageDay ?? "", written.count, Note(name: name, text: String(text.prefix(Self.noteLength)))))
            }
        }
        let model = CheckinModel(cal: cal)
        let done = occurrences.compactMap(model.readOccurrence).filter { $0.finished && days.from <= $0.date && $0.date <= days.to }
        for c in checkins?.checkins ?? [] {
            let on = Set(done.filter { $0.checkin == c.id }.map(\.date)).count
            if on > 0 { facts.append(Fact(id: "checkin:\(c.id ?? "")", name: "\(CheckinSetup.checkinName(c)) check-in", said: [pageCount(on, "day", "days")], days: on)) }
        }
        self.facts = facts
        notes = written.sorted { ($1.day, $1.at) < ($0.day, $0.at) }.prefix(Self.maxNotes).map(\.note)
    }
}

/// One tracker's week.
private struct WeekReader {
    let t: TrackerRef
    /// To the week's end.
    let all: [EntryRef]
    let week: [EntryRef]
    let page: PageReader
    let context: ProjectContext

    var days: Int { Set((t.inputWord() == "toggle" ? week.filter { $0.pageNumber > 0 } : week).compactMap(\.pageDay)).count }
    private var onDays: String { pageCount(days, "day", "days") }

    /// nil when nothing was logged.
    func fact() -> [String]? {
        if t.substrate == .project { return steps() }
        guard days > 0 else { return nil }
        return switch t.substrate {
        case .time: [onDays, total(.sum), mostly()].compactMap(\.self) + goal()
        case .list: [counted(), mostly()].compactMap(\.self) + goal()
        case .dataset: workout() ?? [counted()] + goal()
        case .game: [counted(), won()].compactMap(\.self) + goal()
        default: number()
        }
    }

    private func number() -> [String] {
        switch t.inputWord() {
        case "toggle" where !jsTruthy(t.value["connection"]): return ["\(days) of 7 days"] + goal()
        case "rating": return rating() + goal()
        default:
            let figure = switch aggregation {
            case .mean: total(.mean).map { "average \($0)" }
            case .latest: total(.latest).map { "last \($0)" }
            default: total(.sum)
            }
            return [onDays, figure].compactMap(\.self) + goal()
        }
    }

    /// How a week of it reads: a total of what adds up, an average of what has
    /// a mark to keep to, and the last reading of a weight.
    private var aggregation: MetricAggregation {
        let goal = t.goal?.raw, type = goal?["type"]?.stringValue, own = goal?["aggregation"]?.stringValue
        if own == "mean" || type == "range" || (type == "reach" && TrackerPage.latestPerDay(t.goal)) { return .mean }
        if own == "sum" || t.inputWord() == "counter" || jsTruthy(t.value["connection"]) { return .sum }
        switch Figures.measureFor(FigureHolder(t))?.dimension {
        case .distance, .elevation, .volume: return .sum
        default: return .latest
        }
    }

    private func total(_ how: MetricAggregation) -> String? {
        let metric = MetricDef(raw: ["basis": "value", "aggregation": .string(how.rawValue), "period": "week"])
        let text = page.metrics.deriveMetric(t, all, metric, now: page.now, viewer: page.viewer, bars: false).text
        return text.isEmpty ? nil : text
    }

    /// "average 3.4 of 5, lowest Tuesday (2)".
    private func rating() -> [String] {
        let amount = PageAmount(t, page)
        let values = week.compactMap { e in amount.real(of: e).flatMap { value in e.pageDay.map { (day: $0, value: value) } } }
        guard !values.isEmpty else { return [onDays] }
        func figure(_ n: Double) -> String { JSFormat.formatNum(jsRound(n * 10) / 10, locale: page.locale) }
        let mean = values.reduce(0) { $0 + $1.value } / Double(values.count)
        let top = LogSheetState.ratingChoices(t).last.map { " of \(figure($0.value))" } ?? ""
        var out = [onDays, "average \(figure(mean))\(top)"]
        if values.count > 2, let low = values.min(by: { $0.value < $1.value }), values.count(where: { $0.value == low.value }) == 1 {
            out.append("lowest on \(page.dates.weekdayName(low.day)) (\(figure(low.value)))")
        }
        return out
    }

    /// "4 notes", "2 picks", "3 matches".
    private func counted() -> String {
        let noun = GoalText.countNouns(t)
        return pageCount(week.count, noun.one, noun.many)
    }

    /// "mostly Book": what at least half of it was, where there was more than
    /// one thing. A clock's by its time.
    private func mostly() -> String? {
        var tally: [String: Double] = [:], whole = 0.0
        for e in week {
            let weight = t.substrate == .time ? max(0, e.pageNumber) : 1
            whole += weight
            if let word = e.value["choice"]?.stringValue.map(JSText.trim), !word.isEmpty { tally[word, default: 0] += weight }
        }
        guard tally.count > 1, let top = tally.max(by: { ($0.value, $1.key) < ($1.value, $0.key) }), top.value * 2 >= whole else { return nil }
        return "mostly \(top.key)"
    }

    /// "4 runs, 27.5 km", with its weekly goal.
    private func workout() -> [String]? {
        guard let w = TrackerPage.workoutWeek(t, all, now: page.now, cal: page.cal, locale: page.locale, context: context, viewer: page.viewer) else {
            return nil
        }
        var out = [w.countText]
        if let distance = w.distance, distance.value != "0" { out.append(distance.text) }
        if let goal = w.goal { out.append("goal \(goal.target) a week, \(goal.met ? "reached" : "\(goal.left) short")") }
        if let streak = w.streak { out.append(times(streak.done, of: streak.of)) }
        return out
    }

    private func won() -> String? {
        let won = week.count { Units.isString($0.value["result"], "win") }
        return won == 0 ? nil : "\(won) won"
    }

    private func steps() -> [String]? {
        let week = page.week()
        let done = (t.value["milestones"]?.arrayValue ?? []).compactMap { $0.objectValue?["doneAt"]?.stringValue }
            .compactMap { JSDate.parse($0, cal: page.cal) }.map(page.cal.dayKey).count { week.from <= $0 && $0 <= week.to }
        return done == 0 ? nil : [pageCount(done, "step done", "steps done")]
    }

    // MARK: Its goal

    /// A goal that is the week's own, and whether it was reached. Any other is
    /// the tracker's page's to say.
    private func goal() -> [String] {
        guard let goal = t.goal, let type = goal.raw["type"]?.stringValue else { return [] }
        if type == "streak" {
            guard TrackerPage.frequency(goal) == .week else { return [] }
            return [times(t.substrate == .number ? days : week.count, of: TrackerPage.timesPerPeriod(goal))]
        }
        guard type == "reach", TrackerPage.goalScopeOf(goal) == .week else { return [] }
        let status = page.goals.deriveGoalStatus(t, entries: all, now: page.now)
        guard !status.indeterminate, let target = status.target, target.isFinite, target > 0 else { return [] }
        let words = TrackerPage.goalFigureWords(t, goal: goal, locale: page.locale, viewer: page.viewer)
        let current = status.current ?? 0
        let how = status.met == true ? "reached" : current < target ? "\(words.text(target - current, .init())) short" : "not reached"
        return ["goal \(words.text(target, .init(trim: true))) a week, \(how)"]
    }

    private func times(_ n: Int, of target: Int) -> String {
        "goal \(target == 1 ? "once" : "\(target) times") a week, \(n >= target ? "reached" : "\(target - n) short")"
    }
}
