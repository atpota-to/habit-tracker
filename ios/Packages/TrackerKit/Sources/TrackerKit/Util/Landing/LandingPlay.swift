// The landing's sample week, pressed (docs/ios/port/05-utils-trackers.md
// §2.32.3; `src/utils/landingPlay.js`; vectors §5.13.6; 00 C-308). A visitor
// can press six of the sample's tiles, and each press is an entry in the
// sample as the store would write it, run through the board's own tile model
// again, so what moves is what the app would draw. Nothing is written
// anywhere: the presses are a value the screen holds, and the next launch
// forgets them.
//
// The sample is a Sunday evening with tonight's check-in still to come, so a
// press answers tonight:
//
//   run      the dashed bar: the run that reaches the week's goal, on or off;
//            the challenge's standings count it
//   water    one more glass, up to the day's goal, then back to where it was
//   stretch  today's box, on or off
//   mood     today's rating: the scale's top two, then none
//   reading  the clock, which is running when the page opens: Stop logs the
//            session, Start runs it again
//   kitchen  the next step, until every step is done, then back
//
// What a press has to work with is read off the sample's own tiles (`room`),
// never typed here. Weight and Garden log take none.
//
// The JS's `nowMs` is a `Date` here, the real clock's, which only the reading
// clock reads: the sample itself stays at its Sunday evening.

import Foundation

/// The presses so far.
public struct LandingPlay: Sendable, Hashable {
    /// The reading clock.
    public struct Clock: Sendable, Hashable {
        /// When it was started; nil while it is stopped.
        public var since: Date?
        /// The sessions it has logged, in whole seconds.
        public var sessions: [Int]

        public init(since: Date?, sessions: [Int] = []) {
            self.since = since
            self.sessions = sessions
        }
    }

    public var run = false
    public var stretch = false
    /// Today's rating; nil for none.
    public var mood: Double?
    /// Glasses added tonight.
    public var water = 0
    /// Steps ticked tonight.
    public var steps = 0
    public var clock: Clock

    public init(run: Bool = false, stretch: Bool = false, mood: Double? = nil, water: Int = 0, steps: Int = 0, clock: Clock) {
        self.run = run
        self.stretch = stretch
        self.mood = mood
        self.water = water
        self.steps = steps
        self.clock = clock
    }
}

/// `playRoom(model)`: what each press has to work with.
public struct LandingPlayRoom: Sendable, Hashable {
    /// The km that reach the week's goal (the dashed bar); 0 for none.
    public var run: Double = 0
    /// Glasses left to the day's goal.
    public var water = 0
    /// Whether today's box is still to come.
    public var stretch = false
    /// The ratings a press steps through; none when today is rated.
    public var moods: [Double] = []
    /// The project's steps still to do.
    public var steps = 0
    /// Whether there is a clock to run.
    public var reading = false

    public init(run: Double = 0, water: Int = 0, stretch: Bool = false, moods: [Double] = [], steps: Int = 0, reading: Bool = false) {
        self.run = run
        self.water = water
        self.stretch = stretch
        self.moods = moods
        self.steps = steps
        self.reading = reading
    }
}

/// What a press on a tile is called.
public struct LandingPress: Sendable, Hashable {
    public var key: String
    /// The tile's own words first ("Water. Add 1").
    public var label: String
    /// For the two that are on or off; nil for the rest.
    public var pressed: Bool?

    public init(key: String, label: String, pressed: Bool? = nil) {
        self.key = key
        self.label = label
        self.pressed = pressed
    }
}

/// The reading tile's line.
public struct LandingClockLine: Sendable, Hashable {
    public var running: Bool
    /// "Running · 12:04", or "1h 18m today".
    public var text: String
    /// "Running for 12 minutes 4 seconds"; nil while it is stopped.
    public var spoken: String?

    public init(running: Bool, text: String, spoken: String? = nil) {
        self.running = running
        self.text = text
        self.spoken = spoken
    }
}

/// A tile of the board as pressed.
public struct LandingPlayedTile: Sendable, Hashable, Identifiable {
    public var tracker: TrackerRef
    public var model: TileModel
    /// nil for a tile that takes no press.
    public var press: LandingPress?
    /// The reading tile's alone.
    public var clock: LandingClockLine?
    /// The sample's own, whatever the presses did to the record.
    public var id: String { tracker.uri }

    public init(tracker: TrackerRef, model: TileModel, press: LandingPress? = nil, clock: LandingClockLine? = nil) {
        self.tracker = tracker
        self.model = model
        self.press = press
        self.clock = clock
    }
}

