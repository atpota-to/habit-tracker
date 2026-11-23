import Foundation
import Testing
import TrackerKit

/// `LandingSample` against utils/landingSample.js: 05 §5.13.6's checks,
/// which are check-welcome's "landing week" groups, the four whole weeks of
/// `landing-weeks-london.json`, then every row of
/// `js-leaves-landing-<zone>.json`. `LandingModel` (utils/landingModel.js)
/// and its vectors join this suite at 05 §4.2 step 6; so do the two checks
/// here that need a tracker's reading ("every tracker has a reading", "Run
/// reads 14.1 of 20 km").
@Suite struct LandingTests {
    static let london = JSCoreFixture.london
    static let zones = ["london", "los-angeles"]

    /// check-welcome's MOMENTS.
    static let moments: [(label: String, now: Date)] = [
        ("Sun 20:20", london.make(2026, 9, 18, 20, 20)), ("Mon 06:30", london.make(2026, 9, 19, 6, 30)),
        ("Wed 13:00", london.make(2026, 9, 21, 13, 0)), ("Sat 23:59", london.make(2026, 9, 24, 23, 59)),
    ]

    /// The week as the JS holds it: a tracker as `{ substrate, uri, rkey,
    /// cid, value }`, an entry as `{ uri, rkey, value }`, the check-ins
    /// record and each occurrence as `{ uri, rkey, cid, value }`.
    static func json(_ week: LandingWeek) -> JSONValue {
        func record(_ r: RepoRecord) -> JSONObject {
            ["uri": .string(r.uri), "rkey": .string(r.rkey), "cid": .null, "value": .object(r.value)]
        }
        let trackers = week.trackers.map { tracker -> JSONValue in
            .object(record(tracker).merging(["substrate": .string(tracker.substrate?.rawValue ?? "")]) { _, new in new })
        }
        let entries = week.entriesByTracker.mapValues { list -> JSONValue in
            .array(list.map { ["uri": .string($0.uri), "rkey": .string($0.rkey), "value": .object($0.value)] })
        }
        return [
            "did": .string(week.did), "trackers": .array(trackers), "entriesByTracker": .object(entries),
            "checkins": .object(record(week.checkins)), "checkinRecords": .array(week.checkinRecords.map { .object(record($0)) }),
            "device": .object(week.device), "today": .string(week.today),
        ]
    }

    static func allEntries(_ week: LandingWeek) -> [EntryRef] {
        week.entriesByTracker.values.flatMap { $0 }
    }

    // MARK: 05 §5.13.6 (check-welcome)

    @Test func theConstants() throws {
        #expect(LandingSample.weekDid == "did:plc:samplelanding")
        #expect(LandingSample.time.hour == 20)
        #expect(LandingSample.time.minute == 20)
        let fixture: JSLandingFixture = try JSLeavesFixture.load("js-leaves-landing-london")
        #expect(fixture.did == LandingSample.weekDid)
        #expect(fixture.time == [LandingSample.time.hour, LandingSample.time.minute])
    }

