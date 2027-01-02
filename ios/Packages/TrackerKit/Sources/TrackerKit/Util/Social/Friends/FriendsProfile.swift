// Someone's profile (docs/ios/port/06-utils-social.md §2.5, §3.5;
// `src/utils/friendsProfile.js`): its tabs, which the routes read, the words
// in its head, a tile for each of their public trackers, and Discover's kinds.
//
// Every figure comes from what is public: a tracker row from the AppView's
// discovery view, and the entries their public activity carries
// (`FeedItem.entries(from:)`), so a tile only ever sums what anyone could read.

import Foundation

/// A profile's three views, then the two people lists its counts open.
public enum ProfileTab: String, CaseIterable, Sendable, Codable {
    case trackers
    case checkIns = "check-ins"
    case badges, followers, following
}

/// A count and its word, "212 followers", for a link with the figure bold.
public struct CountWords: Sendable, Hashable {
    /// "" while the count isn't known.
    public var figure: String
    public var noun: String

    public init(figure: String, noun: String) {
        self.figure = figure
        self.noun = noun
    }
}

/// A list tile's latest note.
public struct TileQuoteModel: Sendable, Hashable {
    public var text: String
    /// The day key it was logged on.
    public var date: String?

    public init(text: String, date: String?) {
        self.text = text
        self.date = date
    }
}

/// One of someone's public trackers as a tile.
public struct TrackerTile: Sendable, Hashable {
    public var uri: String?
    /// A label id, or "grey".
    public var color: String
    /// The emoji it wears on every screen (D-37): its own, else its stand-in.
    public var emoji: String
    public var title: String
    /// nil with nothing to read: the tile then shows its note, the tracker's
    /// description.
    public var value: String?
    public var unit: String
    /// "this week", "average this week", "lately", …
    public var note: String
    public var quote: TileQuoteModel?

    public init(uri: String?, color: String, emoji: String = "", title: String, value: String? = nil, unit: String = "",
                note: String = "", quote: TileQuoteModel? = nil) {
        self.uri = uri
        self.color = color
        self.emoji = emoji
        self.title = title
        self.value = value
        self.unit = unit
        self.note = note
        self.quote = quote
    }
}

/// A Discover tile's sheet: what Track this too would copy, said before you
/// copy it (`discoverDetails`).
public struct DiscoverDetails: Sendable, Hashable {
    public struct Row: Sendable, Hashable, Identifiable {
        /// `kind`, `goal`, `columns`, `categories`, `choices` or `steps`.
        public var key: String
        public var label: String
        public var value: String
        /// A list of names, which reads under its label rather than beside it.
        public var isWide: Bool

        public var id: String { key }

        public init(key: String, label: String, value: String, isWide: Bool = false) {
            self.key = key
            self.label = label
            self.value = value
            self.isWide = isWide
        }
    }

    /// Its colour, its emoji and its name, as its tile wears them.
    public var tile: TrackerTile
    /// The tracker's own, as written; empty with none.
    public var description: String
    public var rows: [Row]

    public init(tile: TrackerTile, description: String, rows: [Row]) {
        self.tile = tile
        self.description = description
        self.rows = rows
    }
}

/// A kind Discover can narrow to.
public struct DiscoverKind: Sendable, Hashable {
    public var value: String
    public var label: String
    /// What the AppView filters by.
    public var substrate: String
    /// The input method that tells the four number kinds apart.
    public var method: String?
    /// "generic" (A form) or "workout" (A workout).
    public var mode: String?

    public init(value: String, label: String, substrate: String, method: String? = nil, mode: String? = nil) {
        self.value = value
        self.label = label
        self.substrate = substrate
        self.method = method
        self.mode = mode
    }
}

public enum FriendsProfile {
    /// `PROFILE_TABS`, in order; the first is the default.
    public static let profileTabs: [(value: ProfileTab, label: String)] = [
        (.trackers, "Trackers"), (.checkIns, "Check-ins"), (.badges, "Badges"),
    ]

    /// `PEOPLE_TABS`.
    public static let peopleTabs: [ProfileTab] = [.followers, .following]

