// The landing's sample week and board: `src/utils/landingSample.js`,
// `landingModel.js`
// (docs/ios/port/05-utils-trackers.md §5.13.6; check-welcome.mjs, F-welcome).
// `landing-weeks-london.json` is the JS's own week at the bench's four
// visits. The board's values are the JS's `landingModel` at the bench's first
// visit.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct LandingTests {
    static let cal = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    /// check-welcome's MOMENTS.
    static let moments = [
        cal.make(2026, 9, 18, 20, 20), cal.make(2026, 9, 19, 6, 30), cal.make(2026, 9, 21, 13, 0), cal.make(2026, 9, 24, 23, 59),
    ]

    /// A week as `buildLandingWeek` returns it, for comparing with the JS's.
    static func json(_ w: LandingWeek) -> JSONValue {
        func record(_ r: RepoRecord) -> JSONObject { ["uri": .string(r.uri), "rkey": .string(r.rkey), "value": .object(r.value)] }
        func withCid(_ r: RepoRecord) -> JSONValue { .object(record(r).merging(["cid": .null]) { a, _ in a }) }
        return [
            "did": .string(w.did),
            "trackers": .array(w.trackers.map { t in
                .object(record(t).merging(["cid": .null, "substrate": .string(t.substrate?.rawValue ?? "")]) { a, _ in a })
            }),
            "entriesByTracker": .object(w.entriesByTracker.mapValues { .array($0.map { .object(record($0)) }) }),
            "checkins": withCid(w.checkins),
            "checkinRecords": .array(w.checkinRecords.map(withCid)),
            "device": .object(w.device.mapValues { d in
                ["times": .array((d.times ?? []).map(JSONValue.string)), "window": d.window == nil ? .null : "a window",
                 "remind": d.remind.map(JSONValue.bool) ?? .null]
            }),
            "today": .string(w.today),
        ]
    }

    @Test func theSameWeekTheWebBuilds() throws {
        let fixture = try #require(try TrackerJSON.decode(Fixtures.data("landing-weeks-london.json")).objectValue)
        let visits = try #require(fixture["visits"]?.arrayValue)
        let weeks = try #require(fixture["weeks"]?.objectValue)
        #expect(visits.count == 4)
        for (visit, now) in zip(visits, Self.moments) {
            #expect(visit.objectValue?["visitAt"]?.stringValue == ISOTime.string(now))
            let moment = LandingSample.moment(now, cal: Self.cal)
            let key = try #require(visit.objectValue?["moment"]?.stringValue)
            #expect(ISOTime.string(moment) == key)
            #expect(Self.json(LandingSample.buildWeek(moment, cal: Self.cal)) == weeks[key])
        }
    }

    @Test func itsNames() {
        #expect(LandingSample.weekDid == "did:plc:samplelanding")
        #expect(LandingSample.time == (20, 20))
    }

    @Test(arguments: moments)
    func realRecordsNothingAfterNow(_ now: Date) throws {
        let w = LandingSample.buildWeek(now, cal: Self.cal)
        #expect(LandingSample.buildWeek(now, cal: Self.cal) == w)
        #expect(w.trackers.count == 10)
        for t in w.trackers {
            let collection = "to.atpota.tracker.\(try #require(t.substrate).rawValue)"
            #expect(t.uri.hasPrefix("at://\(LandingSample.weekDid)/\(collection)/"))
            #expect(t.value["$type"]?.stringValue == collection)
        }
        let today = Self.cal.dayKey(now)
        for (uri, entries) in w.entriesByTracker {
            #expect(!entries.isEmpty || uri.hasSuffix("/kitchen"))
            for e in entries {
                #expect(try #require(JSDate.parse(e.entry.createdAt, cal: Self.cal)) <= now)
                #expect(try #require(e.entry.date) <= today)
                #expect(e.entry.tracker == uri && !e.rkey.isEmpty && e.uri.hasSuffix(e.rkey))
            }
        }
        let strength = try #require(w.trackers.first { $0.substrate == .dataset })
        for e in w.entriesByTracker[strength.uri] ?? [] {
            #expect(e.value["value"] == nil && e.value["fields"]?.arrayValue != nil)
        }
        let reading = try #require(w.trackers.first { $0.substrate == .time })
        for e in w.entriesByTracker[reading.uri] ?? [] {
            #expect(e.value["value"]?.intValue != nil && e.entry.startedAt != nil && e.entry.endedAt != nil)
        }
        let checkins = try #require(w.checkins.value["checkins"]?.arrayValue).compactMap(\.objectValue)
        #expect(checkins.map { $0["id"]?.stringValue } == ["morning", "evening"])
        let uris = Set(w.trackers.map(\.uri))
        for c in checkins { #expect((c["trackers"]?.arrayValue ?? []).allSatisfy { uris.contains($0.stringValue ?? "") }) }
        for r in w.checkinRecords {
            #expect(try #require(JSDate.parse(r.value["finishedAt"]?.stringValue, cal: Self.cal)) <= now)
            #expect(r.rkey == "\(jsString(r.value["checkin"]))-\(jsString(r.value["date"]))-1")
            #expect(!(r.value["checkin"] == "evening" && r.value["date"] == .string(today)))
        }
        // Clock times stay on the device, never on the record (D-1).
        #expect(w.device["evening"]?.times == ["20:30"])
        #expect(!String(decoding: try TrackerJSON.encode(.object(w.checkins.value)), as: UTF8.self).contains("20:30"))
    }

    @Test(arguments: moments)
    func aWholeFortnightWheneverYouCome(_ visit: Date) {
        let at = LandingSample.moment(visit, cal: Self.cal)
        let w = LandingSample.buildWeek(at, cal: Self.cal)
        let monday = Self.cal.startOfWeek(at)
        let dates = w.entriesByTracker.values.flatMap { $0.compactMap(\.entry.date) }
        #expect(dates.allSatisfy { $0 >= Self.cal.dayKey(Self.cal.addingDays(-7, to: monday)) && $0 <= Self.cal.dayKey(at) })
        #expect(dates.contains { $0 < Self.cal.dayKey(monday) })
        #expect(w == LandingSample.buildWeek(LandingSample.moment(visit, cal: Self.cal), cal: Self.cal))
    }

    @Test func anotherMomentAnotherSample() {
        #expect(LandingSample.buildWeek(Self.moments[0], cal: Self.cal) != LandingSample.buildWeek(Self.moments[3], cal: Self.cal))
    }

    /// Any visit in a week is drawn at the Sunday on or before it, 20:20.
    @Test func theSundayOnOrBefore() {
        for day in 19 ... 25 {
            for (h, m) in [(0, 5), (7, 30), (13, 0), (20, 25), (23, 59)] {
                let now = Self.cal.make(2026, 9, day, h, m)
                let moment = LandingSample.moment(now, cal: Self.cal)
                let p = Self.cal.parts(of: moment)
                #expect(p.weekday0 == 0 && p.hour == 20 && p.minute == 20 && p.second == 0)
                #expect(moment.timeIntervalSince(now) < 22 * 3600 && now.timeIntervalSince(moment) < 7 * 86400)
            }
        }
    }

    /// Every tracker of the sample has something to say, and Run reads as the
    /// artboard draws it.
    @Test func everyTrackerHasAReading() throws {
        let readings = Readings(cal: Self.cal, locale: Locale(identifier: "en_US"),
                                words: DateWords(locale: Locale(identifier: "en_US"), cal: Self.cal),
                                viewer: UnitsViewer(system: .metric, did: nil))
        let at = LandingSample.moment(Self.moments[2], cal: Self.cal)
        let w = LandingSample.buildWeek(at, cal: Self.cal)
        for t in w.trackers {
            let reading = readings.trackerReading(t, entries: w.entriesByTracker[t.uri] ?? [], now: at,
                                                  ctx: ProjectContext(trackers: w.trackers, entriesByTracker: w.entriesByTracker))
            #expect(!reading.isEmpty, "\(t.tracker.name)")
            if t.rkey == "run" { #expect(reading == "14.1 of 20 km") }
        }
    }

    // MARK: The board (P7.5)

    private static let gb = Locale(identifier: "en_GB")
    private static func screen(_ now: Date, _ system: UnitSystem = .metric) -> LandingScreen {
        LandingModel.model(now: now, cal: cal, locale: gb, viewer: UnitsViewer(system: system, did: nil))
    }

    private struct Words: Equatable {
        var kind: TileKind, value = "", unit = "", meta = "", metaShort = "", note = "", caption = "", summary: String
        init(_ kind: TileKind, _ summary: String, _ value: String = "", _ unit: String = "", meta: String = "", metaShort: String = "",
             note: String = "", caption: String = "") {
            (self.kind, self.value, self.unit, self.meta, self.metaShort) = (kind, value, unit, meta, metaShort)
            (self.note, self.caption, self.summary) = (note, caption, summary)
        }
        init(_ m: TileModel) {
            self.init(m.kind, m.summary, m.value, m.unit, meta: m.meta, metaShort: m.metaShort, note: m.note, caption: m.caption)
        }
    }

    @Test func theBoardInItsOrder() {
        let m = Self.screen(Self.moments[0])
        #expect(ISOTime.string(m.moment) == "2026-10-18T19:20:00.000Z")
        #expect(LandingModel.tiles == ["Run", "Water", "Stretch", "Mood", "Reading", "Kitchen reno", "Weight", "Garden log"])
        #expect(m.tiles.map { $0.tracker.value["name"]?.stringValue } == LandingModel.tiles)
        let notes = "Garlic in, bed three. Mulched with the last of the straw."
        #expect(m.tiles.map { Words($0.model) } == [
            Words(.bars, "Run, 14.1 of 20 km this week, 5.9 km to go", "14.1", "of 20 km", note: "5.9 km to go"),
            Words(.ring, "Water, 5 of 8 glasses today"),
            Words(.boxes, "Stretch, 5-day streak, 5 days done this week", "5", "days running"),
            Words(.line, "Mood, average 3.3 this week, not rated today", meta: "Average 3.3 · not rated today", metaShort: "Average 3.3"),
            Words(.split, "Reading, 4h 31m this week", "4h 31m", caption: "Fiction 59%"),
            Words(.steps, "Kitchen reno, 5 of 9 steps done, next Splashback", "5 of 9", caption: "Next: Splashback"),
            Words(.trend, "Weight, 71.4 kg, −0.9 kg this month", "71.4", "kg", meta: "−0.9 kg this month", metaShort: "−0.9 kg"),
            Words(.quote, "Garden log, last note Thursday: \(notes)", meta: "2 notes this week"),
        ])
        // Mood is the one tile off the profile.
        #expect(m.tiles.filter { $0.tracker.value["visibility"] != "public" }.map { $0.tracker.value["name"] } == ["Mood"])
        #expect(m.tiles.compactMap(\.model.action) == [TileActionModel(step: 1, label: "Add 1 to Water")])
        #expect(!"\(m.tiles.map(\.model))\(m.challenge)".contains("\u{2014}"))
    }

    @Test func whatTheBoardDraws() throws {
        let charts = Self.screen(Self.moments[0]).tiles.map(\.model.chart)
        guard case .bars(let run)? = charts[0], case .line(let mood)? = charts[3] else { Issue.record("not the charts drawn"); return }
        #expect(run.values == [nil, nil, nil, 8, nil, 6.1, nil] && run.todayIndex == 6 && run.pending == .amount(5.9))
        #expect(run.label == "Run this week: Thursday 8.0 km, Saturday 6.1 km. 5.9 km to go")
        #expect(charts[1] == .ring(value: 5, max: 8, label: "5 of 8 glasses today"))
        #expect(charts[2] == .boxes([.missed, .done, .done, .done, .done, .done, .pending]))
        #expect(mood.values == [3, 4, 2, 3, 4, 4, nil] && mood.min == 1 && mood.max == 5 && mood.baseline == 3.3 && mood.pending)
        #expect(charts[4] == .split([HBarSegment(title: "Fiction", value: 160, display: "2h 40m"),
                                     HBarSegment(title: "Non-fiction", value: 111, display: "1h 51m")],
                                    label: "Reading, 4h 31m this week: Fiction 2h 40m, Non-fiction 1h 51m"))
        #expect(charts[5] == .steps(Array(repeating: .done, count: 5) + Array(repeating: .todo, count: 4), columns: 9))
        guard case .trend(let weights, _, let label)? = charts[6] else { Issue.record("not a trend"); return }
        #expect(weights == [72.3, 72.1, 72.2, 72, 72.1, 71.9, 72, 71.8, 71.9, 71.7, 71.6, 71.6, 71.5, 71.4])
        #expect(label == "Weight this month, from 72.3 kg to 71.4 kg")
        // The garden's note is short enough for the tile.
        #expect(charts[7] == .quote(text: "Garlic in, bed three. Mulched with the last of the straw.", when: "Thursday"))
        guard case .quote(let text, _)? = charts[7] else { return }
        #expect(text.count <= 80)
    }

    /// The same whole week whatever day someone visits, small hours to
    /// midnight, until the next Sunday.
    @Test func theSameBoardAllWeek() throws {
        let monday = Self.screen(Self.cal.make(2026, 9, 19, 0, 5))
        for day in 19 ... 25 {
            for (h, min) in [(0, 5), (7, 30), (13, 0), (20, 25), (23, 59)] {
                let m = Self.screen(Self.cal.make(2026, 9, day, h, min))
                let six = Set((1 ... 6).map { Self.cal.dayKey(Self.cal.addingDays(-$0, to: m.moment)) })
                let filled = Set(m.sample.entriesByTracker.values.joined().compactMap(\.entry.date)).intersection(six)
                #expect(filled.count >= 5, "\(day) at \(h):\(min)")
                #expect(m.tiles[0].model.value == "14.1" && m.tiles[0].model.unit == "of 20 km")
                guard case .boxes(let days)? = m.tiles[2].model.chart, case .line(let mood)? = m.tiles[3].model.chart else {
                    Issue.record("not the charts drawn"); return
                }
                let running = days.dropLast().reversed().prefix { $0 == .done }.count
                #expect(running > 0 && m.tiles[2].model.value == "\(running)")
                #expect(mood.values.prefix(6).allSatisfy { $0 != nil })
                if day < 25 { #expect(m.tiles.map(\.model) == monday.tiles.map(\.model) && m == monday) }
            }
        }
    }

    /// Its weight is a figure without a unit of measure, so a reader of
    /// miles and pounds is shown the same board (D-24).
    @Test func theSameBoardInEitherSystem() {
        #expect(Self.screen(Self.moments[0], .imperial).tiles.map(\.model) == Self.screen(Self.moments[0]).tiles.map(\.model))
    }

    @Test func theStandings() {
        let c = Self.screen(Self.moments[0]).challenge
        #expect(c == LandingModel.challenge(Units.enUS))
        #expect(c.name == "Autumn kilometres" && c.meta == "Public challenge · 13 days left" && c.unit == "km" && c.color == .brick)
        #expect(c.rows.map(\.rank) == [1, 2, 3] && c.rows.map(\.value) == ["58.3", "52.0", "47.6"] && c.rows.map(\.initials) == ["JB", "MO", nil])
        #expect(c.rows.map(\.name) == ["Jonas Berg", "Mira Okafor", "You"] && c.rows.map(\.you) == [false, false, true])
        #expect(c.rows.map(\.fraction) == [1, 52 / 58.3, 47.6 / 58.3])
        // It names a rank, not a person.
        #expect(c.line == "4.4 km to 2nd. Tonight’s run counts.")
    }
}
