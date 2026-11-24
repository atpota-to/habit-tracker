import Foundation
import Testing
@testable import TrackerKit

/// 04 §5.6: utils/checkinSetup.js, from scripts/check-checkin-setup.mjs,
/// then every row of `js-checkin-setup*.json` (time-setup-reminders.mjs).
@Suite struct CheckinSetupTests {
    typealias S = CheckinSetup
    typealias F = JSSetupFixture

    static let london = JSCalendar(timeZone: TimeZone(identifier: "Europe/London")!)
    static let setupGB = CheckinSetup(cal: london, locale: Locale(identifier: "en_GB"))
    static let setupUS = CheckinSetup(cal: london, locale: Locale(identifier: "en_US"))
    /// Sunday 18 October 2026, 20:20 (the artboards' moment).
    static let now = london.make(2026, 9, 18, 20, 20)

    static func checkin(_ raw: JSONObject) -> CheckinDef {
        CheckinDef(raw: raw)
    }

    static func device(_ times: [String]) -> CheckinDevice {
        CheckinDevice(times: times)
    }

    // MARK: - Words

    @Test func howMany() {
        #expect(S.howMany(1) == "Once")
        #expect(S.howMany(2) == "Twice")
        #expect(S.howMany(3) == "3 times")
        #expect(S.howMany(0) == "Once")
        #expect(S.howMany(99) == "24 times")
        // A record's value: a string is read as a number, what is none is once.
        #expect(S.howMany(.string("3")) == "3 times")
        #expect(S.howMany(.double(2.5)) == "Twice")
        #expect(S.howMany(nil) == "Once")
    }

    @Test func joinWords() {
        #expect(S.joinWords([]) == "")
        #expect(S.joinWords(["a"]) == "a")
        #expect(S.joinWords(["a", "b"]) == "a and b")
        #expect(S.joinWords(["a", "b", "c"]) == "a, b and c")
    }

    @Test func daysPhrase() {
        #expect(S.daysPhrase(nil as [JSONValue]?).lead == "Every day")
        #expect(S.daysPhrase([]).lead == "Every day")
        #expect(S.daysPhrase([7, 6, 5, 4, 3, 2, 1]).lead == "Every day")
        #expect(S.daysPhrase([1, 2, 3, 4, 5]).lead == "Weekdays")
        #expect(S.daysPhrase([7, 6]).tail == "on weekends")
        #expect(S.daysPhrase([5, 1, 3]).lead == "Mon, Wed and Fri")
        #expect(S.daysPhrase([0, 8, 2]).lead == "Tue")
    }

    @Test func cleanTimes() {
        #expect(S.cleanTimes(["20:30", "7:00", "20:30", "", "nope", "25:00"]) == ["07:00", "20:30"])
    }