    /// `profileTab`: an address's tab, in any case and by its older names;
    /// none is Trackers, and anything unknown nil (not found).
    public static func profileTab(_ param: String?) -> ProfileTab? {
        guard let param, !param.isEmpty else { return .trackers }
        let word = GoalText.jsLowerCase(param)
        switch word {
        case "activity", "checkins": return .checkIns
        case "people": return .followers
        default: return ProfileTab.allCases.first { PathText.same($0.rawValue, word) }
        }
    }

    /// Is a tab one of the people lists (a page of its own, not a view)?
    public static func isPeopleTab(_ tab: ProfileTab?) -> Bool {
        tab.map(peopleTabs.contains) ?? false
    }

    // MARK: The head

    /// "212 followers" as its figure and its word. With the count unknown (the
    /// AppView is dark) the figure is "" and the word capitalised, so the link
    /// reads "Followers" rather than a false 0.
    public static func countWords(_ n: Double?, known: Bool, noun: String, locale: Locale) -> CountWords {
        if !known { return CountWords(figure: "", noun: noun.prefix(1).uppercased() + noun.dropFirst()) }
        let count = max(0, Analytics.numberOr0(n))
        let singular = count == 1 && noun != "following" && noun.hasSuffix("s")
        return CountWords(figure: JSFormat.formatNum(count, locale: locale),
                          noun: singular ? String(noun.dropLast()) : noun)
    }

    /// "Level 14 · Dedicated" from someone's XP in the AppView; "" with none.
    public static func levelChip(xp: Double?) -> String {
        guard let xp, xp.isFinite, xp > 0 else { return "" }
        let level = Leveling.fromXp(Int(min(xp, 0x1p53)))
        return "Level \(level.level) · \(level.title)"
    }

    /// "23-day streak", "6-week streak"; "" with none.
    public static func streakWords(_ s: StreakResult?) -> String {
        streakWords(length: s?.length ?? 0, unit: s?.unit ?? .day)
    }

    /// The same for `bestStreak`'s answer.
    public static func streakWords(length: Int, unit: SchedulePeriod) -> String {
        length > 0 ? "\(length)-\(unit == .week ? "week" : "day") streak" : ""
    }

    /// The streak a profile shows, only when its owner chose to show it
    /// (`preferences.showStreak`, D-16): the longest current one across their
    /// check-ins, from their public records. nil with none.
    public static func bestStreak(showStreak: Bool?, config: CheckinsValue?, records: [OccurrenceRecord], now: Date,
                                  model: CheckinModel) -> (length: Int, unit: SchedulePeriod)? {
        guard showStreak == true, let config else { return nil }
        let pause = CheckinOptions(pausedUntil: config.pausedUntil, pauses: config.pauses)
        var best: (length: Int, unit: SchedulePeriod)?
        for checkin in config.checkins ?? [] where checkin.id != nil {
            let streak = model.streak(checkin, records: records, now: now, opts: pause)
            if streak.length > best?.length ?? 0 { best = (streak.length, streak.unit) }
        }
        return best
    }

    // MARK: Tiles

    /// The latest of some entries, whatever order they came in: by day, then by
    /// `createdAt`, then by rkey.
    public static func latestEntry(_ entries: [EntryRef], cal: JSCalendar) -> EntryRef? {
        func day(_ e: EntryRef) -> String { Analytics.truthyString(e.value["date"]) ?? "" }
        func written(_ e: EntryRef) -> Double { JSDate.parseMs(e.value["createdAt"]?.stringValue, cal: cal) ?? 0 }
        var best: EntryRef?
        for entry in entries {
            guard let held = best else {
                best = entry
                continue
            }
            let (a, b) = (day(held), day(entry))
            if !JSText.utf8Equal(a, b) {
                if Analytics.precedes(a, b) { best = entry }
                continue
            }
            let (from, to) = (written(held), written(entry))
            if to > from || to == from && Analytics.precedes(held.rkey, entry.rkey) { best = entry }
        }
        return best
    }

