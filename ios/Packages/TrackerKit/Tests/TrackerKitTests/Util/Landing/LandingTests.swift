// The landing's sample week: `src/utils/landingSample.js`
// (docs/ios/port/05-utils-trackers.md §5.13.6; check-welcome.mjs, F-welcome).
// `landing-weeks-london.json` is the JS's own week at the bench's four
// visits. `LandingModel`'s rows join this file with it.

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
}
