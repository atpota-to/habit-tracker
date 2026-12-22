// The check-in setup screens' model: `src/utils/checkinSetup.js` (docs/ios/
// port/04-utils-core.md §2.4, §3.11; vectors §5.6, from
// `scripts/check-checkin-setup.mjs`). Europe/London at Sunday 18 October 2026,
// 20:20; the check-ins and trackers are the bench's own preview fixture
// (`preview-london-2026-10-18T2020.json`).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct CheckinSetupTests {
    typealias B = CheckinBench
    typealias S = CheckinSetup

    // MARK: Fixtures

    struct Preview {
        var trackers: [TrackerRef]
        var checkins: [CheckinDef]
        var device: [String: CheckinDevice]
        var byUri: [String: TrackerRef] { Dictionary(uniqueKeysWithValues: trackers.map { ($0.uri, $0) }) }

        init(_ variant: String = "artboard") throws {
            let file = try TrackerJSON.decode(Fixtures.data("preview-london-2026-10-18T2020.json"))
            let v = try #require(file.objectValue?["variants"]?.objectValue?[variant]?.objectValue)
            let snapshot = try #require(v["snapshot"]?.objectValue)
            trackers = try #require(snapshot["trackers"]?.arrayValue).map { t in
                let t = try #require(t.objectValue)
                let uri = try #require(t["uri"]?.stringValue)
                return TrackerRef(uri: uri, rkey: try #require(t["rkey"]?.stringValue),
                                  collection: String(uri.split(separator: "/")[2]), value: try #require(t["value"]?.objectValue))
            }
            checkins = try #require(snapshot["checkins"]?.objectValue?["value"]?.objectValue?["checkins"]?.arrayValue)
                .map { CheckinDef(raw: try #require($0.objectValue)) }
            device = try #require(v["device"]?.objectValue?["settings"]?.objectValue)
                .mapValues { try JSONDecoder().decode(CheckinDevice.self, from: TrackerJSON.encode($0)) }
        }

        func tracker(_ name: String) throws -> TrackerRef { try #require(trackers.first { $0.value["name"] == .string(name) }) }
        func checkin(_ id: String) throws -> CheckinDef { try #require(checkins.first { $0.id == id }) }
    }

    static func setup(_ locale: String = "en-GB") -> CheckinSetup {
        CheckinSetup(cal: B.london, words: DateWords(locale: Locale(identifier: locale), cal: B.london))
    }

    static func times(_ count: Int) -> CheckinDef { B.checkin("evening", ["kind": "times", "count": .int(count)], name: "Evening") }

    static func apply(_ p: DraftSlotPatch?, to d: CheckinDraft) -> CheckinDraft {
        guard let p else { return d }
        var d = d
        d.take(p)
        return d
    }

    static func added(_ d: CheckinDraft) -> CheckinDraft { apply(S.addTimeSlot(d), to: d) }
    static func removed(_ d: CheckinDraft, _ i: Int) -> CheckinDraft { apply(S.removeTimeSlot(d, at: i), to: d) }

    static func changed(_ d: CheckinDraft, _ change: (inout CheckinDraft) -> Void) -> CheckinDraft {
        var d = d
        change(&d)
        return d
    }

    /// The schedule a draft writes, whole.
    static func written(_ d: CheckinDraft) -> JSONObject { S.scheduleFromDraft(d).raw }

    /// A new check-in with its name and a tracker filled in.
    static let filled = changed(S.draftFrom(nil, device: nil)) { ($0.name, $0.trackers) = ("Evening", ["at://a/b/c"]) }

    static let spaceTracker = TrackerRef(
        uri: "at://did:plc:a/space/to.atpota.tracker.personal/self/did:plc:a/to.atpota.tracker.number/p", rkey: "p",
        collection: "to.atpota.tracker.number", space: "at://did:plc:a/space/to.atpota.tracker.personal/self",
        value: ["name": "Aardvark", "color": "plum"])
    static let archived = TrackerRef(uri: "at://x/to.atpota.tracker.number/old", rkey: "old", collection: "to.atpota.tracker.number",
                                     value: ["name": "Old", "archivedAt": "2026-10-18T19:20:00.000Z"])

    /// Run, pulling itself in from Bluesky posts.
    static func connected(_ run: TrackerRef) -> TrackerRef {
        var run = run
        run.value["connection"] = ["collection": "app.bsky.feed.post", "metric": "count"]
        return run
    }

    // MARK: Words

    @Test func countsAndLists() {
        let counts: [(Int, String)] = [(1, "Once"), (2, "Twice"), (3, "3 times"), (0, "Once"), (99, "24 times")]
        for (n, want) in counts { #expect(S.howMany(.int(n)) == want) }
        // Node: `Number(n) || 1`, so a count kept as text still reads.
        #expect(S.howMany(nil) == "Once" && S.howMany("3") == "3 times" && S.howMany("x") == "Once")
        #expect([[], ["a"], ["a", "b"], ["a", "b", "c"]].map { S.joinWords($0) } == ["", "a", "a and b", "a, b and c"])
        #expect([0, 1, 6].map(S.trackerCount) == ["No trackers", "1 tracker", "6 trackers"])
    }

    @Test func dayWords() {
        for every in [nil, [], [7, 6, 5, 4, 3, 2, 1]] as [[JSONValue]?] {
            #expect(S.daysPhrase(every).lead == "Every day" && S.daysPhrase(every).every)
        }
        #expect(S.daysPhrase([1, 2, 3, 4, 5]).lead == "Weekdays" && S.daysPhrase([7, 6]).tail == "on weekends")
        #expect(S.daysPhrase([5, 1, 3]).lead == "Mon, Wed and Fri" && S.daysPhrase([0, 8, 2]).lead == "Tue")
        #expect(S.cleanTimes(["20:30", "7:00", "20:30", "", "nope", "25:00"]) == ["07:00", "20:30"])
    }

    @Test func scheduleWords() {
        func words(_ s: JSONObject, _ d: CheckinDevice? = nil) -> String { S.scheduleWords(B.checkin("x", s), device: d) }
        let (one, two, three): (JSONObject, JSONObject, JSONObject) = (["kind": "times", "count": 1], ["kind": "times", "count": 2],
                                                                       ["kind": "times", "count": 3])
        #expect(words(one, B.times("20:30")) == "Every day at 20:30")
        #expect(words(["kind": "times", "count": 2, "days": [1, 2, 3, 4, 5]], B.times("12:30", "07:00")) == "Weekdays at 07:00 and 12:30")
        #expect(words(one) == "Every day · no time on this device yet" && words(two) == "Every day · no times on this device yet")
        #expect(words(one, B.times("07:00", "20:30")) == "Every day at 07:00")
        #expect(words(two, B.times("20:30")) == "Every day at 20:30 · one more with no time on this device yet")
        #expect(words(three, B.times("20:30")) == "Every day at 20:30 · 2 more with no time on this device yet")
        let random: JSONObject = ["kind": "random", "count": 3]
        #expect(words(random, B.window("10:00", "20:00")) == "3 times between 10:00 and 20:00")
        #expect(words(random) == "3 times between 10:00 and 20:00")
        #expect(words(["kind": "random", "count": 2, "days": [6, 7]], B.window("09:00", "17:00")) == "Twice between 09:00 and 17:00 on weekends")
        #expect(words(["kind": "count", "count": 2, "period": "week"]) == "Twice a week" && words(["kind": "count", "count": 1]) == "Once a day")
        #expect(words(["kind": "anytime"]) == "When you start it" && words(["kind": "hourly"]) == "When you start it")
        #expect(S.scheduleWords(CheckinDef(raw: [:]), device: nil) == "When you start it" && S.scheduleWords(nil, device: nil) == "When you start it")
        for line in [words(one, B.times("20:30")), words(random)] {
            #expect(line.range(of: "remind|notif|we.ll ask", options: [.regularExpression, .caseInsensitive]) == nil)
        }
    }

    // MARK: The list

    @Test func fixtureRows() throws {
        let p = try Preview("count")
        let by = p.byUri
        let rows = p.checkins.map { S.checkinRow($0, device: p.device[$0.id ?? ""], byUri: by, health: [:]) }
        #expect(rows.map(\.title) == ["Morning", "Evening", "Mood", "Weigh in"])
        #expect(rows.map(\.subtitle) == [
            "Every day at 07:00 · 2 trackers", "Every day at 20:30 · 6 trackers", "3 times between 10:00 and 20:00 · 1 tracker",
            "Twice a week · 1 tracker",
        ])
        #expect(rows.map(\.paused) == [false, false, true, false])
    }

    @Test func whichTrackersAreAsked() throws {
        let p = try Preview()
        let run = try p.tracker("Run")
        var by = p.byUri
        (by[Self.archived.uri], by[Self.spaceTracker.uri]) = (Self.archived, Self.spaceTracker)
        let c = B.checkin("x", [:], trackers: [run.uri, "at://gone/x/y", Self.archived.uri, Self.spaceTracker.uri, run.uri])
        #expect(S.askedTrackers(c, by, health: [:]) == [run])
    }

    // MARK: Pauses

    @Test func pauseWords() throws {
        let s = Self.setup()
        func state(_ until: String?) -> PauseState {
            s.pauseState(CheckinsValue(raw: until.map { ["pausedUntil": .string($0)] } ?? [:]), now: B.NOW)
        }
        #expect(s.pauseState(nil, now: B.NOW) == PauseState() && !state("2020-01-01T00:00:00Z").paused && state(nil) == PauseState())
        let end = try #require(s.pauseEnd(for: "2026-10-26"))
        #expect(end == B.at("2026-10-26", "00:00"))
        #expect(state(ISOTime.string(end)) == PauseState(paused: true, until: end))
        #expect(s.untilWords(end, now: B.NOW) == "Monday 26 October")
        #expect(Self.setup("en-US").untilWords(end, now: B.NOW) == "Monday, October 26")
        let next = s.untilWords(B.at("2027-01-04", "00:00"), now: B.NOW)
        #expect(["Monday 4 January 2027", "Monday, 4 January 2027"].contains(next), "\(next)")
        #expect(s.untilWords(B.at("2026-10-20", "14:00"), now: B.NOW) == "Tuesday 20 October, 14:00")
        #expect(s.untilWords(nil, now: B.NOW).isEmpty && s.pauseEnd(for: "2026-02-30") == nil && s.pauseEnd(for: nil) == nil)
        #expect(s.dayAfter(B.NOW, 1) == "2026-10-19" && s.dayAfter(B.NOW, 7) == "2026-10-25")
    }

    // MARK: Drafts

    @Test func aRoundTrip() throws {
        let p = try Preview()
        let evening = try p.checkin("evening")
        let d = S.draftFrom(evening, device: p.device["evening"])
        #expect(d.name == "Evening" && d.kind == "times" && d.times == ["20:30"] && d.timesCount == 1 && d.days == S.allDays)
        #expect(d.trackers == evening.trackers && !d.paused && d.prompts.isEmpty)
        #expect(Self.written(d) == ["kind": "times", "count": 1])
        #expect(S.deviceFromDraft(d) == DeviceFromDraft(touches: true, times: ["20:30"]))
        #expect(S.validateDraft(d).isEmpty && S.timesNote(d).isEmpty)
        #expect(S.draftKey(d) == S.draftKey(S.draftFrom(evening, device: p.device["evening"])))
    }

    @Test func aSecondDeviceWithNoTime() {
        let d = S.draftFrom(Self.times(1), device: CheckinDevice())
        #expect(d.times == [""] && S.validateDraft(d)["times"] == nil)
        let renamed = Self.changed(d) { ($0.name, $0.paused) = ("Night", true) }
        #expect(Self.written(renamed) == ["kind": "times", "count": 1])
        #expect(S.deviceFromDraft(renamed) == DeviceFromDraft(touches: true, times: []))
        #expect(S.timesNote(d) == "A time left empty isn’t set on this device, so that one shows up when you open the app.")
    }

    @Test func twiceWithOneTimeHere() {
        let d = S.draftFrom(Self.times(2), device: B.times("20:30"))
        #expect(d.times == ["20:30", ""] && d.timesCount == 2)
        let renamed = Self.changed(d) { $0.name = "Night" }
        #expect(Self.written(renamed)["count"] == 2 && S.deviceFromDraft(renamed).times == ["20:30"])
        #expect(S.validateDraft(renamed, asked: 1).isEmpty)
        let fewer = Self.removed(d, 1)
        #expect(fewer.times == ["20:30"] && Self.written(fewer)["count"] == 1)
        let more = Self.added(d)
        #expect(more.times == ["20:30", "", ""] && Self.written(more)["count"] == 3)
    }

    @Test func moreTimesHereThanTheCount() {
        let d = S.draftFrom(Self.times(1), device: B.times("20:30", "07:30"))
        #expect(d.times == ["07:30", "20:30"] && Self.written(d)["count"] == 1 && S.deviceFromDraft(d).times == ["07:30", "20:30"])
        #expect(S.timesNote(d) == "It asks once a day, so this device uses the earliest one.")
        #expect(S.timesNote(S.draftFrom(Self.times(2), device: B.times("07:30", "12:00", "20:30")))
            == "It asks twice a day, so this device uses the earliest 2.")
    }

    @Test func aSlotMovesTheCountByOne() throws {
        let device = B.times("07:30", "12:30", "20:30")
        let d = S.draftFrom(Self.times(1), device: device)
        #expect(d.spare == [false, true, true] && d.timesCount == 1)

        let less = Self.removed(d, 2)
        #expect(Self.written(less) == ["kind": "times", "count": 1] && S.deviceFromDraft(less).times == ["07:30", "12:30"])
        let saved = B.checkin("evening", Self.written(less))
        #expect(S.scheduleWords(saved, device: B.times("07:30", "12:30")) == "Every day at 07:30")
        #expect(S.scheduleWords(saved, device: B.times("20:30")) == "Every day at 20:30")

        let more = Self.added(d)
        #expect(more.times == ["07:30", "12:30", "20:30", ""] && more.timesCount == 2)
        #expect(S.timesNote(more) == "It asks twice a day, so this device uses the earliest 2.")
        let back = Self.removed(more, 3)
        #expect(S.draftKey(back) == S.draftKey(d) && back.spare == d.spare)
        #expect(Self.removed(Self.changed(more) { $0.times[3] = "22:00" }, 3).timesCount == 1)

        let first = Self.removed(d, 0)
        #expect(first.times == ["12:30", "20:30"] && first.spare == [false, true] && first.timesCount == 1)
        #expect(Self.removed(Self.changed(d) { $0.times[2] = "" }, 2).timesCount == 1)
        let two = Self.changed(S.draftFrom(Self.times(2), device: device)) { $0.times[2] = "" }
        #expect(S.timesNote(two).isEmpty && Self.removed(two, 2).timesCount == 2)
        #expect(S.removeTimeSlot(d, at: 3) == nil && S.removeTimeSlot(d, at: -1) == nil)
        #expect(S.removeTimeSlot(S.draftFrom(Self.times(1), device: B.times("07:30")), at: 0)
            == DraftSlotPatch(times: [""], spare: [false], timesCount: 1))
    }

    /// iOS's own: a new slot's time, which the web leaves empty.
    /// Dragged, which the web can't do: the ones shown move, the rest keep
    /// their places.
    @Test func dropsAmongTheRowsShown() throws {
        let list = ["a", "gone", "b", "c"], isShown = { (uri: String) in uri != "gone" }
        let first = try #require(CheckinSetup.dropIn(list, uri: "c", before: "a", isShown: isShown))
        #expect(first.list == ["c", "gone", "a", "b"] && first.delta == -1 && first.index == 0 && first.total == 3)
        let last = try #require(CheckinSetup.dropIn(list, uri: "a", before: nil, isShown: isShown))
        #expect(last.list == ["b", "gone", "c", "a"] && last.delta == 1 && last.index == 2)
        // One place is what its button does.
        let one = CheckinSetup.dropIn(list, uri: "b", before: "a", isShown: isShown)?.list
        #expect(one == CheckinSetup.moveIn(list, uri: "b", delta: -1, isShown: isShown)?.list)
        #expect(CheckinSetup.dropIn(list, uri: "a", before: "b", isShown: isShown) == nil)
        #expect(CheckinSetup.dropIn(list, uri: "a", before: "a", isShown: isShown) == nil)
        #expect(CheckinSetup.dropIn(list, uri: "gone", before: "a", isShown: isShown) == nil)
    }

    @Test func aNewSlotStartsAtATimeThatIsFree() {
        #expect(S.freeTime([]) == "20:30" && S.freeTime(["20:30"]) == "07:00" && S.freeTime(["20:30", "07:00", ""]) == "12:00")
        #expect(S.freeTime(["07:00", "12:00", "20:30"]) == "21:30")
        #expect(S.freeTime(["07:00", "12:00", "20:30", "23:15"]) == "00:15")
        #expect(S.freeTime(["07:00", "12:00", "20:30", "21:30", "22:30"]) == "23:30")
        var d = S.draftFrom(Self.times(1), device: B.times("07:30"))
        if let more = S.addTimeSlot(d) { d.take(more) }
        #expect(d == Self.added(S.draftFrom(Self.times(1), device: B.times("07:30"))) && d.times.count == 2 && d.timesCount == 2)
    }

    /// The bench's seeded walk over add, take out and type, from 35 shapes. The
    /// seed is a `Double`: the web's product passes 2^53 and rounds.
    @Test func noWalkAsksMoreOftenForTakingATimeOut() throws {
        var seed = 7.0
        func rand(_ n: Int) -> Int {
            seed = (seed * 1_103_515_245 + 12345).truncatingRemainder(dividingBy: 2_147_483_648)
            return Int(seed) % n
        }
        let pool = ["06:00", "07:30", "09:15", "12:30", "15:00", "18:45", "20:30", "22:00", ""]
        var steps = 0
        for count in 1 ... 5 {
            for have in 0 ... 6 {
                let start = S.draftFrom(Self.times(count), device: CheckinDevice(times: Array(pool[..<have])))
                var d = start
                for _ in 0 ..< 40 {
                    let before = try #require(d.timesCount)
                    switch rand(3) {
                    case 0:
                        if let p = S.addTimeSlot(d) {
                            d = Self.apply(p, to: d)
                            #expect(d.timesCount == before + 1)
                        } else {
                            #expect(d.times.count == S.maxTimes)
                        }
                    case 1:
                        let i = rand(d.times.count)
                        let spare = d.spare[i]
                        d = Self.removed(d, i)
                        #expect(d.timesCount == (spare ? before : max(1, before - 1)))
                    default:
                        let i = rand(d.times.count)
                        d.times[i] = pool[rand(pool.count)]
                    }
                    let now = try #require(d.timesCount)
                    #expect(d.spare.count == d.times.count && d.spare.filter { !$0 }.count == now)
                    #expect(now >= 1 && d.times.count >= now && Self.written(d)["count"] == .int(now))
                    steps += 1
                }
                var u = start
                for _ in 0 ..< 3 { u = Self.added(u) }
                for _ in 0 ..< 3 { u = Self.removed(u, u.times.count - 1) }
                #expect(S.draftKey(u) == S.draftKey(start), "count \(count), \(have) here")
            }
        }
        // Node: where the web's own walk ends, so this one took the same steps.
        #expect(steps == 1400 && seed == 188_191_744)
    }

    @Test func turnedIntoTimes() {
        let d = Self.changed(S.draftFrom(B.moodLive, device: CheckinDevice(), suggest: "")) { $0.kind = "times" }
        #expect(d.timesCount == nil)
        #expect(S.validateDraft(Self.changed(d) { $0.times = [""] })["times"] == "Add a time, like 20:30.")
        #expect(Self.written(Self.changed(d) { $0.times = ["07:00", "", "12:00"] }) == ["kind": "times", "count": 2])
        let new = Self.added(S.draftFrom(nil, device: nil, suggest: "20:30"))
        #expect(new.times == ["20:30", ""] && new.timesCount == nil && Self.written(new)["count"] == 1)
    }

    @Test func aNewCheckin() {
        let d = S.draftFrom(nil, device: nil, suggest: S.suggestTime(["20:30"]))
        #expect(d.kind == "times" && d.times == ["07:00"] && d.name.isEmpty && d.original == nil && d.timesCount == nil)
        #expect(S.validateDraft(d) == ["name": "Give it a name, like Evening.", "trackers": "Pick at least one tracker to ask about."])
        #expect(S.validateDraft(Self.changed(d) { $0.times = [""] })["times"] == "Add a time, like 20:30.")
        #expect(S.suggestTime([]) == "20:30" && S.suggestTime(["20:30", "07:00", "12:00"]).isEmpty)
        #expect(S.suggestName([], time: "20:30") == "Evening" && S.suggestName(["Morning", "Evening"], time: "12:00") == "Midday")
        #expect(S.suggestName(["evening"], time: "20:30") == "Morning")
        #expect(S.suggestName(["Evening", "Morning", "Midday", "Night", "Weekend review"], time: "").isEmpty)
    }

    /// Every kind, and never a clock time in the record.
    @Test func whatIsWritten() throws {
        let base = S.draftFrom(nil, device: nil)
        let times = Self.changed(base) { ($0.times, $0.days) = (["20:30", "", "07:00", "07:00"], [1, 2, 3, 4, 5]) }
        #expect(Self.written(times) == ["kind": "times", "count": 2, "days": [1, 2, 3, 4, 5]])
        #expect(S.deviceFromDraft(times) == DeviceFromDraft(touches: true, times: ["07:00", "20:30"]))
        let window = CheckinWindow(from: "10:00", to: "20:00")
        let random = Self.changed(base) { ($0.kind, $0.draws, $0.window) = ("random", 3, window) }
        #expect(Self.written(random) == ["kind": "random", "count": 3])
        #expect(S.deviceFromDraft(random) == DeviceFromDraft(touches: true, window: window))
        let count = Self.changed(base) { ($0.kind, $0.perPeriod, $0.period, $0.days) = ("count", 2, "week", [1]) }
        #expect(Self.written(count) == ["kind": "count", "count": 2, "period": "week"])
        #expect(S.deviceFromDraft(count) == DeviceFromDraft(touches: true))
        #expect(Self.written(Self.changed(base) { $0.kind = "anytime" }) == ["kind": "anytime"])
        for d in [times, random, count] {
            let json = String(decoding: try TrackerJSON.encode(.object(Self.written(d))), as: UTF8.self)
            #expect(json.range(of: "[0-9][0-9]:[0-9][0-9]", options: .regularExpression) == nil)
            #expect(Set(Self.written(d).keys).isDisjoint(with: CheckinModel.deviceOnlyKeys))
        }
    }

    @Test func anUnknownKindIsKeptWhole() {
        let d = S.draftFrom(B.checkin("x", ["kind": "hourly", "every": 2]), device: nil)
        #expect(d.kind == "hourly" && Self.written(d) == ["kind": "hourly", "every": 2])
        #expect(S.deviceFromDraft(d) == DeviceFromDraft(touches: false))
    }

    @Test func randomAndCountDrafts() throws {
        let p = try Preview("count")
        let mood = S.draftFrom(try p.checkin("mood-sample"), device: p.device["mood-sample"])
        #expect(mood.kind == "random" && mood.draws == 3 && mood.window == CheckinWindow(from: "10:00", to: "20:00") && mood.paused)
        let weigh = S.draftFrom(try p.checkin("weigh-in"), device: nil)
        #expect(weigh.kind == "count" && weigh.perPeriod == 2 && weigh.period == "week")
    }

    // MARK: Validation

    @Test func validates() {
        func errors(_ change: (inout CheckinDraft) -> Void) -> DraftErrors { S.validateDraft(Self.changed(Self.filled, change)) }
        #expect(errors { _ in }.isEmpty && S.errorOrder == ["name", "trackers", "times", "days", "window"])
        #expect(errors { $0.name = "   " }["name"] == "Give it a name, like Evening.")
        let unnamed = Self.changed(Self.filled) { $0.name = "" }
        #expect(S.validateDraft(unnamed, nameHint: "Midday")["name"] == "Give it a name, like Midday.")
        #expect(S.validateDraft(unnamed, nameHint: "")["name"] == "Give it a name.")
        #expect(S.validateDraft(Self.filled, asked: 0)["trackers"] == "Pick at least one tracker to ask about.")
        #expect(errors { $0.days = [] }["days"] == "Pick at least one day.")
        #expect(errors { ($0.kind, $0.days) = ("count", []) }.isEmpty)
        for same in [["20:30", "20:30"], ["7:00", "07:00"]] {
            #expect(errors { $0.times = same }["times"] == "Two of the times are the same. Change one or take it out.")
        }
        #expect(errors { $0.times = ["07:00", "20:30"] }.isEmpty)
        func window(_ from: String, _ to: String) -> String? {
            errors { ($0.kind, $0.window) = ("random", CheckinWindow(from: from, to: to)) }["window"]
        }
        #expect(window("10:00", "10:00") == "The window needs to end at a different time.")
        #expect(window("", "10:00") == "Give the window a start and an end." && window("22:00", "02:00") == nil)
        #expect(S.windowCrossesMidnight(CheckinWindow(from: "22:00", to: "02:00")))
        #expect(!S.windowCrossesMidnight(CheckinWindow(from: "10:00", to: "20:00")) && !S.windowCrossesMidnight(nil))
    }

    @Test func sixtyFourTrackersAtMost() {
        let uris = (0 ..< 66).map { "at://did:plc:a/to.atpota.tracker.number/t\($0)" }
        let d = Self.changed(Self.filled) { $0.trackers = uris }
        #expect(S.validateDraft(d, asked: 64)["trackers"] == "A check-in can ask up to 64 trackers. Take 2 out.")
        #expect(S.validateDraft(d, asked: 63, missing: 3)["trackers"]
            == "A check-in can ask up to 64 trackers, counting 3 deleted ones it still lists. Take 2 out.")
        #expect(S.validateDraft(d, asked: 65, missing: 1)["trackers"]
            == "A check-in can ask up to 64 trackers, counting 1 deleted one it still lists. Take 2 out.")
        #expect(S.validateDraft(Self.changed(d) { $0.trackers.removeLast(2) }, asked: 64)["trackers"] == nil)
        #expect(S.savedTrackerUris([uris[0], uris[0], "nope", uris[1]]) == [uris[0], uris[1]])
    }

    // MARK: Questions

    @Test func onlyEditedQuestionsAreWritten() throws {
        let p = try Preview()
        let by = p.byUri
        let d = S.draftFrom(try p.checkin("evening"), device: p.device["evening"])
        let run = try p.tracker("Run")
        func asking(_ uri: String, _ prompt: String) -> CheckinDraft { Self.changed(d) { $0.prompts = [uri: prompt] } }
        let edited = asking(run.uri, "  How far today?  ")
        #expect(S.isDirty(edited, initial: d, by) && !S.isDirty(d, initial: d, by) && !S.isDirty(nil, initial: d, by))
        let changes = S.promptChanges(edited, by)
        #expect(changes.map(\.tracker) == [run] && changes.map(\.prompt) == ["How far today?"] && S.promptChanges(d, by).isEmpty)
        #expect(!S.isDirty(asking(run.uri, "How far did you run? "), initial: d, by))
        let notIn = asking(try p.tracker("Meditate").uri, "Sat today?")
        #expect(S.promptChanges(notIn, by).isEmpty && !S.isDirty(notIn, initial: d, by))
        // Another device changed Stretch's question while this one renames.
        var stretch = try p.tracker("Stretch")
        stretch.value["prompt"] = "Stretched?"
        var remote = by
        remote[stretch.uri] = stretch
        #expect(S.promptChanges(Self.changed(d) { $0.name = "Night" }, remote).isEmpty)
    }

    // MARK: Trackers

    @Test func whatTheFormOffers() throws {
        let p = try Preview()
        let rows = S.trackerChoices(p.trackers + [Self.archived, Self.spaceTracker], included: [try p.tracker("Run").uri], health: [:])
        let last = try #require(rows.last)
        #expect(last.name == "Aardvark" && last.blocked == .space && !rows.contains { $0.name == "Old" })
        #expect(last.why == "In a space, so it can’t be added: anyone can look up a check-in")
        let names = rows.filter { $0.blocked == nil }.map(\.name)
        #expect(names == names.sorted { jsLocaleCompareBase($0, $1) < 0 } && names.count == p.trackers.count)
        #expect(rows.first { $0.name == "Run" }?.included == true && rows.first { $0.name == "Run" }?.color == .brick)
        #expect(rows.first { $0.name == "Weight" }?.color == .grey)
        let old = S.trackerChoices([Self.archived], included: [Self.archived.uri], health: [:])
        #expect(old.count == 1 && old[0].archived && old[0].included && old[0].why == "Archived, so it isn’t asked")
        #expect(jsLocaleCompareBase("água", "Agua") == 0 && jsLocaleCompareBase("a", "B") == -1 && jsLocaleCompareBase("Run 9", "Run 10") == 1)
    }

    @Test func aConnectedTrackerIsNeverAsked() throws {
        let p = try Preview()
        let run = Self.connected(try p.tracker("Run"))
        var by = p.byUri
        by[run.uri] = run
        let all = p.trackers.map { $0.uri == run.uri ? run : $0 }
        #expect(!S.canAsk(run, device: nil))
        let off = try #require(S.trackerChoices(all, included: [], health: [:]).first { $0.uri == run.uri })
        #expect(off.blocked == .connected && off.connected)
        #expect(off.why == "Logs itself from your Bluesky posts, so a check-in doesn’t ask it")
        #expect(try #require(S.trackerChoices(all, included: [run.uri], health: [:]).first { $0.uri == run.uri }).blocked == nil)
        #expect(S.toggleIn([], uri: run.uri, on: true, by, health: [:]).isEmpty && S.toggleIn([run.uri], uri: run.uri, on: false, by, health: [:]).isEmpty)
        let evening = try p.checkin("evening")
        let trackers = try #require(evening.trackers)
        #expect(S.trackerCounts(trackers, by, health: [:]) == (5, 0) && S.trackerCounts([run.uri, "at://gone/x/y"], by, health: [:]) == (0, 1))
        #expect(S.checkinRow(evening, device: B.times("20:30"), byUri: by, health: [:]).subtitle == "Every day at 20:30 · 5 trackers")
        let row = try #require(S.orderRows(trackers, by, health: [:]).first { $0.uri == run.uri })
        #expect(!row.asked && row.connected)
        let only = Self.changed(S.draftFrom(evening, device: nil)) { $0.trackers = [run.uri] }
        #expect(S.validateDraft(only, asked: S.trackerCounts(only.trackers, by, health: [:]).asked)["trackers"] == "Pick at least one tracker to ask about.")
        var other = run
        other.value["connection"] = ["collection": "com.example.thing", "metric": "count"]
        #expect(S.notAskedWhy(other, device: nil) == "Logs itself from another app, so a check-in doesn’t ask it")
    }

    @Test func inOutAndOrder() throws {
        let by = [Self.spaceTracker.uri: Self.spaceTracker]
        #expect(S.toggleIn(["a", "b"], uri: "c", on: true, by, health: [:]) == ["a", "b", "c"])
        #expect(S.toggleIn(["a", "b", "c"], uri: "b", on: false, by, health: [:]) == ["a", "c"])
        #expect(S.toggleIn(["a"], uri: Self.spaceTracker.uri, on: true, by, health: [:]) == ["a"])
        #expect(S.toggleIn(["a", "b"], uri: "a", on: true, by, health: [:]) == ["b", "a"])
        let up = try #require(S.moveIn(["a", "b", "c"], uri: "b", delta: -1))
        #expect(up.list == ["b", "a", "c"] && up.index == 0 && up.total == 3)
        let down = try #require(S.moveIn(["a", "b", "c"], uri: "b", delta: 1))
        #expect(down.list == ["a", "c", "b"] && down.index == 2 && down.total == 3)
        #expect(S.moveIn(["a", "b", "c"], uri: "a", delta: -1) == nil && S.moveIn(["a", "b", "c"], uri: "c", delta: 1) == nil)
        let past = try #require(S.moveIn(["a", "gone", "b"], uri: "b", delta: -1) { $0 != "gone" })
        #expect(past.list == ["b", "gone", "a"] && past.index == 0 && past.total == 2)
        #expect(S.moveIn(["a"], uri: "x", delta: 1) == nil)
        #expect(S.movedWords("Run", delta: -1, index: 1, total: 6) == "Run moved up, 2 of 6.")
        #expect(S.movedWords("Run", delta: 1, index: 5, total: 6) == "Run moved down, 6 of 6.")
        let p = try Preview()
        let evening = try #require(try p.checkin("evening").trackers)
        #expect(S.orderRows(evening + ["at://gone/x/y"], p.byUri, health: [:]).map(\.name)
            == ["Water", "Stretch", "Mood", "Run", "Strength", "Garden log"])
    }

    // MARK: Copy

    @Test func copy() {
        for line in S.setupKinds.flatMap({ [$0.title, $0.description] }) {
            #expect(!line.contains("—") && !line.contains("!") && line.first?.isUppercase == true, "\(line)")
            #expect(!line.split(separator: " ").dropFirst().contains { $0.first?.isUppercase == true }, "\(line)")
        }
        let line = S.privacyLine
        #expect(line.filter { ".?".contains($0) }.count == 1)
        for part in ["look up", "said no to", "on this device"] { #expect(line.contains(part)) }
        for word in ["—", "!", "private", "encrypt", "remind", "public", "off your profile"] {
            #expect(line.range(of: word, options: .caseInsensitive) == nil, "\(word)")
        }
    }
}