    /// One of someone's public trackers as a tile. `entries` are that
    /// tracker's public entries, which may be few or none.
    ///
    /// - a time tracker: the week's total, or its average day when the goal
    ///   averages ("7h 20m", "average this week");
    /// - an amount or a count: the week's total or average as its goal reads,
    ///   else the latest ("today", or "last logged" for an earlier day);
    /// - a rating: the week's average ("3.4", "of 5"); a yes/no: the days done;
    /// - a list: its latest note as a quote; a form: the week's rows; a game:
    ///   its matches; a project: its steps done ("5", "of 9 steps");
    /// - a workout: the week's distance where its column is public, else its
    ///   count in its sport's nouns ("3 runs").
    ///
    /// With nothing to read it shows the tracker's description. `partial` says
    /// the entries may not reach back to Monday: the figures then read
    /// "lately", so an undercount never stands as the week's total.
    public static func trackerTile(_ row: DiscoveryRow, entries: [EntryRef], now: Date, partial: Bool = false,
                                   dates: Dates, locale: Locale, viewer: UnitsViewer) -> TrackerTile {
        var tile = weekTile(row, entries, now: now, dates: dates, locale: locale, viewer: viewer)
        if partial, tile.note.hasSuffix("this week") {
            tile.note = tile.note.dropLast("this week".count) + "lately"
        }
        return tile
    }

    /// What every tile of someone's tracker starts from: its colour, its
    /// emoji and its name, and nothing to read yet.
    private static func tileBase(_ row: DiscoveryRow) -> TrackerTile {
        let v = row.record ?? [:]
        // The discovery row's name stands in for a record without one.
        let named = text(v["name"]) == nil ? v.merging(text(row.name).map { ["name": .string($0)] } ?? [:]) { $1 } : v
        return TrackerTile(uri: text(row.uri), color: TrackerLabels.labelOf(v["color"]?.stringValue)?.rawValue ?? "grey",
                           emoji: TrackerGlyph.emoji(for: GlyphSubject(substrate: substrateWord(row), value: TrackerValue(raw: named))),
                           title: text(v["name"]) ?? text(row.name) ?? "A tracker")
    }