/// `playedLanding`'s board.
public struct LandingPlayed: Sendable, Hashable {
    public var tiles: [LandingPlayedTile]
    public var challenge: LandingChallenge

    public init(tiles: [LandingPlayedTile], challenge: LandingChallenge) {
        self.tiles = tiles
        self.challenge = challenge
    }
}

public enum LandingPlayRules {
    /// `PLAY_KEYS`: the tiles that take a press, by their tracker's rkey.
    public static let keys = ["run", "water", "stretch", "mood", "reading", "kitchen"]
    /// `CLOCK_HEAD_START`: how long the reading clock has run when the page
    /// opens, in seconds.
    public static let clockHeadStart = 12 * 60
    /// `LANDING_CHALLENGE`'s own figures, by row.
    private static let standings: [String: Double] = ["jb": 58.3, "mo": 52, "you": 47.6]

    // MARK: The presses

    /// `startPlay(nowMs)`: nothing answered tonight, the reading clock running.
    public static func start(_ now: Date) -> LandingPlay {
        LandingPlay(clock: .init(since: Date(timeIntervalSince1970: (millis(now) - Double(clockHeadStart) * 1000) / 1000)))
    }

    /// `clockSeconds(play, nowMs)`: whole seconds the clock has run; 0 while
    /// it is stopped.
    public static func clockSeconds(_ play: LandingPlay, now: Date) -> Int {
        guard let since = play.clock.since else { return 0 }
        return max(0, Int(((millis(now) - millis(since)) / 1000).rounded(.down)))
    }

    /// A date as the JS holds it: whole milliseconds. Two `Date`s a round
    /// number of seconds apart can differ by a hair less.
    private static func millis(_ date: Date) -> Double { (date.timeIntervalSince1970 * 1000).rounded() }

    private static func tile(_ model: LandingScreen, _ key: String) -> LandingTile? {
        model.tiles.first { $0.tracker.rkey == key }
    }

    /// The project's steps still to do, in their order.
    private static func undone(_ tracker: TrackerRef?) -> [JSONObject] {
        (tracker?.tracker.milestonesRaw ?? []).compactMap(\.objectValue).filter { !jsTruthy($0["done"]) }
            .stableSorted { order($0) < order($1) }
    }

    private static func order(_ step: JSONObject) -> Double {
        let n = jsNumber(step["order"])
        return n.isNaN ? 0 : n
    }

    private static func ratingMax(_ tracker: TrackerRef?) -> Double {
        let n = jsNumber(tracker?.value["rating"]?.objectValue?["max"])
        return tracker?.value["rating"]?.objectValue?["max"] != nil && n.isFinite ? n : 5
    }

    private static func ratingMin(_ tracker: TrackerRef?) -> Double {
        let n = jsNumber(tracker?.value["rating"]?.objectValue?["min"])
        return tracker?.value["rating"]?.objectValue?["min"] != nil && n.isFinite ? n : 1
    }

    /// `playRoom(model)`.
    public static func room(_ model: LandingScreen) -> LandingPlayRoom {
        var room = LandingPlayRoom()
        if case .bars(let bars)? = tile(model, "run")?.model.chart {
            // `Number(chart.pending) > 0`: an amount is itself, a bare `true` 1.
            switch bars.pending {
            case .amount(let left) where left > 0: room.run = left
            case .half: room.run = 1
            default: break
            }
        }
        if case .ring(let value, let max, _)? = tile(model, "water")?.model.chart {
            room.water = Swift.max(0, Int(jsRound(max - value)))
        }
        if case .boxes(let days)? = tile(model, "stretch")?.model.chart { room.stretch = days.contains(.pending) }
        let mood = tile(model, "mood")
        if case .line(let line)? = mood?.model.chart, line.pending {
            let max = ratingMax(mood?.tracker)
            room.moods = [max - 1, max]
        }
        room.steps = undone(tile(model, "kitchen")?.tracker).count
        room.reading = tile(model, "reading")?.tracker.substrate == .time
        return room
    }

    /// The rating the next press on Mood gives: the next of `room.moods`,
    /// then none.
    private static func nextMood(_ play: LandingPlay, _ room: LandingPlayRoom) -> Double? {
        let i = play.mood.flatMap { room.moods.firstIndex(of: $0) } ?? -1
        return i + 1 < room.moods.count ? room.moods[i + 1] : nil
    }