    @Test func theStoresOwnShapesAndNothingAfterNow() throws {
        for (label, now) in Self.moments {
            let week = LandingSample.buildWeek(now, cal: Self.london)
            let today = Self.london.dayKey(now)
            // Deterministic.
            #expect(LandingSample.buildWeek(now, cal: Self.london) == week, "\(label)")
            #expect(week.trackers.count == 10, "\(label): ten trackers")
            #expect(week.today == today, "\(label)")
            for tracker in week.trackers {
                let substrate = try #require(tracker.substrate, "\(label): \(tracker.rkey) is a tracker")
                #expect(tracker.uri.hasPrefix("at://did:plc:samplelanding/to.atpota.tracker.\(substrate.rawValue)/"), "\(label): \(tracker.rkey)")
                #expect(tracker.tracker.lexType == "to.atpota.tracker.\(substrate.rawValue)", "\(label): \(tracker.rkey)")
                #expect(week.entriesByTracker[tracker.uri] != nil, "\(label): \(tracker.rkey) has a list")
            }
            let all = Self.allEntries(week)
            for entry in all {
                let created = try #require(JSDate.parse(entry.entry.createdAt, cal: Self.london))
                #expect(created <= now, "\(label): no entry after now")
                #expect(try #require(entry.entry.date) <= today, "\(label): no entry dated after today")
                #expect(!entry.uri.isEmpty && !entry.rkey.isEmpty, "\(label): entries carry uri and rkey")
                #expect(week.entriesByTracker[try #require(entry.entry.tracker)]?.contains(entry) == true, "\(label): an entry sits in its tracker's list")
            }
            let dataset = try #require(week.trackers.first { $0.substrate == .dataset })
            for row in week.entriesByTracker[dataset.uri] ?? [] {
                #expect(!row.entry.hasValueKey && row.entry.fields != nil, "\(label): dataset rows omit value")
            }
            let time = try #require(week.trackers.first { $0.substrate == .time })
            for session in week.entriesByTracker[time.uri] ?? [] {
                #expect(session.entry.value != nil && session.entry.startedAt != nil && session.entry.endedAt != nil,
                        "\(label): time sessions are whole seconds with start and end")
            }
            let checkins = week.checkins.value["checkins"]?.arrayValue ?? []
            #expect(checkins.map { $0.objectValue?["id"] } == ["morning", "evening"], "\(label)")
            for checkin in checkins {
                for uri in checkin.objectValue?["trackers"]?.arrayValue ?? [] {
                    #expect(week.trackers.contains { .string($0.uri) == uri }, "\(label): check-ins name the sample's trackers")
                }
            }
            for record in week.checkinRecords {
                let finished = try #require(JSDate.parse(record.value["finishedAt"]?.stringValue, cal: Self.london))
                #expect(finished <= now, "\(label): occurrences are finished by now")
                // The occurrence's own shape (its reader is 04's, built with the check-in model).
                #expect(record.value["checkin"]?.stringValue != nil && record.value["date"]?.stringValue != nil && record.value["n"] == 1, "\(label)")
                #expect(record.rkey == "\(record.value["checkin"]?.stringValue ?? "")-\(record.value["date"]?.stringValue ?? "")-1", "\(label)")
            }
            // Tonight's evening has not happened.
            #expect(!week.checkinRecords.contains { $0.value["checkin"] == "evening" && $0.value["date"] == .string(today) }, "\(label)")
            // Clock times stay on the device, never on the record (D-1).
            #expect(week.device["evening"]?.objectValue?["times"] == ["20:30"], "\(label)")
            #expect(week.device["morning"]?.objectValue?["times"] == ["07:00"], "\(label)")
            #expect(!OrderedJSON(.object(week.checkins.value)).stringify().contains("20:30"), "\(label)")
        }
    }

    @Test func deterministicForItsMomentAndAWholeFortnight() throws {
        let dates = Dates(cal: Self.london, locale: JSCoreFixture.enUS)
        for (label, visit) in Self.moments {
            let at = LandingSample.moment(visit, cal: Self.london)
            let week = LandingSample.buildWeek(at, cal: Self.london)
            // The same sample every time for the same visit.
            #expect(LandingSample.buildWeek(LandingSample.moment(visit, cal: Self.london), cal: Self.london) == week, "\(label)")
            let start = dates.weekWindow(anchor: at, now: at).start
            let lastMonday = Self.london.dayKey(Self.london.addingDays(-7, to: start))
            let all = Self.allEntries(week)
            // Every entry is dated within last week or this one, up to the sample's day.
            for entry in all {
                let date = try #require(entry.entry.date)
                #expect(date >= lastMonday && date <= Self.london.dayKey(at), "\(label): \(date)")
            }
            // Last week is there.
            #expect(all.contains { ($0.entry.date ?? "") < Self.london.dayKey(start) }, "\(label)")
        }
        // Another moment, another sample.
        #expect(LandingSample.buildWeek(Self.moments[0].now, cal: Self.london) != LandingSample.buildWeek(Self.moments[3].now, cal: Self.london))
    }

    @Test func aWholeWeekWhateverDaySomeoneVisits() {
        // Monday 19 to Sunday 25 October 2026, at the small hours, breakfast, lunch, the evening and midnight.
        for day in 19...25 {
            for (hour, minute) in [(0, 5), (7, 30), (13, 0), (20, 25), (23, 59)] {
                let now = Self.london.make(2026, 9, day, hour, minute)
                let label = "October \(day), \(hour):\(minute)"
                let moment = LandingSample.moment(now, cal: Self.london)
                let parts = Self.london.parts(of: moment)
                // Drawn on a Sunday at 20:20: the Sunday on or before the visit.
                #expect(parts.weekday0 == 0 && parts.hour == 20 && parts.minute == 20 && parts.second == 0, "\(label)")
                #expect(moment.timeIntervalSince(now) < 22 * 3600 && now.timeIntervalSince(moment) < 7 * 86400, "\(label)")
                // At least five of the six days before it have something.
                let sample = LandingSample.buildWeek(moment, cal: Self.london)
                let days = Set((1...6).map { Self.london.dayKey(Self.london.addingDays(-$0, to: moment)) })
                let filled = Set(Self.allEntries(sample).compactMap(\.entry.date)).intersection(days)
                #expect(filled.count >= 5, "\(label): \(filled.count) days")
            }
        }
    }

    @Test func theSampleInItsNumbers() throws {
        // Sunday 18 October 2026, 20:20: the artboards' moment.
        let week = LandingSample.buildWeek(Self.moments[0].now, cal: Self.london)
        #expect(week.trackers.map(\.rkey) == ["water", "stretch", "mood", "run", "strength", "garden", "meditate", "weight", "reading", "kitchen"])
        #expect(week.trackers.map(\.tracker.name) == ["Water", "Stretch", "Mood", "Run", "Strength", "Garden log", "Meditate", "Weight", "Reading", "Kitchen reno"])
        // Mood is the one tracker off the profile, and its entries follow it.
        #expect(week.trackers.map(\.tracker.visibility) == [.public, .public, .unlisted, .public, .public, .public, .public, .public, .public, .public])
        let mood = week.trackers[2]
        #expect((week.entriesByTracker[mood.uri] ?? []).allSatisfy { $0.entry.visibility == .unlisted })
        // By 20:20 today: five glasses, the last at 16:00; the wall-clock hours are to the second.
        let water = try #require(week.entriesByTracker[week.trackers[0].uri]?.last)
        #expect(water.entry.value == 5)
        #expect(water.entry.date == "2026-10-18")
        #expect(water.entry.createdAt == "2026-10-18T15:00:00.000Z")
        let weight = try #require(week.entriesByTracker[week.trackers[7].uri]?.last)
        #expect(weight.entry.value == 714)
        #expect(weight.entry.createdAt == "2026-10-18T06:04:48.000Z")       // 7.08 hours is 07:04:48
        // Record keys count only the entries that landed.
        let keys = Self.allEntries(week).map(\.rkey).sorted()
        #expect(keys.first == "week0001")
        #expect(keys.last == "week" + String(format: "%04d", keys.count))
        #expect(Set(keys).count == keys.count)
        // The kitchen: nine steps, five done, each due at 12:30.
        let kitchen = try #require(week.trackers.last)
        let steps = try #require(kitchen.tracker.milestones)
        #expect(steps.count == 9)
        #expect(steps.filter { $0.raw["done"] == true }.count == 5)
        #expect(steps[5].raw["title"] == "Splashback")
        #expect(steps[5].raw["dueDate"] == "2026-10-27T12:30:00.000Z")       // nine days on, after the clocks go back
        #expect(steps[4].raw["doneAt"] == steps[4].raw["dueDate"])
        // 23 evenings and 14 mornings were kept.
        #expect(week.checkinRecords.filter { $0.value["checkin"] == "evening" }.count == 23)
        #expect(week.checkinRecords.filter { $0.value["checkin"] == "morning" }.count == 14)
    }

    // MARK: The fixtures

    @Test func fourWeeksWhole() throws {
        struct Weeks: Decodable {
            var zone: String
            var moments: [Moment]
            struct Moment: Decodable { var label: String; var now: String; var week: JSONValue }
        }
        let fixture: Weeks = try JSCoreFixture.load("landing-weeks-london")
        let cal = try JSLeavesFixture.calendar(fixture.zone)
        #expect(fixture.moments.map(\.label) == Self.moments.map(\.label))
        for moment in fixture.moments {
            let now = try #require(JSDate.parse(moment.now, cal: cal))
            let got = Self.json(LandingSample.buildWeek(now, cal: cal))
            #expect(got == moment.week, "\(moment.label): the week is not the web's")
            // Where it is not, say which part.
            if got != moment.week, let got = got.objectValue, let want = moment.week.objectValue {
                for key in want.keys.sorted() where got[key] != want[key] { Issue.record("\(moment.label): `\(key)` differs") }
            }
        }
    }

    @Test(arguments: zones)
    func theMomentOfEveryVisit(_ zone: String) throws {
        let fixture: JSLandingFixture = try JSLeavesFixture.load("js-leaves-landing-\(zone)")
        let cal = try JSLeavesFixture.calendar(fixture.zone)
        var mismatches = Mismatches()
        for pair in fixture.moments {
            let now = JSCoreFixture.date(ms: pair[0])
            mismatches.check(JSCoreFixture.ms(LandingSample.moment(now, cal: cal)), pair[1], "landingMoment(\(ISOTime.string(now)))")
        }
        mismatches.report("landingMoment in \(fixture.zone)")
    }

    @Test(arguments: zones)
    func theWeekOfEveryVisit(_ zone: String) throws {
        let fixture: JSLandingFixture = try JSLeavesFixture.load("js-leaves-landing-\(zone)")
        let cal = try JSLeavesFixture.calendar(fixture.zone)
        var mismatches = Mismatches()
        for row in fixture.weeks {
            let now = JSCoreFixture.date(ms: row.now)
            let week = LandingSample.buildWeek(now, cal: cal)
            let what = "buildLandingWeek(\(ISOTime.string(now)))"
            mismatches.check(week.today, row.today, "\(what): today")
            mismatches.check(Self.allEntries(week).count, row.entries, "\(what): entries")
            mismatches.check(week.checkinRecords.count, row.occurrences, "\(what): occurrences")
            // The whole week, by the digest of its JSON with every object's keys sorted.
            let text = Array(OrderedJSON(Self.json(week)).stringify().utf8)
            mismatches.check(text.count, row.bytes, "\(what): bytes")
            mismatches.check(SHA256.hash(text).map { String(format: "%02x", $0) }.joined(), row.sha256, "\(what): sha256")
        }
        mismatches.report("buildLandingWeek in \(fixture.zone)")
    }
}