    private static func weekTile(_ row: DiscoveryRow, _ entries: [EntryRef], now: Date, dates: Dates, locale: Locale,
                                 viewer: UnitsViewer) -> TrackerTile {
        let v = row.record ?? [:]
        var tile = tileBase(row)
        func described() -> TrackerTile {
            tile.note = JSText.trim(text(v["description"]) ?? row.description ?? "")
            return tile
        }
        func filled(_ value: String?, _ unit: String = "", _ note: String = "this week") -> TrackerTile {
            (tile.value, tile.unit, tile.note) = (value, unit, note)
            return tile
        }
        let substrate = substrateWord(row)
        if substrate == "project" {
            let steps = v["milestones"]?.arrayValue ?? []
            if steps.isEmpty { return described() }
            // A linked step's completion is derived, and its tracker isn't here to say.
            let done = steps.filter { step in
                step.objectValue.map { jsTruthy($0["done"]) && !jsTruthy($0["trackerUri"]) } ?? false
            }.count
            return filled(String(done), "of \(steps.count) steps", "")
        }
        if substrate == "list" {
            func words(_ e: EntryRef) -> String { JSText.trim(text(e.value["note"]) ?? text(e.value["title"]) ?? "") }
            guard let last = latestEntry(entries.filter { !words($0).isEmpty }, cal: dates.cal) else { return described() }
            tile.quote = TileQuoteModel(text: words(last), date: text(last.value["date"]))
            return tile
        }

        let columns = dates.weekWindow(anchor: now, now: now).cols
        guard let monday = columns.first?.key, let today = (columns.first(where: \.today) ?? columns.last)?.key else {
            return described()
        }
        let week = entries.filter { entry in
            guard let day = entry.value["date"]?.stringValue else { return false }
            return !Analytics.precedes(day, monday) && !Analytics.precedes(today, day)
        }
        if week.isEmpty { return described() }
        func stored(_ e: EntryRef) -> Double { Analytics.numberOr0(e.value["value"]) }
        func daysLogged(_ list: [EntryRef]) -> Int { Set(list.compactMap { $0.value["date"]?.stringValue }).count }
        let goal = v["goal"]?.objectValue
        let reach = goal?["type"]?.stringValue == "reach" ? Analytics.truthyString(goal?["aggregation"]) ?? "latest" : nil

        switch substrate {
        case "time":
            let seconds = week.reduce(0) { $0 + stored($1) }
            guard reach == "mean" else { return filled(DurationText.formatDurationPadded(seconds)) }
            let day = jsRound(seconds / Double(daysLogged(week)))
            return filled(DurationText.formatDurationPadded(day), "", "average this week")
        case "dataset":
            let holder = formHolder(row)
            guard Workout.isWorkout(holder) else { return filled(String(week.count), week.count == 1 ? "row" : "rows") }
            if let far = weekDistance(holder, week: week, entries: entries, now: now, dates: dates, viewer: viewer) {
                return filled(far.figure, far.unit)
            }
            let sport = Workout.sportEntry(of: holder)
            return filled(String(week.count), week.count == 1 ? sport.noun : sport.plural)
        case "game":
            return filled(String(week.count), week.count == 1 ? "match" : "matches")
        default:
            break
        }

        let method = inputMethod(of: v)
        let scale = v["scale"]?.intValue ?? 0
        let amounts = week.map { fromStored(stored($0), scale: scale) }
        let sum = amounts.reduce(0, +)
        if method == "toggle" {
            let days = daysLogged(week.filter { stored($0) >= 1 })
            return filled(String(days), days == 1 ? "day" : "days")
        }
        if method == "rating" {
            let max = jsNumber(v["rating"]?.objectValue?["max"])
            return filled(fixed(sum / Double(amounts.count), scale: 1, locale: locale),
                          max.isFinite ? "of \(jsNumberString(max))" : "", "average this week")
        }
        // The row's URI names the owner, who reads their own pin; anyone else
        // reads their own system.
        let holder = FigureHolder(uri: row.uri, value: v)
        let measured = Figures.isMeasured(holder)
        func figure(_ real: Double) -> String? {
            measured ? Figures.measuredFigure(holder, real, FigureOpts(bare: true), viewer: viewer)
                : fixed(real, scale: scale, locale: locale)
        }
        // One of what a source counts is singular, by the figure it prints: an
        // average of 1.2 posts reads "1 post" on whole numbers.
        var named = v
        named["unit"] = .string(text(v["unit"]) ?? row.unit ?? "")
        func amount(_ real: Double, _ note: String = "this week") -> TrackerTile {
            filled(figure(real), measured ? Figures.figureUnit(holder, viewer: viewer)
                : Connections.unitFor(value: named, rounded(real, scale: scale)), note)
        }
        if reach == "sum" { return amount(sum) }
        if reach == "mean" { return amount(sum / Double(amounts.count), "average this week") }
        guard let latest = latestEntry(week, cal: dates.cal) else { return described() }
        return amount(fromStored(stored(latest), scale: scale),
                      latest.value["date"]?.stringValue == today ? "today" : "last logged")
    }

    /// `WORKOUT_DISTANCE`: the week's distance, the reading a workout's own page
    /// leads with.
    private static let distanceThisWeek = MetricDef(raw: [
        "basis": "field", "field": "distance", "aggregation": "sum", "period": "week",
    ])

    /// A workout's distance this week, in the viewer's units. nil unless its
    /// distance column is public, whatever an entry holds, and a row this week
    /// says how far.
    private static func weekDistance(_ t: TrackerRef, week: [EntryRef], entries: [EntryRef], now: Date, dates: Dates,
                                     viewer: UnitsViewer) -> (figure: String, unit: String)? {
        guard let column = (t.tracker.fields ?? []).first(where: { $0.key == "distance" }),
              FieldPrivacy.fieldOnBroadcast(t, .column(column)),
              week.contains(where: { row in
                  (row.value["fields"]?.arrayValue ?? []).contains {
                      $0.objectValue?["key"]?.stringValue == "distance" && !Units.isNullish($0.objectValue?["value"])
                  }
              }) else { return nil }
        let far = TrackerMetrics(cal: dates.cal, locale: dates.words.locale, words: dates.words)
            .deriveMetric(t, entries, distanceThisWeek, now: now, viewer: viewer)
        return far.broken || far.value == nil ? nil : (far.figure, far.unit)
    }

    // MARK: Discover