    /// `pressPlay(play, key, room, nowMs)`: the presses after one more on
    /// `key`; the same value when the press does nothing.
    public static func press(_ play: LandingPlay, _ key: String, room: LandingPlayRoom, now: Date) -> LandingPlay {
        var next = play
        switch key {
        case "run": if room.run != 0 { next.run.toggle() }
        case "stretch": if room.stretch { next.stretch.toggle() }
        case "mood": if !room.moods.isEmpty { next.mood = nextMood(play, room) }
        case "water": if room.water != 0 { next.water = (play.water + 1) % (room.water + 1) }
        case "kitchen": if room.steps != 0 { next.steps = (play.steps + 1) % (room.steps + 1) }
        case "reading":
            guard room.reading else { break }
            if play.clock.since == nil {
                next.clock.since = Date(timeIntervalSince1970: millis(now) / 1000)
            } else {
                let seconds = clockSeconds(play, now: now)
                next.clock.since = nil
                if seconds > 0 { next.clock.sessions.append(seconds) }
            }
        default: break
        }
        return next
    }

    // MARK: The sample with the presses in it

    private struct Played {
        var trackers: [TrackerRef]
        var entries: [String: [EntryRef]]
    }

    private static func number(_ n: Double) -> JSONValue {
        n == n.rounded() && abs(n) < 0x1p53 ? .int(Int(n)) : .double(n)
    }

    /// Each press an entry dated the sample's own evening (a copy of one of
    /// the tracker's entries, so it has the store's shape), the ticked steps
    /// on the project's record. The sample itself is never changed.
    private static func playedSample(_ model: LandingScreen, _ play: LandingPlay, _ room: LandingPlayRoom) -> Played {
        let sample = model.sample, at = JSONValue.string(ISOTime.string(model.moment)), today = sample.today
        var entries = sample.entriesByTracker
        func add(_ t: TrackerRef, _ rkey: String, _ fields: JSONObject) {
            let list = entries[t.uri] ?? [], like = list.first
            var value = like?.value ?? ["tracker": .string(t.uri)]
            value["date"] = .string(today)
            value["createdAt"] = at
            value.merge(fields) { _, new in new }
            let uri = like.map { record in
                record.uri.lastIndex(of: "/").map { String(record.uri[...$0]) + rkey } ?? rkey
            } ?? "\(t.uri)/\(rkey)"
            entries[t.uri] = list + [RepoRecord(uri: uri, rkey: rkey, collection: like?.collection ?? TrackerCollection.entry.nsid,
                                                space: like?.space, value: value)]
        }
        func tracker(_ key: String) -> TrackerRef? { tile(model, key)?.tracker }
        func stored(_ real: Double, _ t: TrackerRef) -> JSONValue { .int(toStored(real, scale: t.tracker.effectiveScale) ?? 0) }

        if play.run, room.run != 0, let t = tracker("run") { add(t, "play-run", ["value": stored(room.run, t)]) }
        if play.stretch, room.stretch, let t = tracker("stretch") { add(t, "play-stretch", ["value": 1]) }
        if let mood = play.mood, !room.moods.isEmpty, let t = tracker("mood") { add(t, "play-mood", ["value": number(mood)]) }
        if play.water != 0, room.water != 0, let t = tracker("water") {
            // One datapoint a day: today's glasses are the entry's own figure, moved on.
            let step = stored(Double(play.water), t)
            var list = entries[t.uri] ?? []
            if let i = list.firstIndex(where: { $0.value["date"] == .string(today) }) {
                let had = jsNumber(list[i].value["value"])
                list[i].value["value"] = number((had.isNaN ? 0 : had) + jsNumber(step))
                entries[t.uri] = list
            } else {
                add(t, "play-water", ["value": step])
            }
        }
        if room.reading, let t = tracker("reading") {
            let category = t.tracker.categories?.first
            for (k, seconds) in play.clock.sessions.enumerated() {
                var fields: JSONObject = [
                    "value": .int(seconds),
                    "startedAt": .string(ISOTime.string(model.moment.addingTimeInterval(-Double(seconds)))),
                    "endedAt": at,
                ]
                if let category, !category.isEmpty { fields["choice"] = .string(category) }
                add(t, "play-reading-\(k + 1)", fields)
            }
        }
        var trackers = sample.trackers
        if play.steps != 0, room.steps != 0, let kitchen = tracker("kitchen") {
            let ticked = Set(undone(kitchen).prefix(play.steps).compactMap { $0["id"] })
            var next = kitchen
            next.value["milestones"] = .array((kitchen.tracker.milestonesRaw ?? []).map { step in
                guard var m = step.objectValue, let id = m["id"], ticked.contains(id) else { return step }
                m["done"] = true
                m["doneAt"] = at
                return .object(m)
            })
            trackers = trackers.map { $0.uri == kitchen.uri ? next : $0 }
        }
        return Played(trackers: trackers, entries: entries)
    }

