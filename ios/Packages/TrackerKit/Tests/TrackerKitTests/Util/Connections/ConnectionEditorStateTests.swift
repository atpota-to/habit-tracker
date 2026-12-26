// ConnectionEditorState against `src/hooks/useConnectionEditor.js`: the
// vectors of scripts/check-tracker-models.mjs' "hooks · useConnectionEditor"
// and docs/ios/port/12-screens-trackers.md §10.9.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ConnectionEditorStateTests {
    typealias F = FormsFixture

    static let posts = F.tracker(.number, "posts", #"{"name":"Posts","inputMethod":"counter","scale":0,"connection":{"collection":"app.bsky.feed.post","metric":"count","connectedAt":"2026-09-18T09:00:00.000Z"}}"#)
    static let weight = F.tracker(.number, "weight", #"{"name":"Weight","inputMethod":"value","unit":"kg","scale":1,"entry":{"min":400,"max":1200,"step":1}}"#)

    static let longest = #"{"key":"longest-day","label":"Longest day","basis":"value","aggregation":"max","period":"all","goal":{"type":"reach","targetValue":10000000,"direction":"increase"}}"#
    static let daysLogged = #"{"key":"days-logged","label":"Days logged","basis":"count","aggregation":"count","period":"month","goal":{"type":"reach","targetValue":20,"direction":"increase"}}"#
    static let runsMonth = #"{"key":"runs","label":"Days run this month","basis":"value","aggregation":"count","period":"month","goal":{"type":"reach","targetValue":12,"direction":"increase"}}"#
    static func reach(_ target: Int) -> String { #"{"type":"reach","basis":"value","aggregation":"sum","direction":"increase","targetValue":\#(target),"cadence":{"frequency":"weekly"}}"# }

    static func measuredRun(_ extra: String = "{}") -> TrackerRef {
        let run = F.tracker(.number, "mrun", #"{"name":"Run","inputMethod":"value","dimension":"distance","unit":"m","scale":3,"goal":\#(reach(20_000_000))}"#)
        return F.changed(run, extra)
    }

    static func at(_ t: TrackerRef, count: Int = 0) -> ConnectionStanding {
        ConnectionStanding(t, entries: nil, entryCount: count, now: F.nowM, cal: F.cal)
    }

    static func save(_ s: inout ConnectionEditorState, _ at: ConnectionStanding, online: Bool = true) -> ConnectionEditorState.Save {
        s.save(at, online: online, viewer: F.metric, dates: Dates(cal: F.cal, words: DateWords(locale: F.locale, cal: F.cal)))
    }

    static func write(_ save: ConnectionEditorState.Save) -> ConnectionEditorState.Write? {
        if case .write(let w) = save { w } else { nil }
    }

    /// The fewest steps: a source, then Save.
    static func connected(_ t: TrackerRef, scale: Int? = nil) -> ConnectionEditorState.Write? {
        let at = at(t)
        var s = ConnectionEditorState(uri: t.uri)
        s.begin(at)
        s.pickSource("app.bsky.feed.post")
        if let scale { s.scale = scale }
        return write(save(&s, at))
    }

    static func target(_ v: JSONValue?) -> Double? {
        v?.objectValue?["goal"]?.objectValue?["targetValue"].map { jsNumber($0) }
    }

    @Test func aConnectedTracker() throws {
        let at = Self.at(Self.posts)
        #expect(at.isConnected && at.offer.can && !at.isAgain)
        var s = ConnectionEditorState(uri: Self.posts.uri)
        #expect(!s.isEditing && s.blocker.isEmpty && !s.isDirty(at))
        // Editing starts on a copy of the stored config.
        s.begin(at)
        #expect(s.isEditing && !s.isDirty(at) && !s.shapes(at))
        #expect(Connections.cleanConnection(s.draft) == Connections.cleanConnection(at.connection))
        s.edit(ConnectionDraft(collection: "", metric: .count))
        #expect(Self.save(&s, at) == .blocked("Pick where it counts from."))
        #expect(!s.isSaving)
        // The config is written, then the import reads it.
        s.edit(ConnectionDraft(collection: "app.bsky.feed.post", metric: .count, dateField: "createdAt"))
        s.importsPast = true
        #expect(s.isDirty(at))
        let w = try #require(Self.write(Self.save(&s, at)))
        #expect(w.patch == nil && w.shape == nil && w.importsPast)
        #expect(w.words(online: true) == "Saved. Bringing in past history…")
        #expect(s.isSaving && Self.save(&s, at) == .busy)
        s.saved(true)
        #expect(!s.isEditing && !s.importsPast && !s.isSaving)
        #expect(ConnectionEditorState.disconnected == "Disconnected. What it counted stays.")
    }

    @Test func aFirstConnection() throws {
        let at = Self.at(Self.weight)
        var s = ConnectionEditorState(uri: Self.weight.uri)
        s.begin(at)
        #expect(s.draft?.metricRaw == "count" && s.draft?.dateField == "createdAt" && s.draft?.filters.isEmpty == true)
        #expect(at.offer.can && s.shapes(at) && s.unit.isEmpty && !s.isDirty(at))
        // The unit follows the source and the metric until one is typed.
        s.pickSource("app.bsky.feed.post")
        #expect(s.unit == "posts" && s.isDirty(at))
        s.pickMetric(.distinct)
        #expect(s.unit.isEmpty)
        s.pickMetric(.count)
        s.setUnit("links")
        s.pickSource("fm.teal.alpha.feed.play")
        #expect(s.unit == "links")
        // Its unit and whole numbers are written before the connection.
        let w = try #require(Self.write(Self.save(&s, at)))
        #expect(w.patch?.values["unit"] == "links" && w.patch?.values["scale"] == .int(0))
        #expect(w.connection.collection == "fm.teal.alpha.feed.play" && w.connection.dateField == "playedTime")
        #expect(w.shape == ConnectionShape(unit: "links", scale: 0))
        #expect(w.words(online: true) == "Connected. It logs itself from now on.")
        #expect(w.words(online: false) == "Connected. It starts counting once you're back online.")
        // One that fails leaves the form as it was.
        s.saved(false)
        #expect(s.isEditing && !s.isSaving && s.unit == "links")
    }

    @Test func whatItHolds() {
        let logged = Self.at(Self.weight, count: 7)
        #expect(!logged.offer.can && logged.offer.why == "logged" && !logged.isLocked)
        // Counted days fix the source.
        let counted = Self.at(Self.posts, count: 12)
        var s = ConnectionEditorState()
        s.begin(counted)
        #expect(counted.isLocked && !s.shapes(counted))
        // Counted before, disconnected since: again.
        let was = [F.entry("d1", ["date": "2026-10-10", "auto": true, "value": 3])]
        let again = ConnectionStanding(Self.weight, entries: was, now: F.nowM, cal: F.cal)
        #expect(again.offer.can && again.isAgain && again.count == 1 && again.handCount == 0 && again.scaleFixed)
    }

    /// Another way of counting: the days since it was connected count again.
    @Test func anotherWayOfCounting() throws {
        let at = Self.at(Self.posts, count: 12)
        var s = ConnectionEditorState()
        s.begin(at)
        s.pickMetric(.distinct)
        var d = try #require(s.draft)
        d.field = "embed.external.uri"
        s.edit(d)
        #expect(s.isChanged(at) && s.shapes(at))
        #expect(Self.write(Self.save(&s, at))?.words(online: true) == "Saved. It counts the new way from Sep 18.")
        s.saved(false)
        s.importsPast = true
        #expect(Self.write(Self.save(&s, at))?.words(online: true) == "Saved. Counting the past again…")
        // Offline there is no past to bring in.
        s.saved(false)
        #expect(Self.write(Self.save(&s, at, online: false))?.importsPast == false)
    }

    /// Another tracker's page starts afresh.
    @Test func anotherTracker() {
        var s = ConnectionEditorState(uri: Self.posts.uri)
        s.begin(Self.at(Self.posts))
        s.show(Self.posts.uri)
        #expect(s.isEditing)
        s.show(Self.weight.uri)
        #expect(s == ConnectionEditorState(uri: Self.weight.uri))
        s.begin(Self.at(Self.weight))
        s.importsPast = true
        s.cancel()
        #expect(!s.isEditing && !s.importsPast)
    }

    // MARK: - What a measured amount becomes

    @Test func aMeasuredAmountsFigures() throws {
        let t = Self.measuredRun(#"{"metrics":[\#(Self.longest),\#(Self.daysLogged)]}"#)
        let w = try #require(Self.connected(t)), v = try #require(w.patch?.values)
        #expect(v["scale"] == .int(0) && v["unit"] == "posts")
        #expect(Self.target(.object(["goal": v["goal"] ?? .null])) == 20)
        #expect(w.patch?.touches("dimension") == true && v["dimension"] == nil)
        // Only the longest day's target moves; the days stay days.
        let next = v["metrics"]?.arrayValue ?? []
        #expect(Self.target(next.first) == 10 && Self.target(next.last) == 20)
        var back = next.first?.objectValue ?? [:]
        back["goal"]?.objectValue.map { goal in back["goal"] = .object(goal.merging(["targetValue": .int(10_000_000)]) { $1 }) }
        #expect(.object(back) == StoreVectors.json(Self.longest))
        #expect(next.last == StoreVectors.json(Self.daysLogged))
        // The settings draft hears what was written.
        #expect(w.shape?.goal?.raw["targetValue"].map { jsNumber($0) } == 20)
        #expect(w.shape?.metrics?.map(\.json) == next)
    }

    @Test func aCountOfTheAmount() throws {
        let w = try #require(Self.connected(Self.measuredRun(#"{"metrics":[\#(Self.longest),\#(Self.runsMonth)]}"#)))
        #expect(w.patch?.values["metrics"]?.arrayValue?.last == StoreVectors.json(Self.runsMonth))
        let only = try #require(Self.connected(Self.measuredRun(#"{"metrics":[\#(Self.runsMonth)]}"#)))
        #expect(only.patch?.touches("metrics") == false && only.shape?.metrics == nil)
    }

    /// The owner's pin is the figure they read.
    @Test func pinnedToMiles() throws {
        let w = try #require(Self.connected(Self.measuredRun(#"{"unitOverride":"mi","goal":\#(Self.reach(10_000_000)),"metrics":[\#(Self.longest)]}"#)))
        #expect(Self.target(w.patch?.values["metrics"]?.arrayValue?.first) == 6)
        #expect(w.shape?.goal?.raw["targetValue"].map { jsNumber($0) } == 6)
        #expect(w.patch?.touches("unitOverride") == true)
    }

    @Test func nothingToMove() throws {
        let bare = try #require(Self.connected(Self.measuredRun()))
        #expect(bare.patch?.touches("metrics") == false && bare.shape?.metrics == nil)
        let counts = try #require(Self.connected(Self.measuredRun(#"{"metrics":[\#(Self.daysLogged),{"key":"l","basis":"value","aggregation":"max","period":"all"}]}"#)))
        #expect(counts.patch?.touches("metrics") == false && counts.shape?.metrics == nil)
        // A free amount has no base unit.
        let free = F.tracker(.number, "free", #"{"name":"Pages","inputMethod":"value","unit":"pages","scale":0,"metrics":[{"key":"l","basis":"value","aggregation":"max","period":"all","goal":{"type":"reach","targetValue":40,"direction":"increase"}}]}"#)
        let w = try #require(Self.connected(free))
        #expect(w.patch?.touches("metrics") == false && w.patch?.touches("goal") == false && w.shape?.metrics == nil && w.shape?.goal == nil)
    }

    /// `r12/conn.mjs`'s vectors: what rides to the page.
    @Test func whatRidesToThePage() throws {
        let streak = #"{"type":"streak","cadence":{"frequency":"daily"}}"#
        let a = try #require(Self.connected(Self.measuredRun(#"{"goal":\#(streak)}"#))?.shape)
        #expect(a.goal?.json == StoreVectors.json(streak) && a.metrics == nil)
        let b = try #require(Self.connected(Self.measuredRun(#"{"goal":null,"metrics":[{"key":"l","basis":"value","aggregation":"max","period":"all"}]}"#))?.shape)
        #expect(b == ConnectionShape(unit: "posts", scale: 0))
        let litres = F.tracker(.number, "l", #"{"name":"Water","inputMethod":"value","unit":"L","scale":1,"goal":\#(streak),"metrics":[{"key":"m","label":"Most in a day","basis":"value","aggregation":"max","period":"all","goal":{"type":"reach","targetValue":"abc","direction":"increase"}}]}"#)
        let c = try #require(Self.connected(litres, scale: 0)?.shape)
        #expect(c.goal?.json == StoreVectors.json(streak) && Self.target(c.metrics?.first?.json) == 0)
        let pages = F.tracker(.number, "p", #"{"name":"Pages","inputMethod":"value","unit":"pages","scale":0,"goal":\#(Self.reach(400))}"#)
        #expect(Self.connected(pages, scale: 0)?.shape == ConnectionShape(unit: "posts", scale: 0))
        let days = F.tracker(.number, "d", #"{"name":"Days","inputMethod":"value","unit":"x","scale":1,"goal":{"type":"reach","basis":"count","targetValue":20},"metrics":[\#(Self.daysLogged)]}"#)
        #expect(Self.connected(days, scale: 0)?.shape == ConnectionShape(unit: "posts", scale: 0))
    }

    /// `rescaleGoal`'s vector: a total at another precision keeps its figures.
    @Test func aFreeAmountsPrecision() throws {
        let t = F.tracker(.number, "books", #"{"name":"Books","inputMethod":"value","unit":"books","scale":0,"goal":{"type":"reach","aggregation":"sum","targetValue":24,"startValue":2,"checkpoints":[{"value":8,"label":"A third"},{"value":12,"date":"2027-06-30"}]},"metrics":[{"key":"a","basis":"value","aggregation":"max","period":"all","goal":{"type":"reach","targetValue":5}},{"key":"b","basis":"count","aggregation":"count","period":"all","goal":{"type":"reach","targetValue":20}},{"key":"c","basis":"value","aggregation":"count","period":"all","goal":{"type":"reach","targetValue":7}}]}"#)
        let at = Self.at(t)
        var s = ConnectionEditorState()
        s.begin(at)
        s.pickSource("app.bsky.feed.post")
        s.pickMetric(.sum)
        var d = try #require(s.draft)
        d.field = "length"
        s.edit(d)
        s.scale = 1
        let w = try #require(Self.write(Self.save(&s, at)))
        #expect(w.patch?.values["scale"] == .int(1))
        #expect(w.shape?.goal?.raw["targetValue"].map { jsNumber($0) } == 240)
        #expect(w.shape?.metrics?.compactMap { Self.target($0.json) } == [50, 20, 7])
    }

    /// Its quick picks and entry bounds are stored at its precision too.
    @Test func aFreeAmountsPicksAndBounds() throws {
        let t = F.tracker(.number, "books", #"{"name":"Books","inputMethod":"value","unit":"books","scale":0,"presets":[{"id":"a","value":5,"op":"add"},{"id":"b","value":12,"label":"A box"}],"entry":{"min":0,"max":40,"warnAbove":30}}"#)
        let at = Self.at(t)
        var s = ConnectionEditorState()
        s.begin(at)
        s.pickSource("app.bsky.feed.post")
        s.pickMetric(.sum)
        var d = try #require(s.draft)
        d.field = "length"
        s.edit(d)
        s.scale = 1
        let w = try #require(Self.write(Self.save(&s, at)))
        let picks = try #require(w.patch?.values["presets"]?.arrayValue)
        #expect(picks.compactMap { $0.objectValue?["value"]?.intValue } == [50, 120] && picks.last?.objectValue?["label"] == "A box")
        let bounds = try #require(w.patch?.values["entry"]?.objectValue)
        #expect(["min", "max", "warnAbove"].map { bounds[$0]?.intValue } == [0, 400, 300])
    }
}