    /// `DISCOVER_KINDS`: the kinds Discover can narrow to, in D7's order.
    public static let discoverKinds: [DiscoverKind] = [
        DiscoverKind(value: "all", label: "Any kind", substrate: "all"),
        DiscoverKind(value: "toggle", label: "Yes or no", substrate: "number", method: "toggle"),
        DiscoverKind(value: "counter", label: "A count", substrate: "number", method: "counter"),
        DiscoverKind(value: "value", label: "An amount", substrate: "number", method: "value"),
        DiscoverKind(value: "rating", label: "A rating", substrate: "number", method: "rating"),
        DiscoverKind(value: "time", label: "Time spent", substrate: "time"),
        DiscoverKind(value: "list", label: "Notes", substrate: "list"),
        DiscoverKind(value: "dataset", label: "A form", substrate: "dataset", mode: "generic"),
        DiscoverKind(value: "workout", label: "A workout", substrate: "dataset", mode: "workout"),
        DiscoverKind(value: "project", label: "A project", substrate: "project"),
        DiscoverKind(value: "game", label: "A game", substrate: "game"),
    ]

    /// What kind of tracker a row is, in New tracker's words.
    public static func kindWords(_ row: DiscoveryRow) -> String {
        switch substrateWord(row) {
        case "time": return "Time spent"
        case "list": return "Notes"
        case "dataset": return Workout.isWorkout(formHolder(row)) ? "A workout" : "A form"
        case "project": return "A project"
        case "game": return "A game"
        default: break
        }
        return switch inputMethod(of: row.record ?? [:]) {
        case "toggle": "Yes or no"
        case "counter": "A count"
        case "rating": "A rating"
        default: "An amount"
        }
    }

    /// A Discover tile: the tracker's colour, emoji and name, and what kind it
    /// is ("An amount", "A form", "Notes") as its note. Nothing of how its
    /// owner set it up or how they are doing: no goal, no description, no
    /// columns, no steps done. Those are on the tracker once you track it.
    public static func discoverTile(_ row: DiscoveryRow) -> TrackerTile {
        var tile = tileBase(row)
        tile.note = kindWords(row)
        return tile
    }

    /// `discoverDetails(row)`: a Discover tile's sheet. The tile's colour,
    /// emoji and name, the tracker's description, and its rows: the kind as
    /// the tile says it, the goal as someone else's tracker page says it
    /// (`TrackerPage.goalRowWords`; a project has none), then how it is set
    /// up: a form's or a workout's columns, a clock's categories, a notes
    /// tracker's choices, each by name, and how many steps a project has.
    /// Everything is the public record's: nothing of its owner's entries, and
    /// a column kept in their private space is named, as its name is in the
    /// record and comes with the copy.
    public static func discoverDetails(_ row: DiscoveryRow, now: Date, cal: JSCalendar, locale: Locale,
                                       viewer: UnitsViewer) -> DiscoverDetails {
        let v = row.record ?? [:]
        let substrate = substrateWord(row)
        var rows = [DiscoverDetails.Row(key: "kind", label: "Kind", value: kindWords(row))]
        let tracker = TrackerRef(uri: row.uri, rkey: "", collection: Substrate(rawValue: substrate)?.collection.nsid ?? "", value: v)
        if let goal = TrackerPage.goalRowWords(tracker, now: now, cal: cal, locale: locale, viewer: viewer) {
            rows.append(.init(key: "goal", label: "Goal", value: goal))
        }
        func list(_ key: String, _ label: String, _ names: [String]) {
            if !names.isEmpty { rows.append(.init(key: key, label: label, value: names.joined(separator: ", "), isWide: true)) }
        }
        switch substrate {
        case "dataset":
            list("columns", "Columns", names(v["fields"]) { field in
                let column = field.objectValue
                return jsTruthy(column?["label"]) ? column?["label"] : column?["key"]
            })
        case "time": list("categories", "Categories", names(v["categories"]))
        case "list": list("choices", "Choices", names(v["vocabulary"]))
        case "project":
            let steps = v["milestones"]?.arrayValue?.count ?? 0
            if steps > 0 { rows.append(.init(key: "steps", label: "Steps", value: String(steps))) }
        default: break
        }
        return DiscoverDetails(tile: tileBase(row), description: JSText.trim(text(v["description"]) ?? row.description ?? ""), rows: rows)
    }