    // MARK: What a press is called

    /// A name starts with the tile's own words; the on-or-off ones keep one
    /// name and say which by `pressed`.
    private static func pressFor(_ key: String, _ base: LandingTile, _ tracker: TrackerRef, _ play: LandingPlay,
                                 _ room: LandingPlayRoom, locale: Locale, viewer: UnitsViewer) -> LandingPress? {
        let named = base.tracker.tracker.name
        let name = named.isEmpty ? "Untitled" : named
        func num(_ n: Double) -> String { JSFormat.formatNum(n, locale: locale) }
        switch key {
        case "run":
            guard room.run != 0, case .bars(let bars)? = base.model.chart else { return nil }
            let amount = bars.format?.text(room.run, viewer: viewer, locale: locale) ?? jsNumberString(room.run)
            return LandingPress(key: key, label: "\(name), \(amount) logged today", pressed: play.run)
        case "stretch":
            return room.stretch ? LandingPress(key: key, label: "\(name) done today", pressed: play.stretch) : nil
        case "mood":
            guard !room.moods.isEmpty else { return nil }
            guard let next = nextMood(play, room) else { return LandingPress(key: key, label: "\(name). Clear today’s rating") }
            let labels = base.tracker.value["rating"]?.objectValue?["labels"]?.arrayValue ?? []
            let at = next - ratingMin(base.tracker)
            let word = at == at.rounded() && at >= 0 && Int(at) < labels.count && jsTruthy(labels[Int(at)])
                ? jsString(labels[Int(at)]) : num(next)
            return LandingPress(key: key, label: "\(name). Rate today \(word)")
        case "water":
            guard room.water != 0, case .ring(let value, _, _)? = base.model.chart else { return nil }
            let step = (base.model.action?.step ?? 0) > 0 ? base.model.action?.step ?? 1 : 1
            let unit = base.tracker.tracker.unit ?? ""
            let back = unit.isEmpty ? num(value) : "\(num(value)) \(unit)"
            return LandingPress(key: key, label: play.water < room.water ? "\(name). Add \(num(step))" : "\(name). Back to \(back)")
        case "kitchen":
            guard room.steps != 0 else { return nil }
            if let next = undone(tracker).first {
                let title = jsTruthy(next["title"]) ? jsString(next["title"]) : "the next step"
                return LandingPress(key: key, label: "\(name). Tick \(title)")
            }
            return LandingPress(key: key, label: "\(name). Untick the last \(room.steps == 1 ? "step" : "\(room.steps) steps")")
        case "reading":
            guard room.reading else { return nil }
            return LandingPress(key: key, label: play.clock.since != nil ? "\(name). Stop the clock" : "\(name). Start the clock")
        default:
            return nil
        }
    }

    // MARK: The board as pressed

    private static func ordinal(_ n: Int) -> String {
        if (11 ... 13).contains(n % 100) { return "\(n)th" }
        return switch n % 10 {
        case 1: "\(n)st"
        case 2: "\(n)nd"
        case 3: "\(n)rd"
        default: "\(n)th"
        }
    }

    /// "1 hour 2 minutes 5 seconds", its empty parts left out.
    private static func spoken(_ seconds: Int) -> String {
        let t = max(0, seconds)
        func part(_ n: Int, _ word: String) -> String? { n == 0 ? nil : "\(n) \(word)\(n == 1 ? "" : "s")" }
        let parts = [part(t / 3600, "hour"), part(t % 3600 / 60, "minute"), part(t % 60, "second")].compactMap { $0 }
        return parts.isEmpty ? "0 seconds" : parts.joined(separator: " ")
    }