    @Test func scheduleWordsOfTheFourKinds() {
        let times1 = Self.checkin(["schedule": ["kind": "times", "count": 1]])
        let times2 = Self.checkin(["schedule": ["kind": "times", "count": 2]])
        #expect(S.scheduleWords(times1, device: Self.device(["20:30"])) == "Every day at 20:30")
        #expect(S.scheduleWords(Self.checkin(["schedule": ["kind": "times", "count": 2, "days": [1, 2, 3, 4, 5]]]), device: Self.device(["12:30", "07:00"]))
            == "Weekdays at 07:00 and 12:30")
        #expect(S.scheduleWords(times1, device: CheckinDevice()) == "Every day · no time on this device yet")
        #expect(S.scheduleWords(times2, device: CheckinDevice()) == "Every day · no times on this device yet")
        #expect(S.scheduleWords(times1, device: Self.device(["07:00", "20:30"])) == "Every day at 07:00")
        #expect(S.scheduleWords(times2, device: Self.device(["20:30"])) == "Every day at 20:30 · one more with no time on this device yet")
        #expect(S.scheduleWords(Self.checkin(["schedule": ["kind": "times", "count": 3]]), device: Self.device(["20:30"]))
            == "Every day at 20:30 · 2 more with no time on this device yet")
        let random3 = Self.checkin(["schedule": ["kind": "random", "count": 3]])
        #expect(S.scheduleWords(random3, device: CheckinDevice(window: CheckinWindow(from: "10:00", to: "20:00"))) == "3 times between 10:00 and 20:00")
        #expect(S.scheduleWords(random3, device: CheckinDevice()) == "3 times between 10:00 and 20:00")
        let weekends = CheckinDevice(json: ["window": ["start": "09:00", "end": "17:00"]])
        #expect(S.scheduleWords(Self.checkin(["schedule": ["kind": "random", "count": 2, "days": [6, 7]]]), device: weekends)
            == "Twice between 09:00 and 17:00 on weekends")
        #expect(S.scheduleWords(Self.checkin(["schedule": ["kind": "count", "count": 2, "period": "week"]]), device: nil) == "Twice a week")
        #expect(S.scheduleWords(Self.checkin(["schedule": ["kind": "count", "count": 1]]), device: nil) == "Once a day")
        #expect(S.scheduleWords(Self.checkin(["schedule": ["kind": "anytime"]]), device: nil) == "When you start it")
        #expect(S.scheduleWords(Self.checkin(["schedule": ["kind": "hourly"]]), device: nil) == "When you start it")
        #expect(S.scheduleWords(Self.checkin([:]), device: nil) == "When you start it")
        // No schedule words promise a reminder.
        let all = [S.scheduleWords(times1, device: Self.device(["20:30"])), S.scheduleWords(random3, device: nil)].joined(separator: " ")
        #expect(!all.lowercased().contains("remind") && !all.lowercased().contains("notif"))
    }

    @Test func trackerCount() {
        #expect(S.trackerCount(0) == "No trackers")
        #expect(S.trackerCount(1) == "1 tracker")
        #expect(S.trackerCount(6) == "6 trackers")
    }

    // MARK: - The preview account's rows

    static func preview(_ variant: String = "artboard") throws -> JSBoardsFixture.Preview {
        try JSBoardsFixture.preview("preview-london-2026-10-18T2020", variant: variant)
    }

    static func checkins(_ p: JSBoardsFixture.Preview) -> [CheckinDef] {
        p.snapshot.checkins?.checkins.checkins ?? []
    }

    @Test func thePreviewAccountsRows() throws {
        let p = try Self.preview("count")
        let byUri = F.byUri(p.trackers)
        let rows = Self.checkins(p).map { S.checkinRow($0, device: p.device[$0.id ?? ""], byUri: byUri, healthDevice: nil) }
        #expect(rows.map(\.title) == ["Morning", "Evening", "Mood", "Weigh in"])
        #expect(rows.map(\.subtitle) == ["Every day at 07:00 · 2 trackers", "Every day at 20:30 · 6 trackers",
                                         "3 times between 10:00 and 20:00 · 1 tracker", "Twice a week · 1 tracker"])
        #expect(rows.map(\.paused) == [false, false, true, false])
    }

    @Test func askedTrackersSkipMissingArchivedAndSpaceOnes() throws {
        let p = try Self.preview()
        let run = try p.tracker("Run")
        var archived = p.trackers[1]
        archived.uri = "at://x/to.atpota.tracker.number/arch"
        archived.value["archivedAt"] = .string(ISOTime.string(Self.now))
        let space = TrackerRef(uri: "at://did:plc:a/space/to.atpota.tracker.personal/self/did:plc:a/to.atpota.tracker.number/p", rkey: "p",
                               collection: "to.atpota.tracker.number", space: "at://did:plc:a/space/to.atpota.tracker.personal/self",
                               value: ["name": "Pulse"])
        var byUri = F.byUri(p.trackers)
        byUri[archived.uri] = archived
        byUri[space.uri] = space
        let c = Self.checkin(["trackers": [run.uri, "at://gone/x/y", archived.uri, space.uri, run.uri].json])
        #expect(S.askedTrackers(c, byUri, healthDevice: nil).map { $0.tracker.name } == ["Run"])
    }

    // MARK: - Pausing

    @Test func pauseStateAndUntilWords() throws {
        #expect(Self.setupGB.pauseState(nil, now: Self.now) == PauseState(paused: false, until: nil))
        #expect(!Self.setupGB.pauseState(CheckinsValue(raw: ["pausedUntil": "2020-01-01T00:00:00Z"]), now: Self.now).paused)
        let until = try #require(Self.setupGB.pauseEnd(for: "2026-10-26"))
        #expect(Self.london.parts(of: until).hour == 0)
        let state = Self.setupGB.pauseState(CheckinsValue(raw: ["pausedUntil": .string(ISOTime.string(until))]), now: Self.now)
        #expect(state.paused)
        #expect(Self.setupGB.untilWords(state.until, now: Self.now) == "Monday 26 October")
        #expect(Self.setupUS.untilWords(state.until, now: Self.now) == "Monday, October 26")
        let nextYear = Self.setupGB.untilWords(Self.london.make(2027, 0, 4), now: Self.now)
        #expect(nextYear == "Monday 4 January 2027" || nextYear == "Monday, 4 January 2027", "\(nextYear)")
        #expect(Self.setupGB.untilWords(Self.london.make(2026, 9, 20, 14, 0), now: Self.now) == "Tuesday 20 October, 14:00")
        #expect(Self.setupGB.pauseEnd(for: "2026-02-30") == nil)
        #expect(Self.setupGB.dayAfter(Self.now, 1) == "2026-10-19")
        #expect(Self.setupGB.dayAfter(Self.now, 7) == "2026-10-25")
    }

    // MARK: - Drafts

    @Test func aStoredTimesCheckinRoundTrips() throws {
        let p = try Self.preview()
        let evening = try #require(Self.checkins(p).first { $0.id == "evening" })
        let d = S.draftFrom(evening, device: p.device["evening"])
        #expect(d.name == "Evening")
        #expect(d.kind == "times")
        #expect(d.times == ["20:30"])
        #expect(d.timesCount == 1)
        #expect(d.days == S.allDays)
        #expect(d.trackers == evening.trackers)
        #expect(!d.paused)
        #expect(S.scheduleFromDraft(d).raw == ["kind": "times", "count": 1])
        #expect(S.deviceFromDraft(d) == DeviceFromDraft(touches: true, times: ["20:30"], window: nil))
        #expect(d.prompts.isEmpty)
        #expect(S.validateDraft(d).isEmpty)
        #expect(S.timesNote(d) == "")
        #expect(S.draftKey(d) == S.draftKey(S.draftFrom(evening, device: p.device["evening"])))
    }

    @Test func aSecondDeviceSavesAStoredTimesCheckinAsItIs() throws {
        let p = try Self.preview()
        let evening = try #require(Self.checkins(p).first { $0.id == "evening" })
        let d = S.draftFrom(evening, device: CheckinDevice())
        #expect(d.times == [""])
        #expect(S.validateDraft(d)["times"] == nil)
        var renamed = d
        renamed.name = "Night"
        renamed.paused = true
        #expect(S.scheduleFromDraft(renamed).raw == ["kind": "times", "count": 1])
        #expect(S.deviceFromDraft(renamed) == DeviceFromDraft(touches: true, times: [], window: nil))
        #expect(S.timesNote(d) == "A time left empty isn’t set on this device, so that one shows up when you open the app.")
    }

    static let evening2 = checkin(["id": "evening", "name": "Evening", "trackers": [], "schedule": ["kind": "times", "count": 2]])
    static let evening1 = checkin(["id": "evening", "name": "Evening", "trackers": [], "schedule": ["kind": "times", "count": 1]])

    @Test func countTwoWithOneTimeHere() throws {
        let d = S.draftFrom(Self.evening2, device: Self.device(["20:30"]))
        #expect(d.times == ["20:30", ""])
        #expect(d.timesCount == 2)
        var renamed = d
        renamed.name = "Night"
        #expect(S.scheduleFromDraft(renamed).raw == ["kind": "times", "count": 2])
        #expect(S.deviceFromDraft(renamed) == DeviceFromDraft(touches: true, times: ["20:30"], window: nil))
        #expect(S.validateDraft(renamed, asked: 1).isEmpty)
        #expect(S.draftKey(d) == S.draftKey(S.draftFrom(Self.evening2, device: Self.device(["20:30"]))))
        let fewer = d.with(try #require(S.removeTimeSlot(d, at: 1)))
        #expect(fewer.times == ["20:30"] && S.scheduleFromDraft(fewer).count == 1)
        let more = d.with(try #require(S.addTimeSlot(d)))
        #expect(more.times == ["20:30", "", ""] && S.scheduleFromDraft(more).count == 3)
    }

    @Test func twoTimesHereWithCountOne() {
        let d = S.draftFrom(Self.evening1, device: Self.device(["20:30", "07:30"]))
        #expect(d.times == ["07:30", "20:30"])
        var renamed = d
        renamed.name = "Night"
        #expect(S.scheduleFromDraft(renamed).raw == ["kind": "times", "count": 1])
        #expect(S.deviceFromDraft(renamed) == DeviceFromDraft(touches: true, times: ["07:30", "20:30"], window: nil))
        #expect(S.timesNote(d) == "It asks once a day, so this device uses the earliest one.")
        #expect(S.timesNote(S.draftFrom(Self.evening2, device: Self.device(["07:30", "12:00", "20:30"])))
            == "It asks twice a day, so this device uses the earliest 2.")
    }

    @Test func aSlotAddedOrTakenOutMovesTheCountByThatSlotOnly() throws {
        let dev = Self.device(["07:30", "12:30", "20:30"])
        let d = S.draftFrom(Self.evening1, device: dev)
        #expect(d.times == ["07:30", "12:30", "20:30"] && d.spare == [false, true, true] && d.timesCount == 1)
        #expect(S.timesNote(d) == "It asks once a day, so this device uses the earliest one.")

        let lessHere = d.with(try #require(S.removeTimeSlot(d, at: 2)))
        #expect(S.scheduleFromDraft(lessHere).raw == ["kind": "times", "count": 1])
        #expect(S.deviceFromDraft(lessHere) == DeviceFromDraft(touches: true, times: ["07:30", "12:30"], window: nil))
        let saved = Self.checkin(["schedule": .object(S.scheduleFromDraft(lessHere).raw)])
        #expect(S.scheduleWords(saved, device: CheckinDevice(times: S.deviceFromDraft(lessHere).times)) == "Every day at 07:30")
        #expect(S.scheduleWords(saved, device: Self.device(["20:30"])) == "Every day at 20:30")

        let more = d.with(try #require(S.addTimeSlot(d)))
        #expect(more.times == ["07:30", "12:30", "20:30", ""] && more.timesCount == 2)
        #expect(S.timesNote(more) == "It asks twice a day, so this device uses the earliest 2.")
        let back = more.with(try #require(S.removeTimeSlot(more, at: 3)))
        #expect(S.draftKey(back) == S.draftKey(d))
        #expect(back.spare == d.spare)
        var typed = more
        typed.times = ["07:30", "12:30", "20:30", "22:00"]
        #expect(S.scheduleFromDraft(typed.with(try #require(S.removeTimeSlot(typed, at: 3)))).count == 1)

        let firstOut = d.with(try #require(S.removeTimeSlot(d, at: 0)))
        #expect(firstOut.times == ["12:30", "20:30"] && firstOut.spare == [false, true] && firstOut.timesCount == 1)
        var cleared = d
        cleared.times = ["07:30", "12:30", ""]
        #expect(S.scheduleFromDraft(cleared.with(try #require(S.removeTimeSlot(cleared, at: 2)))).count == 1)
        var twoCleared = S.draftFrom(Self.evening2, device: dev)
        twoCleared.times = ["07:30", "12:30", ""]
        #expect(S.timesNote(twoCleared) == "")
        #expect(S.scheduleFromDraft(twoCleared.with(try #require(S.removeTimeSlot(twoCleared, at: 2)))).count == 2)
        #expect(S.removeTimeSlot(d, at: 3) == nil)
        #expect(S.removeTimeSlot(d, at: -1) == nil)

        let one = S.draftFrom(Self.evening1, device: Self.device(["07:30"]))
        #expect(S.removeTimeSlot(one, at: 0) == DraftSlotPatch(times: [""], spare: [false], timesCount: 1))
    }

    /// The bench's seeded walk over add, take out and type from 35 starting
    /// shapes: taking a time out never asks more often, adding never jumps.
    ///
    /// It is the bench's walk step for step. Its LCG is JS arithmetic on a
    /// double: from the second draw the product is past 2^53 and loses its
    /// low digits, so the seed is a `Double` here as there (an exact `Int`
    /// draws 642666333 second where the bench draws 642666240). `draws`,
    /// the last `seed` and `fnv` are the bench's own, from Node over
    /// src/utils/checkinSetup.js: the first eight seeds, and FNV-1a over
    /// each step's `${times.join(',')}/${spare as 1 and 0}/${timesCount};`.
    @Test func noSequenceOfSlotChangesBreaksTheCount() {
        var seed: Double = 7
        var draws: [Double] = []
        func rand(_ n: Int) -> Int {
            let product = seed * 1_103_515_245
            seed = (product + 12345).truncatingRemainder(dividingBy: 2_147_483_648)
            if draws.count < 8 { draws.append(seed) }
            return Int(seed.truncatingRemainder(dividingBy: Double(n)))
        }
        var fnv: UInt32 = 0x811c_9dc5
        func feed(_ d: CheckinDraft) {
            let line = d.times.joined(separator: ",") + "/" + d.spare.map { $0 ? "1" : "0" }.joined() + "/"
                + (d.timesCount.map { String($0) } ?? "null") + ";"
            for unit in line.utf16 {
                fnv ^= UInt32(unit)
                fnv = fnv &* 0x0100_0193
            }
        }
        let pool = ["06:00", "07:30", "09:15", "12:30", "15:00", "18:45", "20:30", "22:00", ""]
        var steps = 0
        var broken: [String] = []
        for count in 1...5 {
            for have in 0...6 {
                let c = Self.checkin(["id": "x", "name": "X", "trackers": [], "schedule": ["kind": "times", "count": .int(count)]])
                let start = S.draftFrom(c, device: Self.device(Array(pool.prefix(have))))
                var d = start
                for _ in 0..<40 {
                    let before = d.timesCount ?? 0
                    switch rand(3) {
                    case 0:
                        if let p = S.addTimeSlot(d) {
                            d = d.with(p)
                            if d.timesCount != before + 1 { broken.append("add moved \(before) to \(String(describing: d.timesCount))") }
                        } else if d.times.count != S.maxTimes {
                            broken.append("add refused below 24")
                        }
                    case 1:
                        let i = rand(d.times.count)
                        let wasSpare = d.spare[i]
                        if let p = S.removeTimeSlot(d, at: i) { d = d.with(p) }
                        let after = d.timesCount ?? 0
                        if after > before { broken.append("taking out raised \(before) to \(after)") }
                        if wasSpare, after != before { broken.append("a spare one changed \(before)") }
                        if !wasSpare, after != max(1, before - 1) { broken.append("a counted one moved \(before) to \(after)") }
                    default:
                        let i = rand(d.times.count)
                        let t = pool[rand(pool.count)]
                        d.times[i] = t
                        if d.timesCount != before { broken.append("typing changed the count") }
                    }
                    let counted = d.spare.count { !$0 }
                    if d.spare.count != d.times.count || counted != d.timesCount || (d.timesCount ?? 0) < 1 || d.times.count < (d.timesCount ?? 0)
                        || S.scheduleFromDraft(d).count != d.timesCount {
                        broken.append("invariants at count \(count), have \(have): \(d.times) \(d.spare) \(String(describing: d.timesCount))")
                    }
                    feed(d)
                    steps += 1
                }
                var u = start
                for _ in 0..<3 { if let p = S.addTimeSlot(u) { u = u.with(p) } }
                for _ in 0..<3 { if let p = S.removeTimeSlot(u, at: u.times.count - 1) { u = u.with(p) } }
                if S.draftKey(u) != S.draftKey(start) { broken.append("three added and taken out (count \(count), \(have) here)") }
            }
        }
        #expect(broken.isEmpty, "\(broken.prefix(5))")
        #expect(steps > 1000)
        #expect(steps == 1400)
        #expect(draws == [1_282_168_116, 642_666_240, 1_164_563_200, 2_119_763_712, 1_443_507_200, 1_136_454_656,
                          1_868_082_176, 1_965_648_896])
        #expect(seed == 188_191_744)
        #expect(fnv == 164_075_501)
    }

    @Test func turnedIntoTimesHereItNeedsATime() {
        let c = Self.checkin(["id": "mood", "name": "Mood", "trackers": [], "schedule": ["kind": "random", "count": 3]])
        var d = S.draftFrom(c, device: CheckinDevice(), suggest: "")
        d.kind = "times"
        #expect(d.timesCount == nil)
        var empty = d
        empty.times = [""]
        #expect(S.validateDraft(empty)["times"] == "Add a time, like 20:30.")
        var two = d
        two.times = ["07:00", "", "12:00"]
        #expect(S.scheduleFromDraft(two).raw == ["kind": "times", "count": 2])
        let fresh = S.draftFrom(nil, device: CheckinDevice(), suggest: "20:30")
        let added = fresh.with(S.addTimeSlot(fresh) ?? DraftSlotPatch(times: [], spare: [], timesCount: nil))
        #expect(added.times == ["20:30", ""] && added.timesCount == nil)
        #expect(S.scheduleFromDraft(added).count == 1)
    }

    @Test func theSameTimeTwiceIsAnError() {
        var base = S.draftFrom(nil, device: CheckinDevice())
        base.name = "Evening"
        base.trackers = ["at://a/b/c"]
        var d = base
        d.times = ["20:30", "20:30"]
        #expect(S.validateDraft(d)["times"] == "Two of the times are the same. Change one or take it out.")
        d.times = ["7:00", "07:00"]
        #expect(S.validateDraft(d)["times"] == "Two of the times are the same. Change one or take it out.")
        d.times = ["07:00", "20:30"]
        #expect(S.validateDraft(d)["times"] == nil)
    }

    @Test func sixtyFourTrackersAtMost() {
        let uris = (0..<66).map { "at://did:plc:a/to.atpota.tracker.number/t\($0)" }
        var d = S.draftFrom(nil, device: CheckinDevice())
        d.name = "Big"
        d.trackers = uris
        #expect(S.validateDraft(d, asked: 64, missing: 0)["trackers"] == "A check-in can ask up to 64 trackers. Take 2 out.")
        #expect(S.validateDraft(d, asked: 63, missing: 3)["trackers"]
            == "A check-in can ask up to 64 trackers, counting 3 deleted ones it still lists. Take 2 out.")
        d.trackers = Array(uris.prefix(64))
        #expect(S.validateDraft(d, asked: 64)["trackers"] == nil)
        #expect(S.savedTrackerUris([uris[0], uris[0], "nope", uris[1]]) == [uris[0], uris[1]])
    }

    @Test func suggestName() {
        #expect(S.suggestName([], time: "20:30") == "Evening")
        #expect(S.suggestName(["Morning", "Evening"], time: "12:00") == "Midday")
        #expect(S.suggestName(["evening"], time: "20:30") == "Morning")
        #expect(S.suggestName(["Evening", "Morning", "Midday", "Night", "Weekend review"], time: "") == "")
        #expect(S.validateDraft(CheckinDraft(), nameHint: "Midday")["name"] == "Give it a name, like Midday.")
        #expect(S.validateDraft(CheckinDraft(), nameHint: "")["name"] == "Give it a name.")
    }

    @Test func aNewCheckin() {
        let d = S.draftFrom(nil, device: CheckinDevice(), suggest: S.suggestTime(["20:30"]))
        #expect(d.kind == "times")
        #expect(d.times == ["07:00"])
        #expect(d.name == "")
        #expect(d.original == nil)
        #expect(d.timesCount == nil)
        #expect(S.validateDraft(d) == ["name": "Give it a name, like Evening.", "trackers": "Pick at least one tracker to ask about."])
        var empty = d
        empty.times = [""]
        #expect(S.validateDraft(empty)["times"] == "Add a time, like 20:30.")
        #expect(S.suggestTime([]) == "20:30")
        #expect(S.suggestTime(["20:30", "07:00", "12:00"]) == "")
    }

    @Test func scheduleFromDraftOfEveryKindHoldsNoClockTime() throws {
        let base = S.draftFrom(nil, device: CheckinDevice())
        var times = base
        times.kind = "times"
        times.times = ["20:30", "", "07:00", "07:00"]
        times.days = [1, 2, 3, 4, 5]
        #expect(S.scheduleFromDraft(times).raw == ["kind": "times", "count": 2, "days": [1, 2, 3, 4, 5]])
        #expect(S.deviceFromDraft(times) == DeviceFromDraft(touches: true, times: ["07:00", "20:30"], window: nil))
        var random = base
        random.kind = "random"
        random.draws = 3
        random.window = CheckinWindow(from: "10:00", to: "20:00")
        random.days = S.allDays
        #expect(S.scheduleFromDraft(random).raw == ["kind": "random", "count": 3])
        #expect(S.deviceFromDraft(random) == DeviceFromDraft(touches: true, times: nil, window: CheckinWindow(from: "10:00", to: "20:00")))
        var count = base
        count.kind = "count"
        count.perPeriod = 2
        count.period = "week"
        count.days = [1]
        #expect(S.scheduleFromDraft(count).raw == ["kind": "count", "count": 2, "period": "week"])
        #expect(S.deviceFromDraft(count) == DeviceFromDraft(touches: true, times: nil, window: nil))
        var anytime = base
        anytime.kind = "anytime"
        #expect(S.scheduleFromDraft(anytime).raw == ["kind": "anytime"])
        for d in [times, random, count] {
            let raw = S.scheduleFromDraft(d).raw
            let text = String(decoding: try TrackerJSON.encode(.object(raw)), as: UTF8.self)
            #expect(!text.contains(":00") && raw["times"] == nil && raw["window"] == nil && raw["remind"] == nil, "\(text)")
        }
    }

    @Test func anUnknownKindIsKeptWhole() {
        let c = Self.checkin(["id": "x", "name": "X", "trackers": [], "schedule": ["kind": "hourly", "every": 2]])
        let d = S.draftFrom(c, device: CheckinDevice())
        #expect(d.kind == "hourly")
        #expect(S.scheduleFromDraft(d).raw == ["kind": "hourly", "every": 2])
        #expect(S.deviceFromDraft(d) == DeviceFromDraft(touches: false, times: nil, window: nil))
    }

    @Test func draftsOfRandomAndCountCheckins() throws {
        let p = try Self.preview("count")
        let all = Self.checkins(p)
        let moodSample: CheckinDef = try #require(all.first { $0.id == "mood-sample" })
        let mood = S.draftFrom(moodSample, device: p.device["mood-sample"])
        #expect(mood.kind == "random" && mood.draws == 3 && mood.window == CheckinWindow(from: "10:00", to: "20:00") && mood.paused)
        let weighIn: CheckinDef = try #require(all.first { $0.id == "weigh-in" })
        let weigh = S.draftFrom(weighIn, device: CheckinDevice())
        #expect(weigh.kind == "count" && weigh.perPeriod == 2 && weigh.period == "week")
    }

    @Test func validateDraft() {
        var base = S.draftFrom(nil, device: CheckinDevice())
        base.name = "Evening"
        base.trackers = ["at://a/b/c"]
        #expect(S.validateDraft(base).isEmpty)
        var blank = base
        blank.name = "   "
        #expect(S.validateDraft(blank)["name"] == "Give it a name, like Evening.")
        #expect(S.validateDraft(base, asked: 0)["trackers"] == "Pick at least one tracker to ask about.")
        var noDays = base
        noDays.days = []
        #expect(S.validateDraft(noDays)["days"] == "Pick at least one day.")
        noDays.kind = "count"
        #expect(S.validateDraft(noDays)["days"] == nil)
        var random = base
        random.kind = "random"
        random.window = CheckinWindow(from: "10:00", to: "10:00")
        #expect(S.validateDraft(random)["window"] == "The window needs to end at a different time.")
        random.window = CheckinWindow(from: "", to: "10:00")
        #expect(S.validateDraft(random)["window"] == "Give the window a start and an end.")
        random.window = CheckinWindow(from: "22:00", to: "02:00")
        #expect(S.validateDraft(random)["window"] == nil)
        #expect(S.windowCrossesMidnight(CheckinWindow(from: "22:00", to: "02:00")))
        #expect(!S.windowCrossesMidnight(CheckinWindow(from: "10:00", to: "20:00")))
    }

    @Test func promptChangesDraftKeyAndIsDirty() throws {
        let p = try Self.preview()
        let evening = try #require(Self.checkins(p).first { $0.id == "evening" })
        let byUri = F.byUri(p.trackers)
        let d = S.draftFrom(evening, device: p.device["evening"])
        let run = try p.tracker("Run")
        var edited = d
        edited.prompts = [run.uri: "  How far today?  "]
        #expect(S.isDirty(edited, initial: d, byUri))
        #expect(!S.isDirty(d, initial: d, byUri))
        #expect(S.promptChanges(edited, byUri).map { [$0.tracker.tracker.name, $0.prompt] } == [["Run", "How far today?"]])
        #expect(S.promptChanges(d, byUri).isEmpty)
        var same = d
        same.prompts = [run.uri: "How far did you run? "]
        #expect(!S.isDirty(same, initial: d, byUri))
        var notIn = d
        notIn.prompts = [try p.tracker("Meditate").uri: "Sat today?"]
        #expect(S.promptChanges(notIn, byUri).isEmpty)
        #expect(!S.isDirty(notIn, initial: d, byUri))
        // Another device changes Stretch's question while this page edits the name.
        var stretch = try p.tracker("Stretch")
        stretch.value["prompt"] = "Stretched?"
        var remote = byUri
        remote[stretch.uri] = stretch
        var renamed = d
        renamed.name = "Night"
        #expect(S.promptChanges(renamed, remote).isEmpty)
    }

    // MARK: - Trackers

    @Test func trackerChoices() throws {
        let p = try Self.preview()
        let run = try p.tracker("Run")
        let archived = TrackerRef(uri: "at://x/to.atpota.tracker.number/old", rkey: "old", collection: "to.atpota.tracker.number",
                                  value: ["name": "Old", "archivedAt": .string(ISOTime.string(Self.now))])
        let space = TrackerRef(uri: "at://did:plc:a/space/to.atpota.tracker.personal/self/did:plc:a/to.atpota.tracker.number/p", rkey: "p",
                               collection: "to.atpota.tracker.number", space: "at://did:plc:a/space/to.atpota.tracker.personal/self",
                               value: ["name": "Aardvark", "color": "plum"])
        let rows = S.trackerChoices(p.trackers + [archived, space], included: [run.uri], healthDevice: nil)
        let last = try #require(rows.last)
        #expect(last.name == "Aardvark" && last.blocked == .space)
        #expect(!rows.contains { $0.name == "Old" })
        let names = rows.filter { $0.blocked == nil }.map(\.name)
        #expect(names == names.stableSorted { jsLocaleCompareBase($0, $1) < 0 })
        #expect(rows.first { $0.name == "Run" }?.included == true)
        #expect(rows.first { $0.name == "Run" }?.color == "brick")
        #expect(rows.first { $0.name == "Weight" }?.color == "grey")
        #expect(last.why == "In a space, so it can’t be added: anyone can look up a check-in")
        #expect(!last.why.lowercased().contains("private"))
        let withOld = S.trackerChoices([archived], included: [archived.uri], healthDevice: nil)
        #expect(withOld.map { [$0.name, "\($0.archived)", "\($0.included)", $0.why] } == [["Old", "true", "true", "Archived, so it isn’t asked"]])
    }

    @Test func autoTrackedTrackersAreNeverAddedNorCountedAsAsked() throws {
        let p = try Self.preview()
        let run = try p.tracker("Run")
        var auto = run
        auto.value["connection"] = ["collection": "app.bsky.feed.post", "metric": "count"]
        var byUri = F.byUri(p.trackers)
        byUri[run.uri] = auto
        let all = p.trackers.map { $0.uri == run.uri ? auto : $0 }
        #expect(!S.canAsk(auto, healthDevice: nil))
        let off = try #require(S.trackerChoices(all, included: [], healthDevice: nil).first { $0.uri == run.uri })
        #expect(off.blocked == .connected && off.connected && off.why == "Logs itself from your Bluesky posts, so a check-in doesn’t ask it")
        let on = try #require(S.trackerChoices(all, included: [run.uri], healthDevice: nil).first { $0.uri == run.uri })
        #expect(on.blocked == nil)
        #expect(S.toggleIn([], uri: run.uri, on: true, byUri, healthDevice: nil) == [])
        #expect(S.toggleIn([run.uri], uri: run.uri, on: false, byUri, healthDevice: nil) == [])
        let evening = try #require(Self.checkins(p).first { $0.id == "evening" })
        let list = evening.trackers ?? []
        #expect(S.trackerCounts(list, byUri, healthDevice: nil) == (5, 0))
        #expect(S.askedTrackers(evening, byUri, healthDevice: nil).count == 5)
        #expect(S.checkinRow(evening, device: Self.device(["20:30"]), byUri: byUri, healthDevice: nil).subtitle == "Every day at 20:30 · 5 trackers")
        let row = try #require(S.orderRows(list, byUri, healthDevice: nil).first { $0.uri == run.uri })
        #expect(!row.asked && row.connected)
        var onlyAuto = S.draftFrom(evening, device: CheckinDevice())
        onlyAuto.trackers = [run.uri]
        let counts = S.trackerCounts(onlyAuto.trackers, byUri, healthDevice: nil)
        #expect(S.validateDraft(onlyAuto, asked: counts.asked, missing: counts.missing)["trackers"] == "Pick at least one tracker to ask about.")
        #expect(S.trackerCounts([run.uri, "at://gone/x/y"], byUri, healthDevice: nil) == (0, 1))
    }

    /// 00 C-8: a tracker Apple Health fills in is never asked either, and
    /// the link of a sensitive type is only on this device.
    @Test func aTrackerAppleHealthFillsInIsNeverAsked() throws {
        let p = try Self.preview()
        let byUri = F.byUri(p.trackers)
        let run = try p.tracker("Run")
        let reads: JSONObject = ["metric": "stepCount", "direction": "read"]
        // In the record: every device knows.
        var linked = run
        linked.value["health"] = .object(reads)
        #expect(!S.canAsk(linked, healthDevice: nil))
        #expect(S.notAskedWhy(linked, healthDevice: nil) == "Logs itself from Apple Health, so a check-in doesn’t ask it")
        var saveOnly = run
        saveOnly.value["health"] = ["metric": "stepCount", "direction": "write"]
        #expect(S.canAsk(saveOnly, healthDevice: nil) && S.notAskedWhy(saveOnly, healthDevice: nil) == "")
        // Only on this device: nil asks it, this device's state does not.
        let here = HealthDeviceState(trackers: [run.uri: HealthDeviceEntry(syncHere: true, metric: "sleepAnalysis", localLink: reads)])
        #expect(S.canAsk(run, healthDevice: nil))
        #expect(!S.canAsk(run, healthDevice: here))
        #expect(S.notAskedWhy(run, healthDevice: here) == "Logs itself from Apple Health, so a check-in doesn’t ask it")
        let choice = try #require(S.trackerChoices(p.trackers, included: [], healthDevice: here).first { $0.uri == run.uri })
        #expect(choice.blocked == .connected && choice.connected)
        #expect(S.toggleIn(["a"], uri: run.uri, on: true, byUri, healthDevice: here) == ["a"])
        #expect(S.toggleIn(["a"], uri: run.uri, on: true, byUri, healthDevice: nil) == ["a", run.uri])
        let evening = try #require(Self.checkins(p).first { $0.id == "evening" })
        #expect(S.trackerCounts(evening.trackers ?? [], byUri, healthDevice: here) == (5, 0))
        #expect(S.askedTrackers(evening, byUri, healthDevice: here).count == 5)
        #expect(S.checkinRow(evening, device: nil, byUri: byUri, healthDevice: here).count == 5)
        let row = try #require(S.orderRows(evening.trackers ?? [], byUri, healthDevice: here).first { $0.uri == run.uri })
        #expect(!row.asked && row.connected && row.why == "Logs itself from Apple Health, so a check-in doesn’t ask it")
        // A connection is named before Apple Health.
        var both = linked
        both.value["connection"] = ["collection": "app.bsky.feed.post"]
        #expect(S.notAskedWhy(both, healthDevice: here) == "Logs itself from your Bluesky posts, so a check-in doesn’t ask it")
    }

    @Test func toggleInRefusesSpaceTrackersAndAppends() {
        let space = TrackerRef(uri: "at://did:plc:a/space/to.atpota.tracker.personal/self/did:plc:a/to.atpota.tracker.number/p", rkey: "p",
                               collection: "to.atpota.tracker.number", space: "s", value: [:])
        let byUri = [space.uri: space]
        #expect(S.toggleIn(["a", "b"], uri: "c", on: true, byUri, healthDevice: nil) == ["a", "b", "c"])
        #expect(S.toggleIn(["a", "b", "c"], uri: "b", on: false, byUri, healthDevice: nil) == ["a", "c"])
        #expect(S.toggleIn(["a"], uri: space.uri, on: true, byUri, healthDevice: nil) == ["a"])
        #expect(S.toggleIn(["a", "b"], uri: "a", on: true, byUri, healthDevice: nil) == ["b", "a"])
    }

    @Test func moveInSwapsWithTheNextShownRow() throws {
        let shown = { (u: String) in u != "gone" }
        let up = try #require(S.moveIn(["a", "b", "c"], uri: "b", delta: -1))
        #expect(up.list == ["b", "a", "c"] && up.index == 0 && up.total == 3)
        let down = try #require(S.moveIn(["a", "b", "c"], uri: "b", delta: 1))
        #expect(down.list == ["a", "c", "b"] && down.index == 2 && down.total == 3)
        #expect(S.moveIn(["a", "b", "c"], uri: "a", delta: -1) == nil)
        #expect(S.moveIn(["a", "b", "c"], uri: "c", delta: 1) == nil)
        let hidden = try #require(S.moveIn(["a", "gone", "b"], uri: "b", delta: -1, isShown: shown))
        #expect(hidden.list == ["b", "gone", "a"] && hidden.index == 0 && hidden.total == 2)
        #expect(S.moveIn(["a"], uri: "x", delta: 1) == nil)
        #expect(S.movedWords("Run", delta: -1, index: 1, total: 6) == "Run moved up, 2 of 6.")
        #expect(S.movedWords("Run", delta: 1, index: 5, total: 6) == "Run moved down, 6 of 6.")
    }

    @Test func orderRows() throws {
        let p = try Self.preview()
        let evening = try #require(Self.checkins(p).first { $0.id == "evening" })
        let rows = S.orderRows((evening.trackers ?? []) + ["at://gone/x/y"], F.byUri(p.trackers), healthDevice: nil)
        #expect(rows.map(\.name) == ["Water", "Stretch", "Mood", "Run", "Strength", "Garden log"])
    }

    @Test func theCopyIsSentenceCaseWithNoDashOrExclamation() {
        let words = S.setupKinds.flatMap { [$0.title, $0.description] }
            + [S.validateDraft(CheckinDraft())["name"] ?? "", S.validateDraft(CheckinDraft())["trackers"] ?? ""]
        for w in words {
            #expect(!w.contains("—") && !w.contains("!"), "\(w)")
            let rest = String(w.dropFirst()).replacingOccurrences(of: "Evening", with: "evening")
            let midCapital = rest.split(separator: " ").contains { $0.first?.isUppercase == true }
            #expect(w.first?.isUppercase == true && !midCapital, "sentence case: \(w)")
        }
    }

    @Test func thePrivacyLine() {
        let l = S.privacyLine
        #expect(l.count { $0 == "." || $0 == "?" } == 1)
        #expect(l.contains("look up") && l.contains("said no to") && l.contains("on this device"))
        for word in ["—", "!", "private", "encrypt", "remind", "public", "off your profile"] {
            #expect(!l.lowercased().contains(word), "\(word)")
        }
    }

    @Test func theConstants() {
        #expect(S.weekdays.map(\.short) == ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"])
        #expect(S.weekdays.map(\.value) == S.allDays)
        #expect(S.setupKinds.map(\.value) == [.times, .random, .count, .anytime])
        #expect(S.nameMax == 64 && S.maxTimes == 24 && S.maxCheckins == 32 && S.maxCheckinTrackers == 64)
        #expect(S.errorOrder == ["name", "trackers", "times", "days", "window"])
    }
}