    /// `namesOf`: the names in a list a record keeps, as written, less the
    /// empty ones (`String(x ?? '').trim()`).
    private static func names(_ list: JSONValue?, _ name: (JSONValue) -> JSONValue? = { $0 }) -> [String] {
        (list?.arrayValue ?? []).compactMap { item in
            guard let named = name(item), named != .null else { return nil }
            let words = JSText.trim(jsString(named))
            return words.isEmpty ? nil : words
        }
    }

    /// Does a row match one of `discoverKinds` (by its value)? The AppView
    /// filters by substrate; the four number kinds are told apart here by their
    /// input method (an amount also takes the old timer input), and a form from
    /// a workout by its mode. An unknown kind matches everything.
    public static func matchesKind(_ row: DiscoveryRow, kind: String) -> Bool {
        guard let kind = discoverKinds.first(where: { $0.value == kind }), kind.value != "all" else { return true }
        if substrateWord(row) != kind.substrate { return false }
        if let mode = kind.mode { return Workout.isWorkout(formHolder(row)) == (mode == "workout") }
        guard let wanted = kind.method else { return true }
        let method = inputMethod(of: row.record ?? [:]) ?? "value"
        return method == wanted || wanted == "value" && method == "timer"
    }

    // MARK: Names

    /// A tile's accessible name: "Run, 32.1 km this week".
    public static func tileLabel(_ tile: TrackerTile?) -> String {
        guard let tile else { return "" }
        let figure = [tile.value ?? "", tile.unit, tile.note].filter { !$0.isEmpty }.joined(separator: " ")
        return figure.isEmpty ? tile.title : "\(tile.title), \(figure)"
    }

    /// Names that tell tiles apart for a screen reader, one per row: each
    /// title, with whose it is where `ownerOf` says ("Run by
    /// @jonas.bsky.social"), then a count where two still read the same
    /// ("Run (2)").
    public static func tileNames(_ rows: [DiscoveryRow], titleOf: ((DiscoveryRow) -> String?)? = nil,
                                 ownerOf: ((DiscoveryRow) -> String?)? = nil) -> [String] {
        let names = rows.map { row -> String in
            let given = titleOf.map { $0(row) } ?? text(row.record?["name"]) ?? row.name
            let title = JSText.trim(given ?? "")
            let owner = JSText.trim(ownerOf?(row) ?? "")
            let name = title.isEmpty ? "A tracker" : title
            return owner.isEmpty ? name : "\(name) by \(owner)"
        }
        // Names compare as JS strings do, by their code units.
        var seen: [[UInt8]: Int] = [:]
        return names.map { name in
            let nth = seen[Array(name.utf8), default: 0] + 1
            seen[Array(name.utf8)] = nth
            return nth == 1 ? name : "\(name) (\(nth))"
        }
    }

    // MARK: Reading a row

    /// The row's kind, else its record's, else a number.
    private static func substrateWord(_ row: DiscoveryRow) -> String {
        text(row.kind) ?? text(row.record?["substrate"]) ?? "number"
    }

    /// An old time tracker carries categories and no input method.
    private static func inputMethod(of v: JSONObject) -> String? {
        text(v["inputMethod"]) ?? (v["categories"]?.arrayValue == nil ? nil : "clock")
    }

    /// The row's form as `Workout`, `FieldPrivacy` and the metrics read one.
    private static func formHolder(_ row: DiscoveryRow) -> TrackerRef {
        TrackerRef(uri: row.uri, rkey: "", collection: Substrate.dataset.collection.nsid, value: row.record ?? [:])
    }

    /// `fmt`: a real value at its tracker's precision, at most two decimals.
    private static func fixed(_ real: Double, scale: Int, locale: Locale) -> String {
        JSLocaleNumber.fixed(rounded(real, scale: scale), digits: min(max(0, scale), 2), locale: locale)
    }

    private static func rounded(_ real: Double, scale: Int) -> Double {
        let power = Scale.pow10[min(max(0, scale), 2)]
        return jsRound(real * power) / power
    }

    /// `x || null` for a string.
    private static func text(_ v: JSONValue?) -> String? { text(v?.stringValue) }

    private static func text(_ s: String?) -> String? {
        guard let s, !s.isEmpty else { return nil }
        return s
    }
}