    /// `playedChallenge(play, room)`: the standings with tonight's run in
    /// them, the rows ranked again, the line in ranks, never names. Without
    /// the run it is `LandingModel.challenge` itself.
    public static func challenge(_ play: LandingPlay, room: LandingPlayRoom, locale: Locale) -> LandingChallenge {
        let base = LandingModel.challenge(locale)
        let extra = play.run ? room.run : 0
        guard extra != 0, !extra.isNaN else { return base }
        func km(_ row: LandingChallenge.Row) -> Double {
            let n = standings[row.id] ?? 0
            return row.id == "you" ? jsRound((n + extra) * 10) / 10 : n
        }
        func fixed(_ n: Double) -> String { JSFormat.formatFixed(n, 1, locale: locale) }
        let ranked = base.rows.map { (row: $0, km: km($0)) }.stableSorted { $0.km > $1.km }
        let top = ranked[0].km
        let rows = ranked.enumerated().map { i, r in
            LandingChallenge.Row(id: r.row.id, rank: i + 1, name: r.row.name, initials: r.row.initials, value: fixed(r.km),
                                 fraction: top > 0 ? r.km / top : 0, you: r.row.you)
        }
        let i = ranked.firstIndex { $0.row.you } ?? 0
        func gap(_ a: Double, _ b: Double) -> String { "\(fixed(abs(a - b))) \(base.unit)" }
        let line = i == 0
            ? "Now 1st. \(gap(ranked[0].km, ranked[1].km)) ahead of 2nd."
            : "Now \(ordinal(i + 1)). \(gap(ranked[i - 1].km, ranked[i].km)) to \(ordinal(i))."
        return LandingChallenge(name: base.name, meta: base.meta, unit: base.unit, color: base.color, rows: rows, line: line)
    }

    /// `playedLanding(model, play, nowMs)`: the board as pressed. With
    /// nothing pressed and the clock stopped, the tiles are the model's own.
    public static func played(_ model: LandingScreen, _ play: LandingPlay, now: Date, cal: JSCalendar, locale: Locale,
                              viewer: UnitsViewer) -> LandingPlayed {
        let room = room(model)
        let live = clockSeconds(play, now: now)
        let sample = playedSample(model, play, room)
        let ctx = ProjectContext(trackers: sample.trackers, entriesByTracker: sample.entries)
        let tiles = model.tiles.map { base -> LandingPlayedTile in
            let key = base.tracker.rkey
            let tracker = sample.trackers.first { $0.uri == base.tracker.uri } ?? base.tracker
            guard keys.contains(key), let press = pressFor(key, base, tracker, play, room, locale: locale, viewer: viewer) else {
                return LandingPlayedTile(tracker: base.tracker, model: base.model)
            }
            let entries = sample.entries[tracker.uri] ?? []
            let tile = BoardTiles.tileModel(tracker, entries, now: model.moment, ctx: ctx, liveSeconds: key == "reading" ? live : 0,
                                            device: nil, viewer: viewer, cal: cal, locale: locale)
            var clock: LandingClockLine?
            if key == "reading" {
                if play.clock.since != nil {
                    clock = LandingClockLine(running: true, text: "Running · \(DurationText.formatClock(Double(live)))",
                                             spoken: "Running for \(spoken(live))")
                } else {
                    let today = entries.filter { $0.value["date"] == .string(model.sample.today) }.reduce(0.0) { sum, entry in
                        let n = jsNumber(entry.value["value"])
                        return sum + (n.isNaN ? 0 : n)
                    }
                    clock = LandingClockLine(running: false, text: "\(DurationText.formatDurationPadded(today)) today")
                }
            }
            return LandingPlayedTile(tracker: tracker, model: tile, press: press, clock: clock)
        }
        return LandingPlayed(tiles: tiles, challenge: challenge(play, room: room, locale: locale))
    }

    /// `pressLanding(model, play, key, nowMs)`: one press and what it
    /// changed, for a reader who can't see the tile move: the tile's own
    /// sentence, the session a stopped clock logged, and where a run leaves
    /// you in the challenge. A press that does nothing returns the same
    /// presses and says nothing.
    public static func pressed(_ model: LandingScreen, _ play: LandingPlay, _ key: String, now: Date, cal: JSCalendar,
                               locale: Locale, viewer: UnitsViewer) -> (play: LandingPlay, said: String) {
        let next = press(play, key, room: room(model), now: now)
        guard next != play else { return (play, "") }
        let after = played(model, next, now: now, cal: cal, locale: locale, viewer: viewer)
        let tile = after.tiles.first { $0.tracker.rkey == key }
        let name = tile?.tracker.tracker.name ?? ""
        let summary = (tile?.model.summary).map { $0.isEmpty ? "" : "\($0)." } ?? ""
        var said = summary
        if key == "reading" {
            let logged = next.clock.sessions.count > play.clock.sessions.count ? next.clock.sessions.last ?? 0 : 0
            if next.clock.since != nil {
                said = "The clock on \(name) is running."
            } else {
                said = logged != 0 ? "Logged \(DurationText.formatDurationPadded(Double(logged))) of \(name). \(summary)"
                    : "The clock on \(name) stopped."
            }
        }
        if key == "run", let you = after.challenge.rows.first(where: \.you) {
            said = "\(said) Now \(ordinal(you.rank)) in \(after.challenge.name)."
        }
        return (next, said)
    }
}
