// Home's model: `src/utils/homeModel.js`
// (docs/ios/port/05-utils-trackers.md §2.10, vectors §5.8;
// scripts/check-home.mjs, every group it has for this file, and
// check-library.mjs' "the row, the tile and the one tap"). Let it go's own
// rows are `HomeLetGoTests`', the ledger's cells and `paceFor` `Kept`'s, a
// challenge's pace line the challenge page's.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct HomeModelTests {
    typealias H = HomeModel
    typealias B = HomeBench
    static let cal = HomeBench.cal
    static func at(_ text: String) -> Date { HomeBench.at(text) }

    // MARK: Words

    @Test func greetingByLocalTime() {
        for (time, words) in [("07:30", "Good morning"), ("11:59", "Good morning"), ("12:00", "Good afternoon"), ("17:59", "Good afternoon"),
                              ("18:00", "Good evening"), ("23:30", "Good evening")] {
            #expect(H.greetingFor(Self.at("2026-10-18T\(time)"), cal: Self.cal) == words)
        }
        #expect(H.partOfDay(Self.at("2026-10-18T00:10"), cal: Self.cal) == "morning")
        #expect(H.dateLine(Self.at("2026-10-18T20:20"), cal: Self.cal, locale: B.gb) == "Sunday 18 October")
    }

    @Test func timeWords() {
        #expect([0, 40, 60, 80, 120, 200].map { H.timeWords($0 as Int) }
            == ["Under a minute", "Under a minute", "About a minute", "About a minute", "About 2 minutes", "About 3 minutes"])
    }

    @Test func streakWords() {
        #expect(H.streakText(StreakResult(length: 23, unit: .day)) == "23-day streak")
        #expect(H.streakText(StreakResult(length: 6, unit: .week)) == "6-week streak")
        #expect(H.streakText(StreakResult(length: 0, unit: .day)) == "" && H.streakText(nil) == "")
    }

    @Test func listWordsAndOrdinals() {
        #expect(H.listWords(["Water"]) == "Water" && H.listWords(["Water", "Run"]) == "Water and Run")
        #expect(H.listWords(["Water", "Run", "Mood"]) == "Water, Run and Mood" && H.listWords([]) == "")
        #expect([1, 2, 3, 4, 11, 12, 13, 21, 22].map(H.ordinal) == ["1st", "2nd", "3rd", "4th", "11th", "12th", "13th", "21st", "22nd"])
    }

    /// The window cut in equal parts.
    @Test func randomStretch() {
        func stretch(_ from: String?, _ to: String?, _ count: Int, _ k: Int) -> String {
            let s = H.randomStretch(from.map { CheckinWindow(from: $0, to: to) }, count: count, k: k)
            return "\(s.from)-\(s.to)"
        }
        #expect(stretch("10:00", "20:00", 3, 1) == "10:00-13:20" && stretch("10:00", "20:00", 3, 3) == "16:40-20:00")
        #expect(stretch(nil, nil, 2, 2) == "15:00-20:00" && stretch("22:00", "02:00", 2, 2) == "00:00-02:00")
    }

    @Test func visibilityAndSpaces() {
        func said(_ rows: (String, Bool)...) -> String { H.visibilitySentence(rows.map { (name: $0.0, offProfile: $0.1) }) }
        #expect(said(("Mood", true), ("Run", false)) == "Mood is off your profile. The rest is public.")
        #expect(said(("Mood", true), ("Sleep", true), ("Run", false)) == "Mood and Sleep are off your profile. The rest is public.")
        #expect(said(("Run", false)) == "All of these are public." && said(("Mood", true)) == "Mood is off your profile.")
        #expect(said(("Mood", true), ("Sleep", true)) == "All of these are off your profile." && said() == "")
        #expect(H.spaceSentence(["Resting pulse"]) == "Resting pulse is in a private space.")
        #expect(H.spaceSentence(["Resting pulse", "Crew km"]) == "Resting pulse and Crew km are in private spaces.")
        #expect(H.spaceSentence(["a", "b", "c", "d"]) == "4 of these are in private spaces." && H.spaceSentence([]) == "")
    }

    // MARK: The rail's challenge

    static func challenge(_ json: String) throws -> ChallengeValue { try ChallengeValue(raw: #require(TrackerJSON.decode(Data(json.utf8)).objectValue)) }
    static func ranked(_ v: ChallengeValue, _ rows: [(you: Bool, current: Double)]) -> [RankedRow] {
        Groups.rankRows(rows.enumerated().map { RankedRow(id: "\($0.offset)", current: $0.element.current, you: $0.element.you) }, v)
    }
    static func rankLine(_ v: ChallengeValue, _ unit: String, days: Bool = false, _ rows: (you: Bool, current: Double)...) -> String {
        let amount = Groups.fmtFor(v, kind: "reach", locale: B.en, viewer: B.metric)
        return H.rankLine(ranked(v, rows), v, fmt: { days ? H.daysFmt($0) : amount($0) }, unit: unit, locale: B.en, viewer: B.metric)
    }

    @Test func rankLineNamesRanksNotPeople() throws {
        let km = try Self.challenge(#"{"substrate":"number","template":{"unit":"km","scale":1},"goal":{"type":"reach","aggregation":"sum","targetValue":1000}}"#)
        #expect(Self.rankLine(km, "km", (false, 52), (true, 47.6), (false, 58.3)) == "4.4 km to 2nd.")
        #expect(Self.rankLine(km, "km", (false, 52), (true, 60)) == "8.0 km ahead of 2nd.")
        // Alone on the board, and not on it.
        #expect(Self.rankLine(km, "km", (true, 5)) == "" && Self.rankLine(km, "km", (false, 5)) == "")
        // Two tied above share 1st; level with the only other; a tie leads the 3rd.
        #expect(Self.rankLine(km, "km", (false, 10), (false, 10), (true, 7)) == "3.0 km to 1st.")
        #expect(Self.rankLine(km, "km", (true, 10), (false, 10)) == "Level with 1st.")
        #expect(Self.rankLine(km, "km", (true, 10), (false, 10), (false, 4)) == "6.0 km ahead of 3rd.")
        #expect(Self.rankLine(km, "km", (false, 50), (true, 50), (false, 40)) == "10.0 km ahead of 3rd.")
        // Counted in days, never the template's unit.
        let streak = try Self.challenge(#"{"substrate":"number","template":{"unit":"km","scale":1},"goal":{"type":"streak"}}"#)
        #expect(Self.rankLine(streak, "", days: true, (false, 7), (true, 5)) == "2 days to 1st.")
        #expect(Self.rankLine(streak, "", days: true, (false, 6), (true, 5)) == "1 day to 1st.")
        // The least first: a limit, and a reach that goes down.
        let coffee = try Self.challenge(#"{"substrate":"number","template":{"unit":"coffees"},"goal":{"type":"limit","targetValue":2,"cadence":{"frequency":"daily"}}}"#)
        #expect(Self.rankLine(coffee, "coffees", (true, 5), (false, 3)) == "2 coffees to 1st.")
        #expect(Self.rankLine(coffee, "coffees", (true, 3), (false, 5)) == "2 coffees ahead of 2nd.")
        let weight = try Self.challenge(#"{"substrate":"number","template":{"unit":"kg","scale":1},"goal":{"type":"reach","direction":"decrease","targetValue":700}}"#)
        #expect(Self.rankLine(weight, "kg", (false, 80.2), (true, 78.5)) == "1.7 kg ahead of 2nd.")
        #expect(Self.rankLine(weight, "kg", (true, 81), (false, 78.5)) == "2.5 kg to 1st.")
        // Time is a duration with no unit after it.
        let time = try Self.challenge(#"{"substrate":"time","goal":{"type":"reach","aggregation":"sum","targetValue":36000}}"#)
        #expect(Self.rankLine(time, "h", (false, 5400), (true, 3000)) == "40m to 1st.")
        #expect(Self.rankLine(time, "", (false, 3600), (true, 1800)) == "30m to 1st.")
    }

    @Test func daysAreWhole() {
        #expect([0, 1, 1.4, 2.5, 5, 3, nil, -1].map { H.daysFmt($0) } == ["0 days", "1 day", "1 day", "3 days", "5 days", "3 days", "0 days", "-1 days"])
    }

    static func participation(_ uri: String, _ createdAt: String) -> ParticipantRef {
        ParticipantRef(uri: "at://me/\(uri)", rkey: uri, collection: "app.ethogram.challengeParticipant",
                       value: ["challenge": .string(uri), "createdAt": .string(createdAt)])
    }
    static func challengeRef(_ uri: String, _ start: String, _ end: String?) -> ChallengeRef {
        var value: JSONObject = ["startDate": .string(start)]
        value["endDate"] = end.map(JSONValue.string)
        return ChallengeRef(uri: uri, rkey: uri, collection: "app.ethogram.challenge", value: value)
    }

    /// Active, ending soonest, joined first.
    @Test func pickingAChallenge() {
        let now = Self.at("2026-10-18T20:20")
        let list = [Self.challengeRef("a", "2026-10-01", "2026-10-31"), Self.challengeRef("b", "2026-10-01", "2026-10-25"),
                    Self.challengeRef("d", "2026-09-01", "2026-09-30"), Self.challengeRef("open", "2026-10-01", nil),
                    Self.challengeRef("twin", "2026-10-01", "2026-10-25")]
        func pick(_ parts: (String, String)...) -> String? {
            H.pickChallenge(parts.map { Self.participation($0.0, $0.1) }, cal: Self.cal, challengeOf: { uri in list.first { $0.uri == uri } },
                            lifecycleOf: { Groups.phaseOf($0, now: now, cal: Self.cal) })?.challenge.uri
        }
        #expect(pick(("a", "1"), ("b", "2"), ("d", "0")) == "b")
        #expect(pick(("d", "0")) == nil && pick() == nil && pick(("gone", "1")) == nil)
        // No end ends last; at the same end the one joined first.
        #expect(pick(("open", "0"), ("a", "1")) == "a" && pick(("open", "0")) == "open")
        #expect(pick(("b", "2"), ("twin", "1")) == "twin" && pick(("b", "1"), ("twin", "2")) == "b")
    }

    /// A challenge ending at local noon still runs that evening, by its days.
    @Test func aChallengesLastDayRunsAllDay() throws {
        let eve = Self.cal.make(2026, 11, 17, 20, 30)
        let start = Groups.dayIso("2026-12-01")
        let last = try Self.challengeRef("a", #require(start), Groups.dayIso("2026-12-17"))
        let whole = try Self.challengeRef("b", #require(start), Groups.dayIso("2026-12-31"))
        #expect(Groups.phaseOf(last.challenge, now: eve, cal: Self.cal) == .active)
        #expect(try Double(JSEpoch.ms(eve)) > #require(JSDate.parseMs(last.challenge.endDate, cal: Self.cal)), "though the instant it stores has gone by")
        func pick(_ phase: @escaping (ChallengeValue) -> Groups.Phase) -> String? {
            H.pickChallenge([Self.participation("a", "1"), Self.participation("b", "2")], cal: Self.cal, challengeOf: { $0 == "a" ? last : whole },
                            lifecycleOf: phase)?.challenge.uri
        }
        #expect(pick { Groups.phaseOf($0, now: eve, cal: Self.cal) } == "a")
        #expect(pick { $0 == last.challenge ? .ended : .active } == "b", "read as ended, the other would be picked")
    }

    /// The rail's card, by its days: what is left on the last evening, and the
    /// target named in its sport's nouns, where an instant read says nothing
    /// (11 §3.8).
    @Test func theChallengeCardsPace() throws {
        let eve = Self.cal.make(2026, 11, 17, 20, 30), noon = Self.cal.make(2026, 11, 17, 12)
        let start = try #require(Groups.dayIso("2026-12-01"))
        let sport = try #require(Workout.sports.first { $0.id == .run })
        func runs(to end: String) throws -> ChallengeValue {
            ChallengeValue(raw: [
                "name": "December runs", "substrate": "dataset", "goal": ["type": "reach", "basis": "count", "targetValue": 20],
                "template": ["name": "Running", "inputMethod": "form", "entryMode": "workout", "sport": "run",
                             "fields": .array(Workout.workoutColumns(sport).map(JSONValue.object))],
                "startDate": .string(start), "endDate": .string(try #require(Groups.dayIso(end))),
            ])
        }
        let last = try runs(to: "2026-12-17"), whole = try runs(to: "2026-12-31")
        func pace(_ v: ChallengeValue, _ current: Double, _ lifecycle: ChallengeLifecycle, _ now: Date, withTarget: Bool = true) -> String {
            ChallengeReadings.paceLine(v, status: GoalStatus(type: "reach", met: current >= 20, current: current, target: 20, direction: "increase"),
                                       lifecycle: lifecycle, now: now, withTarget: withTarget, cal: Self.cal, locale: B.en, viewer: B.metric)
        }
        let byDays = ChallengeLifecycle(Groups.phaseOf(last, now: eve, cal: Self.cal))
        #expect(pace(last, 15, byDays, eve) == "Behind the pace, 5 runs today reaches 20 runs.")
        #expect(pace(last, 15, .ended, eve) == "", "read as ended, it would have said nothing")
        let phase = ChallengeLifecycle(Groups.phaseOf(whole, now: noon, cal: Self.cal))
        #expect(pace(whole, 5, phase, noon) == "Behind the pace, 1 run a day reaches 20 runs.")
        #expect(pace(whole, 5, phase, noon, withTarget: false) == "Behind the pace, 1 run a day gets you there.")
        #expect(pace(whole, 12, phase, noon) == "On pace, 21 runs at this rate." && pace(whole, 20, phase, noon) == "")
    }

    // MARK: Friends today

    static let evening = HomeBench.at("2026-10-18T20:20")
    static func iso(_ text: String) -> String { ISOTime.string(at(text)) }
    static func item(_ did: String, _ name: String, _ createdAt: String, method: String = "toggle", value: Double? = nil, scale: Int = 0,
                     unit: String = "", tracker: String? = nil, substrate: String = "number") -> FeedItem {
        FeedItem(id: "\(did)\(name)\(createdAt)", trackerUri: tracker, actorDid: did, actorName: did.uppercased(), substrate: substrate,
                 inputMethod: method, name: name, unit: unit, scale: scale, createdAt: iso(createdAt), value: value)
    }
    static func friends(_ items: [FeedItem], _ did: String? = "me", _ viewer: UnitsViewer = HomeBench.metric) -> [FriendToday] {
        H.friendsToday(items, now: evening, myDid: did, cal: cal, locale: HomeBench.en, viewer: viewer)
    }

    /// Today only, each tracker once, latest first, never you.
    @Test func friendsToday() {
        let out = Self.friends([
            Self.item("mira", "Run", "2026-10-18T19:50", method: "value", value: 84, scale: 1, unit: "km", tracker: "r"),
            Self.item("mira", "Water", "2026-10-18T20:12", method: "counter", value: 8, tracker: "w"),
            Self.item("mira", "Water", "2026-10-18T20:05", method: "counter", value: 7, tracker: "w"),
            Self.item("sam", "Reading", "2026-10-18T19:15", value: 4200, tracker: "b", substrate: "time"),
            Self.item("jonas", "Run", "2026-10-17T07:40", method: "value", value: 120, scale: 1, unit: "km"),
            Self.item("me", "Run", "2026-10-18T19:00"),
        ])
        #expect(out.map(\.did) == ["mira", "sam"] && out.map(\.name) == ["MIRA", "SAM"])
        #expect(out[0].what == "Run 8.4 km, Water" && out[0].time == "20:12" && out[0].count == 3)
        #expect(out[1].what == "Reading 1h 10m")
        #expect(H.friendsCountText(3) == "3 people checked in today" && H.friendsCountText(1) == "1 person checked in today")
        #expect(Self.friends([]).isEmpty)
    }

    /// An automatic figure is stamped with its day's noon in UTC, as the
    /// AppView writes a stamp: no time anything was logged.
    @Test func anAutomaticFigureHasNoTime() throws {
        func item(_ name: String, _ createdAt: String, startedAt: String? = nil) -> FeedItem {
            FeedItem(id: name, trackerUri: name, actorDid: "mira", actorName: "Mira", substrate: "number", inputMethod: "counter", name: name,
                     date: "2026-10-18", createdAt: createdAt, startedAt: startedAt, value: 3)
        }
        let songs = item("Songs", "2026-10-18T12:00:00+00:00")
        #expect(Self.friends([songs]).map(\.time) == [""])
        #expect(Self.friends([songs, item("Water", "2026-10-18T06:05:00.000Z")]).map(\.time) == ["07:05"], "the latest that has a time")
        #expect(Self.friends([item("Run", "2026-10-18T12:00:00.000Z", startedAt: "2026-10-18T12:00:00.000Z")]).map(\.time) == ["13:00"])
        // A day of its own, wherever it is read.
        let east = JSCalendar(timeZone: try #require(TimeZone(identifier: "Pacific/Auckland")))
        let there = H.friendsToday([songs], now: try #require(JSDate.parse("2026-10-18T07:00:00Z", cal: east)), cal: east,
                                   locale: HomeBench.en, viewer: HomeBench.metric)
        #expect(there.map(\.what) == ["Songs"])
    }

    /// One the index gave is when it was counted, in its words and its place.
    @Test func anAutomaticFigureIsWhenItWasCounted() {
        func item(_ person: String, _ name: String, _ createdAt: String, heard: String? = nil, date: String = "2026-10-18") -> FeedItem {
            FeedItem(id: person + name, trackerUri: person + name, actorDid: person, actorName: person, substrate: "number",
                     inputMethod: "counter", name: name, date: date, createdAt: createdAt, indexedAt: heard, value: 3)
        }
        let noon = "2026-10-18T12:00:00+00:00"
        let people = Self.friends([
            item("ann", "Posts", noon), item("jo", "Water", "2026-10-18T06:05:00.000Z"),
            item("mira", "Water", "2026-10-18T14:00:00.000Z"), item("mira", "Songs", noon, heard: "2026-10-18T15:57:00.000Z"),
            item("sam", "Songs", noon, heard: "2026-10-18T12:29:00.000Z"),
            // Yesterday's, counted to its end this morning.
            item("kit", "Songs", "2026-10-17T12:00:00+00:00", heard: "2026-10-18T07:00:00.000Z", date: "2026-10-17"),
        ])
        #expect(people.map { "\($0.name) \($0.what) \($0.time)" } == ["mira Water, Songs 16:57", "sam Songs 13:29", "jo Water 07:05", "ann Posts "])
    }

    /// One of what a friend's source counts is singular, as its card says it.
    @Test func aFriendsOnePost() {
        func what(_ value: Double) -> String? {
            var posts = FeedItem(id: "p", trackerUri: "p", actorDid: "mira", actorName: "Mira", substrate: "number",
                                 inputMethod: "value", name: "Posts", unit: "posts", createdAt: "2026-10-18T18:00", value: value)
            posts.connection = ["collection": "app.bsky.feed.post"]
            return Self.friends([posts]).first?.what
        }
        #expect(what(1) == "Posts 1 post" && what(2) == "Posts 2 posts")
    }

    /// Someone else's measured run in your units, their pin as its counterpart.
    @Test func aFriendsMeasuredRun() {
        let mira = "did:plc:mirafriend"
        func what(_ pin: String? = nil, _ viewer: UnitsViewer, free: Bool = false) -> String? {
            let run = FeedItem(id: "r", trackerUri: "at://\(mira)/app.ethogram.number/run", actorDid: mira, actorName: "Mira",
                               substrate: "number", inputMethod: "value", name: "Run", unit: free ? "km" : "m", scale: free ? 1 : 3,
                               dimension: free ? nil : "distance", unitOverride: pin, createdAt: "2026-10-18T18:00", value: free ? 84 : 8_400_000)
            return Self.friends([run], B.did, viewer).first?.what
        }
        #expect(what(nil, B.metric) == "Run 8.40 km" && what("yd", B.metric) == "Run 8,400 m" && what("mi", B.metric) == "Run 8.40 km")
        #expect(what(nil, B.metric, free: true) == "Run 8.4 km" && what(nil, B.imperial, free: true) == "Run 8.4 km")
        #expect(what(nil, B.imperial) == "Run 5.22 mi" && what("yd", B.imperial) == "Run 9,186 yd")
        // Their own pin, read by them.
        #expect(what("yd", UnitsViewer(system: .metric, did: mira)) == "Run 9,186 yd")
    }

    /// Its public distance; one off their profile is the name only.
    @Test func aFriendsWorkout() {
        let columns = Workout.workoutColumns(Workout.sportEntry("swim"))
        func what(_ viewer: UnitsViewer, _ visibility: String? = nil) -> String? {
            let schema = columns.map { f in
                visibility != nil && f["key"] == "distance" ? f.merging(["visibility": .string(visibility!)]) { $1 } : f
            }
            let swim = FeedItem(id: "s", uri: "at://did:plc:mira/app.ethogram.entry/3kswim1", trackerUri: "at://did:plc:mira/app.ethogram.dataset/swim",
                                actorDid: "did:plc:mira", actorName: "Mira", substrate: "dataset", inputMethod: "form", name: "Pool swims",
                                fieldSchema: schema.map(FieldDef.init(raw:)), entryMode: "workout", sport: "swim", createdAt: "2026-10-18T08:00:00",
                                fields: [FieldValue(raw: ["key": "distance", "value": 1_500_000]), FieldValue(raw: ["key": "moving", "value": 1680])])
            return Self.friends([swim], B.did, viewer).first?.what
        }
        #expect(what(B.metric) == "Pool swims 1,500 m" && what(B.imperial) == "Pool swims 1,640 yd")
        #expect(what(B.metric, "unlisted") == "Pool swims")
    }

    /// Never a quiet day the AppView can't see.
    @Test func friendsQuietWords() {
        func quiet(configured: Bool = true, following: Int = 3, loading: Bool = false, people: Int = 0, online: Bool = true, live: Bool = false,
                   failed: Bool = false) -> String? {
            H.friendsQuiet(configured: configured, following: following, loading: loading, people: people, online: online, live: live, failed: failed)
        }
        let coming = "Friends’ check-ins are coming online.", offline = "Friends’ check-ins load when you’re online."
        #expect(quiet(configured: false) == coming && quiet() == coming)
        #expect(quiet(following: 0) == "Follow people to see their check-ins here.")
        #expect(quiet(online: false) == offline && quiet(loading: true) == nil)
        #expect(quiet(live: true) == "No one you follow has checked in today.")
        // People already read stay shown.
        #expect([quiet(people: 1), quiet(people: 1, online: false), quiet(loading: true, people: 1), quiet(people: 1, failed: true)] == ["", "", "", ""])
        #expect(H.friendsFailed == "Friends’ check-ins didn’t load just now.")
        #expect(quiet(failed: true) == H.friendsFailed && quiet(live: true, failed: true) == H.friendsFailed)
        #expect(quiet(online: false, failed: true) == offline && quiet(loading: true, failed: true) == nil)
        #expect(quiet(configured: false, people: 1) == coming && quiet(following: 0, people: 1) == "Follow people to see their check-ins here.")
    }

    // MARK: Sunday 20:20, the evening asks at 20:30

    @Test func theEveningsHero() throws {
        let c = try HomeBench().checkins()
        let h = try #require(c.hero)
        #expect(h.name == "Evening check-in" && h.state == .due && h.remaining == 6 && h.startable)
        #expect(h.line == "About 2 minutes" && h.lineDesktop == "About 2 minutes. It asks at 20:30, or start now." && h.streak == "23-day streak")
        #expect(h.queue.map(\.name) == ["Water", "Stretch", "Mood", "Run", "Strength", "Garden log"])
        #expect(h.queue.map(\.color) == [.slate, .moss, .plum, .brick, .kraft, .mustard])
        #expect(h.id == "evening" && h.soon && h.subtitle == "At 20:30 · 6 to go")
        #expect(c.others.isEmpty && c.catchUps.isEmpty && c.lastNight == nil && c.pendingWord == "tonight" && c.hasCheckins && !c.allPaused)
    }

    @Test func soFarTodayLeavesOutWhatTonightAsks() throws {
        let b = try HomeBench(), rows = b.soFar(b.checkins().pending)
        #expect(rows.map { "\($0.name): \($0.value)" } == ["Meditate: Done · 07:12", "Weight: 71.4 kg · 07:05", "Reading: 1h 06m"])
        // check-home: each row leads with its tracker's emoji (D-37): Reading's
        // own, the other two the one their name stands in as (🧘, ⚖️, 📖).
        #expect(rows.map(\.emoji) == ["\u{1F9D8}", "\u{2696}\u{FE0F}", "\u{1F4D6}"])
        #expect(b.newWeek().isEmpty)
    }

    /// Apple Health's figure for a day is dated by its noon, no time of day.
    @Test func whatHealthFilledInSoFarHasNoTime() throws {
        let b = try HomeBench(), weight = try b.t("Weight").uri
        let filled = b.change { b in
            b.entriesByTracker[weight] = b.entriesByTracker[weight]?.map { e in
                var e = e
                e.value["auto"] = .bool(true)
                e.value["createdAt"] = .string("\(e.value["date"]?.stringValue ?? "")T12:00:00.000Z")
                return e
            }
        }
        #expect(filled.soFar().first { $0.name == "Weight" }?.value == "71.4 kg")
        #expect(b.soFar().first { $0.name == "Weight" }?.value == "71.4 kg · 07:05")
    }

    /// So is one that counts another app's records, at any hour of the day.
    @Test func whatAnotherAppFilledInSoFarHasNoTime() throws {
        let b = try HomeBench(at: "2026-10-18T09:00"), weight = try b.t("Weight").uri
        let connected = b.change { b in
            for i in b.trackers.indices where b.trackers[i].uri == weight {
                b.trackers[i].value.merge(["inputMethod": "counter", "unit": "songs", "scale": 0,
                                           "connection": ["collection": "fm.teal.alpha.feed.play", "metric": "count"]]) { $1 }
            }
            b.entriesByTracker[weight] = b.entriesByTracker[weight]?.map { e in
                var e = e
                e.value.merge(["value": 3, "auto": .bool(true),
                               "createdAt": .string("\(e.value["date"]?.stringValue ?? "")T12:00:00.000Z")]) { $1 }
                return e
            }
        }
        #expect(connected.soFar().first { $0.name == "Weight" }?.value == "3 songs")
    }

    /// A day it filled in and then changed by hand is no longer automatic, and
    /// its stamp is still its noon: no time. Logged again, it has one.
    @Test func whatWasFilledInAndThenChangedByHandHasNoTime() throws {
        let b = try HomeBench(), weight = try b.t("Weight").uri
        func value(_ patch: JSONObject) -> String? {
            b.change { b in
                b.entriesByTracker[weight] = b.entriesByTracker[weight]?.map { e in
                    var e = e
                    e.value["createdAt"] = .string("\(e.value["date"]?.stringValue ?? "")T12:00:00.000Z")
                    e.value.merge(patch) { $1 }
                    return e
                }
            }.soFar().first { $0.name == "Weight" }?.value
        }
        #expect(value([:]) == "71.4 kg" && value(["createdAt": "2026-10-18T08:15:00.000Z"]) == "71.4 kg · 09:15")
        #expect(value(["createdAt": "2026-10-18T12:00:00+00:00"]) == "71.4 kg", "in any form of ISO")
        // Another day's noon is a moment like any other.
        #expect(value(["createdAt": "2026-10-17T12:00:00.000Z"]) == "71.4 kg · 13:00")
        #expect(value(["updatedAt": "2026-10-18T18:02:00.000Z"]) == "71.4 kg · 19:02")
    }

    /// A reading Apple Health took, and a day's line, say when: they came by
    /// themselves, with no start of a session.
    @Test func aReadingHealthTookKeepsItsTime() throws {
        let blood = TrackerRef(uri: "at://\(B.did)/app.ethogram.dataset/blood", rkey: "blood", collection: "app.ethogram.dataset",
                               value: ["name": "Blood pressure", "inputMethod": "form", "fields": [["key": "systolic", "type": "number"]]])
        func reading(_ n: Int, _ at: String?) -> EntryRef {
            var fields: JSONObject = ["fields": [["key": "systolic", "value": 118]]]
            fields["createdAt"] = at.map(JSONValue.string)
            let value = HealthDerivation.record(AutoEntryDiff.Derived(rkey: "r\(n)", date: "2026-10-18", fields: fields), of: blood)
            return EntryRef(uri: "at://\(B.did)/app.ethogram.entry/r\(n)", rkey: "r\(n)", collection: "app.ethogram.entry", value: value)
        }
        func said(_ entries: [EntryRef]) throws -> [String] { try Self.bench(blood, entries, at: "2026-10-18T20:20").soFar().map(\.value) }
        #expect(try said([reading(1, "2026-10-18T06:30:00.000Z"), reading(2, "2026-10-18T17:45:00.000Z")]) == ["Done · 18:45"])
        #expect(try said([reading(1, nil)]) == ["Done"])
    }

    /// Noon in UTC is another hour, or another day, elsewhere: the figure says
    /// no time in any of them.
    @Test(arguments: [("Pacific/Kiritimati", "2026-10-18T19:00:00Z", "2026-10-19"), ("Pacific/Auckland", "2026-10-18T19:00:00Z", "2026-10-19"),
                      ("America/Los_Angeles", "2026-10-18T19:00:00Z", "2026-10-18"), ("Pacific/Pago_Pago", "2026-10-18T09:00:00Z", "2026-10-17")])
    func aDayFilledInHasNoTimeInAnyZone(zone: String, now: String, day: String) throws {
        let cal = JSCalendar(timeZone: try #require(TimeZone(identifier: zone))), at = try #require(JSDate.parse(now, cal: cal))
        #expect(cal.dayKey(at) == day)
        let songs = PageBench.record("number", "songs", ["name": "Songs", "inputMethod": "counter", "unit": "songs"])
        func value(_ stamp: String) -> String? {
            let entry = EntryRef(uri: "at://\(B.did)/app.ethogram.entry/s", rkey: "s", collection: "app.ethogram.entry",
                                 value: ["date": .string(day), "value": 3, "auto": .bool(true), "createdAt": .string(stamp)])
            return H.soFarToday(trackers: [songs], entriesByTracker: [songs.uri: [entry]], now: at, cal: cal, locale: B.en, viewer: B.metric)
                .first?.value
        }
        #expect(value("\(day)T12:00:00.000Z") == "3 songs" && value("\(day)T12:00:00Z") == "3 songs")
        #expect(value(now) == "3 songs · \(CheckinModel(cal: cal).hhmm(at) ?? "")")
    }

    @Test func theLedgersGroupsAndFootnote() throws {
        let b = try HomeBench(), l = b.ledger(b.checkins())
        #expect(l.days.map(\.short) == ["Mon 12", "Tue 13", "Wed 14", "Thu 15", "Fri 16", "Sat 17", "Today"] && l.days.map(\.today) == [false, false, false, false, false, false, true])
        #expect(l.groups.map(\.title) == ["Evening check-in", "Morning check-in", "Not in a check-in"])
        #expect(l.groups.map { $0.rows.map(\.name) } == [["Water", "Stretch", "Mood", "Run", "Strength", "Garden log"], ["Meditate", "Weight"], ["Reading"]])
        #expect(l.footnote == "Mood is off your profile. The rest is public. Dashed days are still to come tonight.")
        #expect(try l.footnoteKind == .offProfile && l.row("Mood").offProfile && !l.row("Run").offProfile && !l.isEmpty)
    }

    @Test func thisWeeksFigures() throws {
        let b = try HomeBench(), l = b.ledger(b.checkins())
        let names = ["Water", "Stretch", "Mood", "Run", "Strength", "Garden log", "Meditate", "Weight", "Reading"]
        #expect(try names.map { try l.row($0).summary }
            == ["4 days at 8", "5-day streak", "Average 3.3", "14.1 of 20 km", "2 of 3", "2 notes", "13-day streak", "−0.4 kg", "4h 31m"])
    }

    /// Values, ticks, notes, and tonight's dashed.
    @Test func theLedgersCells() throws {
        let b = try HomeBench(), l = b.ledger(b.checkins())
        #expect(try l.cells("Water") == ["value:8", "value:7", "value:8", "value:6", "value:8", "value:8", "partial:5"])
        #expect(try l.cells("Stretch") == ["nothing", "done", "done", "done", "done", "done", "pending"])
        #expect(try l.cells("Run") == ["nothing", "nothing", "nothing", "value:8.0", "nothing", "value:6.1", "pending"])
        #expect(try l.cells("Garden log") == ["nothing", "note", "nothing", "note", "nothing", "nothing", "pending"])
        #expect(try l.cells("Meditate") == Array(repeating: "done", count: 7))
        #expect(try l.cells("Weight").last == "value:71.4")
        #expect(try l.cells("Reading") == ["value:40m", "nothing", "value:55m", "value:30m", "nothing", "value:1h 20m", "value:1h 06m"])
        // A recorded miss is an empty outline that says so.
        let stretch = try l.row("Stretch").cells
        #expect(stretch.first?.sr == "Not done" && stretch.last?.sr == "Still to come tonight" && l.pendingWords == "Still to come tonight")
    }

    // MARK: Monday 07:30, last night's evening finished with Garden log put off

    @Test func oneLeftFromLastNight() throws {
        let c = try HomeBench("evening:done", built: "2114", at: "2026-10-19T07:30").checkins()
        #expect(c.catchUps.count == 1)
        let cu = try #require(c.catchUps.first)
        #expect(cu.title == "One left from last night" && cu.text == "Garden log is open until noon, and will be dated Sunday.")
        #expect(cu.color == .mustard && cu.reason == .later && cu.checkinId == "evening" && cu.date == "2026-10-18" && cu.rkey?.isEmpty == false)
        let h = try #require(c.hero)
        #expect(h.name == "Morning check-in" && h.remaining == 2 && h.line == "Under a minute" && h.streak == "24-day streak")
        #expect(h.queue.map(\.name) == ["Meditate", "Weight"])
        // The evening, asking at 20:30, is not a row in the morning.
        #expect(c.others.isEmpty && c.pendingWord == "today")
    }

    @Test func aNewWeekAndLastNight() throws {
        let b = try HomeBench("evening:done", built: "2114", at: "2026-10-19T07:30"), c = b.checkins()
        #expect(b.newWeek().map { "\($0.name): \($0.value)" } == ["Run: 0 of 20 km · last week 20.0", "Strength: 0 of 3 · last week 3"])
        #expect(c.lastNight?.title == "Last night" && c.lastNight?.subtitle == "Evening check-in · 5 answered · 21:14")
        #expect(b.soFar(c.pending).isEmpty)
        // Monday is today, the rest of the week ahead and blank.
        let l = b.ledger(c)
        #expect(l.days[0].short == "Today" && l.groups[0].title == "Morning check-in")
        #expect(try l.row("Run").cells.dropFirst().map(\.kind) == Array(repeating: .future, count: 6))
        #expect(try l.row("Meditate").cells[0].kind == .pending)
        // Nothing yet and nothing to ask is blank, not the missed outline.
        #expect(try l.row("Reading").cells[0] == LedgerCellModel(kind: .future, sr: "Nothing yet"))
        #expect(try l.row("Run").summary == "0 of 20 km" && l.row("Water").summary == "0 days at 8")
    }

    @Test func afterNoonTheLeftoversAreGone() throws {
        let c = try HomeBench("evening:done", built: "2114", at: "2026-10-19T12:30").checkins()
        #expect(c.catchUps.isEmpty && c.lastNight == nil)
    }

    /// The streak's link names the last finished occurrence.
    @Test func theStreaksOccurrence() throws {
        let b = try HomeBench(), rkey = try #require(b.checkins().hero?.streakRkey)
        #expect(rkey == H.lastFinishedRkey(b.records, "evening", cal: Self.cal) && rkey.contains("2026-10-17"))
        #expect(H.lastFinishedRkey([], "evening", cal: Self.cal) == nil)
    }

    // MARK: Left unfinished

    @Test func lettingAnUnfinishedOneGo() throws {
        let b = try HomeBench(at: "2026-10-19T09:00"), c = b.checkins()
        let cu = try #require(c.catchUps.first { $0.checkinId == "evening" })
        #expect(cu.reason == .unfinished && cu.title == "6 left from last night")
        #expect(cu.text == "Evening check-in is open until noon, and will be dated Sunday.")
        #expect(!c.others.contains { $0.id == "evening" })
        let after = b.change { $0.letGo = [cu.key] }.checkins()
        #expect(!after.catchUps.contains { $0.checkinId == "evening" } && after.hero?.name == "Morning check-in")
        // Streaks never read the stand-in record.
        #expect(after.hero?.streak == c.hero?.streak)
    }

    /// The only check-in, left unfinished last night, is the hero.
    @Test func aCatchUpAsTheHero() throws {
        let b = try HomeBench(at: "2026-10-19T09:00").only("evening"), c = b.checkins(), h = try #require(c.hero)
        #expect(h.state == .catchup && h.catchUp && h.remaining == 6 && h.line == "Open until noon, and dated Sunday." && h.date == "2026-10-18")
        // No second card, and tonight's evening is still to come.
        #expect(c.catchUps.isEmpty && c.pending.count == 6 && c.pendingWord == "tonight")
        #expect(try H.whenAsked(c.pendingAt, b.t("Run").uri, cal: Self.cal) == "Tonight" && H.whenAsked(c.pendingAt, "at://gone", cal: Self.cal) == "")
    }

    @Test func tonightStillDashesBesideACatchUp() throws {
        let b = try HomeBench("evening:3", built: "2040", at: "2026-10-19T07:30"), c = b.checkins()
        let cu = try #require(c.catchUps.first { $0.checkinId == "evening" })
        #expect(cu.reason == .unfinished && c.hero?.name == "Morning check-in")
        let l = b.ledger(c)
        #expect(try ["Water", "Stretch", "Mood", "Run", "Strength", "Garden log"].allSatisfy { try l.row($0).cells[0].kind == .pending })
        #expect(try H.whenAsked(c.pendingAt, b.t("Run").uri, cal: Self.cal) == "Tonight")
        // Letting it go changes nothing about tonight.
        let after = b.change { $0.letGo = [cu.key] }
        #expect(try after.ledger(after.checkins()).row("Run").cells[0].kind == .pending)
    }

    // MARK: The states the artboards don't draw

    @Test func nothingDueInTheAfternoon() throws {
        let b = try HomeBench(at: "2026-10-18T14:00"), c = b.checkins(), u = try #require(c.upcoming)
        #expect(c.hero == nil && u.state == .upcoming && u.headline == "Next at 20:30" && u.startable && u.streak == "23-day streak")
        // The fixture's device reminds about the evening, so the line says so.
        #expect(u.line == "6 trackers, about 2 minutes. This device will remind you, or start it early.")
        let today = b.today()
        #expect(today.todo.map { $0.nameWord(or: "") } == ["Stretch", "Mood", "Run", "Strength", "Garden log"])
        #expect(today.done.map { $0.nameWord(or: "") } == ["Meditate", "Weight", "Water", "Reading"])
    }

    @Test func doneForTheDay() throws {
        let b = try HomeBench("evening:done", built: "2114", at: "2026-10-18T21:40"), c = b.checkins()
        #expect(c.hero == nil && c.upcoming?.headline == "Tomorrow at 07:00" && c.upcoming?.startable == false)
        #expect(c.upcoming?.line == "2 trackers, under a minute. This device will remind you." && c.pending.isEmpty)
        #expect(!b.ledger(c).footnote.contains("Dashed"))
    }

    /// The words promise a reminder only where this device gives one.
    @Test func reminderWords() throws {
        let off: [String: CheckinDevice] = ["evening": CheckinDevice(times: ["20:30"]), "morning": CheckinDevice(times: ["07:00"])]
        let early = "6 trackers, about 2 minutes. You can start it early.", quiet = "2 trackers, under a minute."
        let afternoon = try HomeBench(at: "2026-10-18T14:00"), done = try HomeBench("evening:done", built: "2114", at: "2026-10-18T21:40")
        #expect(afternoon.change { $0.devices.merge(off) { $1 } }.checkins().upcoming?.line == early)
        #expect(done.change { $0.devices.merge(off) { $1 } }.checkins().upcoming?.line == quiet)
        // On, but with no time here for it, it can't remind.
        let noTime = afternoon.change { $0.devices["evening"] = CheckinDevice(remind: true); $0.devices["morning"] = CheckinDevice(times: ["07:00"]) }.checkins()
        for d in [noTime.hero, noTime.upcoming].compactMap(\.self) + noTime.others {
            #expect(![d.line, d.lineDesktop, d.subtitle, d.headline ?? ""].contains { $0.contains("remind") })
        }
        // A random check-in, its moment still to come today.
        func mood(remind: Bool, live: Bool = true) throws -> DescribedCheckin {
            let c = try HomeBench("random-due", built: "0900", at: "2026-10-18T09:00").change {
                $0.devices["mood-sample"] = CheckinDevice(window: CheckinWindow(from: "10:00", to: "20:00"), remind: remind ? true : nil)
                $0.remindersLive = live
            }.checkins()
            return try #require(([c.hero, c.upcoming].compactMap(\.self) + c.others).first { $0.id == "mood-sample" })
        }
        #expect(try mood(remind: true).line == "This device reminds you between 10:00 and 13:20, or answer now.")
        #expect(try mood(remind: false).line == "The first moment comes between 10:00 and 13:20, or answer now.")
        // On here, but a reminder can't reach this device: the words of off.
        #expect(try mood(remind: true, live: false).line == "The first moment comes between 10:00 and 13:20, or answer now.")
        #expect(try mood(remind: true, live: false).headline == "Later today")
        #expect(afternoon.change { $0.remindersLive = false }.checkins().upcoming?.line == early)
        #expect(done.change { $0.remindersLive = false }.checkins().upcoming?.line == quiet)
    }

    @Test func whatRemindsHere() {
        func reminds(_ schedule: JSONValue, _ device: CheckinDevice, live: Bool = true) -> Bool {
            H.remindsHere(CheckinDef(raw: ["id": "x", "schedule": schedule]), device: device, live: live)
        }
        let once: JSONValue = ["kind": "times", "count": 1], at7 = CheckinDevice(times: ["07:00"], remind: true)
        #expect(!reminds(["kind": "count", "count": 2, "period": "week"], CheckinDevice(remind: true)))
        #expect(reminds(once, at7) && !reminds(once, CheckinDevice(times: ["07:00"])) && !reminds(once, at7, live: false))
        #expect(reminds(["kind": "random", "count": 2], CheckinDevice(remind: true)))
    }

    @Test func aRandomMomentWaiting() throws {
        let b = try HomeBench("random-due"), c = b.checkins(), h = try #require(c.hero)
        #expect(h.name == "Mood check-in" && h.state == .waiting && h.remaining == 1)
        #expect(h.line.wholeMatch(of: /A moment came at \d\d:\d\d\. Under a minute\./) != nil)
        #expect(c.others.map { [$0.name, $0.subtitle] } == [["Evening check-in", "At 20:30 · 6 to go"]])
        #expect(b.ledger(c).groups[0].title == "Mood check-in")
    }

    @Test func aWeeklyCount() throws {
        let row = try #require(HomeBench("count", at: "2026-10-19T09:00").checkins().others.first { $0.id == "weigh-in" })
        #expect(row.state == .partial && row.subtitle == "0 of 2 this week" && row.startable)
        // Its tracker logged today: nothing to ask.
        #expect(try !HomeBench("count").checkins().others.contains { $0.id == "weigh-in" })
        // Alone it is the hero: Tuesday, one done this week, Weight not yet.
        let alone = try HomeBench("count", at: "2026-10-13T09:00").only("weigh-in").change { b in
            b.entriesByTracker = b.entriesByTracker.mapValues { $0.filter { ($0.value["date"]?.stringValue ?? "") <= "2026-10-12" } }
        }
        let h = try #require(alone.checkins().hero)
        #expect(h.state == .partial && h.headline == "1 of 2 this week" && h.line == "Under a minute. Any time this week.")
    }

    @Test func inProgress() throws {
        let b = try HomeBench("evening:2", at: "2026-10-18T20:40"), c = b.checkins(), h = try #require(c.hero)
        #expect(h.state == .due && h.remaining == 4 && h.startLabel == "Continue" && h.done == 2 && h.total == 6)
        #expect(h.queue.map(\.name) == ["Mood", "Run", "Strength", "Garden log"])
        #expect(b.soFar(c.pending).map(\.name) == ["Meditate", "Weight", "Water", "Stretch", "Reading"])
    }

    /// No check-ins at all (D-15): today's trackers, one group.
    @Test func noCheckins() throws {
        let b = try HomeBench("no-checkins"), c = b.checkins(), l = b.ledger(c), today = b.today()
        #expect(!c.hasCheckins && c.hero == nil && c.upcoming == nil)
        #expect(l.groups.count == 1 && l.groups[0].title == nil && l.footnote == "Mood is off your profile. The rest is public.")
        #expect(today.todo.count + today.done.count == 9 && !(today.todo + today.done).contains { $0.substrate == .project })
    }

    @Test func everyCheckinPaused() throws {
        let c = try HomeBench().with { $0["pausedUntil"] = "2026-10-25T00:00:00.000Z" }.checkins()
        #expect(c.hero == nil && c.allPaused)
    }

    // MARK: Row readings

    @Test func rowReadings() throws {
        let b = try HomeBench()
        #expect(try ["Meditate", "Stretch", "Reading", "Mood", "Water", "Weight", "Run"].map(b.subtitle)
            == ["13-day streak", "5-day streak", "1h 06m today", "Not rated yet · off your profile", "5 of 8 today", "71.4 kg today", "14.1 of 20 km"])
        let monday = b.change { $0.now = Self.at("2026-10-19T09:00") }, wednesday = b.change { $0.now = Self.at("2026-10-21T09:00") }
        #expect(try monday.subtitle("Weight") == "Last 71.4 kg yesterday" && wednesday.subtitle("Weight") == "Last 71.4 kg on Sun 18")
        #expect(try monday.subtitle("Stretch") == "Not done yet")
        // Where the ledger's footnote says it, the row doesn't.
        #expect(try b.subtitle(b.t("Mood"), b.e("Mood"), offProfile: false) == "Not rated yet")
        let weight = try b.t("Weight")
        let spaced = TrackerRef(uri: "at:space/did:plc:x/app.ethogram.personal/self/did:plc:x/app.ethogram.number/w", rkey: "w",
                                collection: weight.collection, space: "at:space/did:plc:x/app.ethogram.personal/self", value: weight.value)
        #expect(try b.subtitle(spaced, b.e("Weight")) == "71.4 kg today · private space")
        var auto = weight
        auto.value["connection"] = ["collection": "app.bsky.feed.post", "metric": "count"]
        #expect(try b.subtitle(auto, b.e("Weight")).hasSuffix(" · automatic"))
        var health = weight
        health.value["health"] = ["metric": "bodyMass", "direction": "both"]
        #expect(try b.subtitle(health, b.e("Weight")) == "71.4 kg today · automatic")
    }

    /// A target with nothing yet reads "0", as "A new week" does.
    @Test func mondayMorningsRun() throws {
        let b = try HomeBench("evening:done", built: "2114", at: "2026-10-19T07:30")
        #expect(try b.subtitle("Run") == "0 of 20 km" && b.newWeek().first { $0.name == "Run" }?.value == "0 of 20 km · last week 20.0")
    }

    /// A locale's grouping is not a decimal point (I-28): the web reads 1,000
    /// in German, "1.000", as "1".
    @Test func aNewWeeksTargetInALocaleThatGroupsWithPoints() throws {
        func line(_ target: Int, scale: Int, _ value: Int, _ locale: String) -> String? {
            let t = CheckinBench.tracker("number", "steps", [
                "name": "Steps", "inputMethod": "value", "unit": "steps", "scale": .int(scale),
                "goal": ["type": "reach", "aggregation": "sum", "targetValue": .int(target), "cadence": ["frequency": "weekly"]],
            ])
            let entries = [CheckinBench.entry(t, "2026-10-13", value), CheckinBench.entry(t, "2026-10-19", value)]
            return HomeModel.newWeekReadings(trackers: [t], entriesByTracker: [t.uri: entries], now: CheckinBench.MON_AM, cal: HomeBench.cal,
                                             locale: Locale(identifier: locale), viewer: B.metric).first?.value
        }
        #expect(line(1000, scale: 0, 1250, "de_DE") == "1.250 of 1.000 steps · last week 1.250")
        #expect(line(1250, scale: 0, 1000, "de_DE") == "1.000 of 1.250 steps · last week 1.000")
        #expect(line(1000, scale: 0, 1250, "en_US") == "1,250 of 1,000 steps · last week 1,250")
        #expect(line(200, scale: 1, 50, "de_DE") == "5,0 of 20 steps · last week 5,0")
        #expect(line(205, scale: 1, 50, "de_DE") == "5,0 of 20,5 steps · last week 5,0")
        #expect(line(100_000, scale: 2, 0, "de_DE") == "0 of 1000 steps · last week 0,00")
    }

    /// A weekly total of time.
    @Test func aNewWeekOnTheClock() {
        let t = CheckinBench.tracker("time", "reading", [
            "name": "Reading",
            "goal": ["type": "reach", "aggregation": "sum", "targetValue": 7200, "cadence": ["frequency": "weekly"]],
        ])
        let rows = HomeModel.newWeekReadings(trackers: [t], entriesByTracker: [t.uri: [CheckinBench.entry(t, "2026-10-13", 5400)]],
                                             now: CheckinBench.MON_AM, cal: HomeBench.cal, locale: B.en, viewer: B.metric)
        #expect(rows.map(\.value) == ["0m of 2h · last week 1h 30m"])
    }

    /// One another app fills in is never "to log", and the split holds still
    /// for a visit.
    @Test func todaysTrackers() throws {
        let b = try HomeBench("no-checkins"), stretch = try b.t("Stretch")
        let auto = b.change { b in
            let i = b.trackers.firstIndex { $0.uri == stretch.uri }!
            b.trackers[i].value["connection"] = ["collection": "app.bsky.feed.post", "metric": "count"]
        }.today()
        #expect(!(auto.todo + auto.done).contains { $0.uri == stretch.uri })
        // One Apple Health fills in reads the same (C-8, C-214).
        let health = b.change { b in
            let i = b.trackers.firstIndex { $0.uri == stretch.uri }!
            b.trackers[i].value["health"] = ["metric": "steps", "direction": "read"]
        }
        #expect(!(health.today().todo + health.today().done).contains { $0.uri == stretch.uri })
        let base = b.today()
        #expect(base.all.count == base.todo.count + base.done.count)
        #expect(H.steadySplit(base).todo == base.todo && H.steadySplit(nil) == TodaySplit())
        // Pressed, then logged: it stays put.
        let after = b.change { $0.entriesByTracker[stretch.uri, default: []].append(PageBench.day("2026-10-18", 1)) }.today()
        #expect(after.done.contains { $0.uri == stretch.uri })
        #expect(H.steadySplit(after, pins: [stretch.uri: .todo]).todo == base.todo)
        #expect(!H.steadySplit(after).todo.contains { $0.uri == stretch.uri })
    }

    @Test func theLedgersCaption() throws {
        let b = try HomeBench("no-checkins")
        #expect(b.ledger().caption == "Every tracker, Monday to Sunday")
        let w = try b.t("Weight"), space = "at:space/did:plc:x/app.ethogram.personal/self"
        let spaced = b.change {
            $0.trackers.append(TrackerRef(uri: "\(space)/did:plc:x/app.ethogram.number/w", rkey: "w", collection: w.collection, space: space, value: w.value))
        }
        #expect(spaced.ledger().caption == "Your trackers outside spaces, Monday to Sunday")
    }

    @Test func nothingToRead() throws {
        let b = try HomeBench().change { b in
            b.trackers = []
            b.entriesByTracker = [:]
            b.config = nil
            b.records = []
        }
        #expect(b.checkins() == HomeCheckins() && b.soFar().isEmpty && b.today() == TodaySplit() && b.ledger().isEmpty)
        #expect(b.change { $0.now = Self.at("2026-10-19T08:00") }.newWeek().isEmpty)
    }

    // MARK: Measured amounts, in each viewer's units (D-24, D-25)

    @Test func aMeasuredRunAndWeight() throws {
        func read(_ viewer: UnitsViewer) throws -> [String] {
            let b = try HomeBench().measured().change { $0.viewer = viewer }, c = b.checkins(), l = b.ledger(c), weight = try b.t("Weight")
            return try [
                b.words(weight, b.e("Weight"), "2026-10-18")?.text ?? "", b.soFar(c.pending).first { $0.name == "Weight" }?.value ?? "",
                l.row("Run").summary, l.row("Run").cells.compactMap(\.text).filter { !$0.isEmpty }.joined(separator: " "),
                l.row("Weight").summary, l.row("Weight").cells.compactMap(\.text).last { !$0.isEmpty } ?? "",
                b.change { $0.now = Self.at("2026-10-19T09:00") }.subtitle(weight, b.e("Weight")),
                b.words(b.t("Water"), b.e("Water"), "2026-10-18")?.text ?? "",
            ]
        }
        let metric = try read(B.metric), imperial = try read(B.imperial)
        #expect(metric.dropLast() == ["71.4 kg", "71.4 kg · 07:05", "14.10 of 20 km", "8.00 6.10", "−0.4 kg", "71.4", "Last 71.4 kg yesterday"])
        #expect(imperial.dropLast() == ["157.4 lb", "157.4 lb · 07:05", "8.76 of 12.43 mi", "4.97 3.79", "−0.9 lb", "157.4", "Last 157.4 lb yesterday"])
        // A free-text unit never converts.
        #expect(metric.last == imperial.last && metric.last?.isEmpty == false)
    }

    @Test func aMeasuredWeek() throws {
        let daily: JSONObject = ["goal": ["type": "reach", "aggregation": "latest", "targetValue": 700_000, "cadence": ["frequency": "daily"]]]
        for (viewer, run, week) in [(B.metric, "0 of 20 km · last week 20.00", "7 days at 70"),
                                    (B.imperial, "0 of 12.43 mi · last week 12.43", "7 days at 154.3")] {
            let monday = try HomeBench("evening:done", built: "2114", at: "2026-10-19T07:30").measured().change { $0.viewer = viewer }
            #expect(monday.newWeek().map { "\($0.name) \($0.value)" } == ["Run \(run)", "Strength 0 of 3 · last week 3"])
            let b = try HomeBench().measured(["Weight": daily]).change { $0.viewer = viewer }
            #expect(try b.ledger(b.checkins()).row("Weight").summary == week)
        }
        // `weekFigure` strips the unit the summary printed: the reader's only.
        let b = try HomeBench().measured(["Weight": daily])
        let window = Dates(cal: Self.cal, words: DateWords(locale: B.en, cal: Self.cal)).weekWindow(anchor: b.now, now: b.now)
        func figure(_ summary: String) throws -> String {
            try H.weekFigure(b.t("Weight"), [], summary, window: window, now: b.now, cal: Self.cal, viewer: B.imperial)
        }
        #expect(try figure("No days at 154.3 lb") == "0 days at 154.3" && figure("No days at 70 kg") == "0 days at 70 kg")
    }

    // MARK: Let it go reaches the check-in's own route and the next one offered

    static func route(_ b: HomeBench) throws -> FlowAction {
        let evening = try #require(b.config?.checkins?.first { $0.id == "evening" })
        let read = HomeLetGo.letGoContext(records: b.records, laterFor: b.laterFor, letGo: b.letGo, now: b.now, cal: cal)
        return CheckinFlow(model: CheckinModel(cal: cal), words: DateWords(locale: B.en, cal: cal), locale: B.en, viewer: b.viewer).resolveOccurrence(evening, now: b.now, ctx: FlowContext(
            device: b.devices["evening"], records: read.records, trackers: b.trackers, entriesByTracker: b.entriesByTracker, laterFor: read.laterFor,
            pausedUntil: b.config?.pausedUntil, pauses: b.config?.pauses))
    }

    @Test func theRouteStartsTonight() throws {
        // Sunday's evening stopped at 2 of 6; Monday 09:00.
        let b = try HomeBench("evening:2", built: "2040", at: "2026-10-19T09:00")
        let cu = try #require(b.checkins().catchUps.first { $0.checkinId == "evening" })
        #expect(cu.reason == .unfinished)
        guard case .resume(_, "2026-10-18", _) = try Self.route(b) else { return #expect(Bool(false), "before, it resumes last night's") }
        let after = b.change { $0.letGo = [cu.key] }
        guard case .start("2026-10-19", _) = try Self.route(after) else { return #expect(Bool(false), "after, it starts tonight's early") }
        #expect(!after.checkins().catchUps.contains { $0.checkinId == "evening" } && after.checkins().hero?.name == "Morning check-in")

        // Trackers put off that night don't bring it back.
        let garden = try b.t("Garden log").uri, later = b.change { $0.later = ["evening|2026-10-18": [garden]] }
        let again = try #require(later.checkins().catchUps.first { $0.checkinId == "evening" })
        #expect(again.reason == .unfinished)
        let gone = later.change { $0.letGo = [again.key] }
        #expect(!gone.checkins().catchUps.contains { $0.checkinId == "evening" })
        guard case .start("2026-10-19", _) = try Self.route(gone) else { return #expect(Bool(false), "it starts tonight's") }
        let read = HomeLetGo.laterWithLetGo(later.laterFor, letGo: gone.letGo)
        #expect(read("evening", "2026-10-18") == [] && read("morning", "2026-10-18") == [])
        #expect(HomeLetGo.laterWithLetGo(later.laterFor, letGo: [])("evening", "2026-10-18") == [garden])
    }

    /// The check-in offered elsewhere (`soonestCheckin`) agrees with Home.
    @Test func theNextOneAgrees() throws {
        let b = try HomeBench(at: "2026-10-19T09:00").only("evening"), h = try #require(b.checkins().hero)
        let key = try HomeLetGo.letGoKey("evening", h.date, #require(h.n)), config = try #require(b.config)
        let model = CheckinModel(cal: Self.cal)
        func next(_ records: [OccurrenceRecord]) -> SlotState? {
            model.soonestCheckin(config, devices: .map(b.devices), records: records, now: b.now)?.next
        }
        #expect(next(b.records)?.slot.date == "2026-10-18")
        let after = try #require(next(HomeLetGo.withLetGo(b.records, letGo: [key], now: b.now, cal: Self.cal)))
        #expect(after.slot.date == "2026-10-19" && after.state == .upcoming && after.slot.at == Self.at("2026-10-19T20:30"))
        #expect(b.change { $0.letGo = [key] }.checkins().hero == nil)
    }

    @Test func dueSoon() throws {
        let model = CheckinModel(cal: Self.cal)
        func at(_ time: String) throws -> (soon: Bool, state: OccurrenceState?, home: HomeCheckins) {
            let b = try HomeBench(built: "1400", at: "2026-10-18T\(time)"), config = try #require(b.config)
            let top = try #require(model.soonestCheckin(config, devices: .map(b.devices), records: b.records, now: b.now))
            #expect(top.checkin.id == "evening")
            return (H.dueSoon(top.checkin, top.next, now: b.now, cal: Self.cal), top.next?.state, b.checkins())
        }
        for time in ["19:00", "19:29"] {
            let r = try at(time)
            #expect(r.state == .upcoming && !r.soon && r.home.hero == nil && r.home.upcoming?.headline == "Next at 20:30")
        }
        for time in ["19:30", "19:31", "20:20", "20:29"] {
            let r = try at(time)
            #expect(r.state == .upcoming && r.soon && r.home.hero?.id == "evening" && r.home.hero?.soon == true)
            #expect(r.home.hero?.subtitle == "At 20:30 · 6 to go")
        }
        // Only an upcoming time today, within the hour; a random moment never.
        func soon(_ kind: String, _ state: OccurrenceState, _ day: String, _ at: Date?, _ now: Date) -> Bool {
            let checkin = CheckinDef(raw: ["id": "x", "schedule": ["kind": .string(kind), "count": 2]])
            let slot = CheckinSlot(checkin: "x", kind: ScheduleKind(rawValue: kind)!, slot: 1, date: day, n: 1, rkey: nil, at: at, period: .day,
                                   periodStart: day)
            return H.dueSoon(checkin, SlotState(slot: slot, opensAt: at, closesAt: now, state: state), now: now, cal: Self.cal)
        }
        let asks = Self.at("2026-10-18T20:30"), now = Self.at("2026-10-18T20:20"), today = "2026-10-18"
        #expect(!soon("random", .upcoming, today, asks, now) && !soon("times", .due, today, asks, now) && soon("times", .upcoming, today, asks, now))
        #expect(!soon("times", .upcoming, "2026-10-19", Self.at("2026-10-19T00:10"), Self.at("2026-10-18T23:40")))
        #expect(soon("times", .upcoming, today, Self.at("2026-10-18T20:00"), now) && !soon("times", .upcoming, today, nil, now))
        #expect(soon("times", .upcoming, today, asks, asks.addingTimeInterval(-3600)) && !soon("times", .upcoming, today, asks, asks.addingTimeInterval(-3600.001)))
        #expect(!H.dueSoon(CheckinDef(raw: [:]), nil, now: now, cal: Self.cal))
    }

    // MARK: Workouts (D-28)

    /// check-home's `workout(sport, name, { keys, vis, goal, visibility })`.
    static func workout(_ sport: String = "run", _ name: String = "Running", keys: [String]? = nil, privately: String? = nil, goal: JSONValue? = nil,
                        visibility: String = "public") -> TrackerRef {
        var t = PageBench.workout(sport, name, ["visibility": .string(visibility)], columns: keys)
        t = TrackerRef(uri: "at://\(HomeBench.did)/app.ethogram.dataset/\(sport)", rkey: sport, collection: t.collection, value: t.value)
        t.value["goal"] = goal
        t.value["fields"] = .array((t.value["fields"]?.arrayValue ?? []).map { f in
            guard let privately, var o = f.objectValue, o["key"] == .string(privately) else { return f }
            o["visibility"] = "private"
            return .object(o)
        })
        return t
    }
    /// check-home's `wrow`: km as metres at scale 3, written at a local time.
    static func row(_ n: Int, _ date: String, _ km: Double?, _ secs: Int, at time: String = "07:40") -> EntryRef {
        var e = PageBench.row(n, date, km, secs)
        e.value["createdAt"] = .string("\(date)T\(time):00")
        return e
    }
    static let runs = [row(1, "2026-10-07", 5, 1600), row(2, "2026-10-13", 10.2, 3130), row(3, "2026-10-15", 7.1, 2220), row(4, "2026-10-17", 10.2, 3130)]
    static let weekly40: JSONValue = ["type": "reach", "basis": "field", "key": "distance", "aggregation": "sum", "direction": "increase",
                                      "period": "week", "scope": "current", "targetValue": 40_000_000]
    static let weekly3: JSONValue = ["type": "streak", "cadence": ["frequency": "weekly", "timesPerPeriod": 3]]
    static func bench(_ t: TrackerRef, _ entries: [EntryRef], at now: String, _ viewer: UnitsViewer = HomeBench.metric) throws -> HomeBench {
        try HomeBench(at: now).change { b in
            b.trackers = [t]
            b.entriesByTracker = [t.uri: entries]
            b.config = nil
            b.records = []
            b.viewer = viewer
        }
    }

    @Test func aWorkoutOnHome() throws {
        let run = Self.workout(), b = try Self.bench(run, Self.runs, at: "2026-10-18T20:20")
        func reading(_ entries: [EntryRef]) -> String {
            H.rowReading(run, entries, now: b.now, ctx: nil, viewer: B.metric, cal: Self.cal, locale: B.en)
        }
        #expect(reading(Self.runs) == "27.5 km this week" && reading([]) == "No runs yet" && b.subtitle(run, Self.runs) == "27.5 km this week")
        // The day's distance: two rows add up, one without a distance is Done.
        #expect(b.words(run, Self.runs, "2026-10-17") == DayWords(text: "10.2 km", clock: true))
        #expect(b.words(run, Self.runs + [Self.row(5, "2026-10-17", 5, 1500)], "2026-10-17") == DayWords(text: "15.2 km", clock: true))
        #expect(b.words(run, [Self.row(5, "2026-10-17", nil, 3130)], "2026-10-17")?.text == "Done")
        #expect(b.words(Self.workout(keys: ["moving"]), Self.runs, "2026-10-17")?.text == "Done")
        #expect(b.change { $0.viewer = B.imperial }.words(run, Self.runs, "2026-10-17")?.text == "6.34 mi")
        // A private distance not read yet: Done, never a figure short.
        let held = Self.workout(privately: "distance")
        #expect(b.words(held, Self.runs, "2026-10-17", PartsState(read: false, reachable: true))?.text == "Done")
        #expect(b.words(held, Self.runs, "2026-10-17", PartsState(read: true, reachable: true))?.text == "10.2 km")
        #expect(try Self.bench(run, Self.runs, at: "2026-10-17T20:00").soFar().map(\.value) == ["10.2 km · 07:40"])
        // One from a file is automatic too, and has its own start.
        let imported = Self.runs.map { e in
            var e = e
            e.value.merge(["auto": .bool(true), "startedAt": e.value["createdAt"] ?? .null]) { $1 }
            return e
        }
        #expect(try Self.bench(run, imported, at: "2026-10-17T20:00").soFar().map(\.value) == ["10.2 km · 07:40"])
        #expect(try Self.bench(Self.workout(goal: Self.weekly40), Self.runs, at: "2026-10-19T07:30").newWeek().map(\.value) == ["0 of 40 km · last week 27.5"])
        // A weekly streak counts its rows, not its days.
        let two = Self.runs + [Self.row(5, "2026-10-17", 3, 900, at: "18:00")]
        #expect(try Self.bench(Self.workout(goal: Self.weekly3), two, at: "2026-10-19T07:30").newWeek().map(\.value) == ["0 of 3 · last week 4"])
        let thursday = Self.runs + [Self.row(5, "2026-10-15", 3, 900, at: "18:00")]
        #expect(try Self.bench(Self.workout(goal: Self.weekly3), thursday, at: "2026-10-18T20:20").ledger().row("Running").summary == "4 of 3")
        // The artboard's account has none, so nothing above it changed.
        #expect(try HomeBench(built: "1400").trackers.allSatisfy { !Workout.isWorkout($0) })
    }

    // MARK: The pace toward a goal (D-30)

    static func stamp(_ day: String) -> JSONValue { .string(Dates.dayStamp(day)!) }
    /// 3 before the plan, then 2 a month to August and 1 a month after.
    static let bookDays = [PageBench.day("2025-09-01", 3)] + (1 ... 12).map { PageBench.day("2026-\($0 < 10 ? "0" : "")\($0)-10", $0 <= 8 ? 2 : 1) }
    static let booksGoal: JSONObject = [
        "type": "reach", "aggregation": "sum", "direction": "increase", "targetValue": 24, "deadline": stamp("2026-12-31"),
        "startDate": stamp("2026-01-01"), "checkpoints": [["value": 10, "date": stamp("2026-06-30")], ["value": 20, "name": "Almost there"]],
    ]
    static func books(_ goal: JSONObject = booksGoal, _ more: JSONObject = [:]) -> TrackerRef {
        PageBench.record("number", "books", (["name": "Books", "inputMethod": "value", "unit": "books", "scale": 0, "visibility": "public",
                                              "createdAt": "2025-06-01T10:00:00Z", "goal": .object(goal)] as JSONObject).merging(more) { $1 }, did: B.did)
    }
    static let noon = cal.make(2026, 11, 17, 12), january = cal.make(2027, 0, 5, 12)

    @Test func thePaceOnHomesRows() throws {
        let b = try HomeBench().change { $0.now = Self.noon }, past = b.change { $0.now = Self.january }, none = ProjectContext(trackers: [], entriesByTracker: [:])
        func said(_ t: TrackerRef, _ entries: [EntryRef] = Self.bookDays, offProfile: Bool = true) -> String {
            b.subtitle(t, entries, offProfile: offProfile, none)
        }
        #expect(said(Self.books()) == "23 of 24 books · on pace")
        #expect(said(Self.books(), Array(Self.bookDays.prefix(9))) == "19 of 24 books · 3 books behind the pace")
        // Past its date, the date alone: the row prints the figure already.
        #expect(past.subtitle(Self.books(), Self.bookDays, none) == "23 of 24 books · past Dec 31, 2026")
        #expect(said(Self.books(), Self.bookDays + [PageBench.day("2026-12-14", 2)]) == "25 of 24 books")
        // No plan, and a plan's first day, say nothing.
        #expect(said(Self.books(Self.booksGoal.filter { !["deadline", "checkpoints"].contains($0.key) })) == "23 of 24 books")
        let first = Self.booksGoal.filter { $0.key != "checkpoints" }.merging(["startDate": Self.stamp("2026-12-17")]) { $1 }
        #expect(said(Self.books(first)) == "23 of 24 books")
        let unlisted = Self.books(Self.booksGoal, ["visibility": "unlisted"])
        #expect(said(unlisted) == "23 of 24 books · on pace · off your profile" && said(unlisted, offProfile: false) == "23 of 24 books · on pace")
        let auto = Self.books(Self.booksGoal, ["connection": ["collection": "app.bsky.feed.post", "metric": "count", "dateField": "createdAt"]])
        #expect(said(auto) == "23 of 24 books · on pace · automatic")

        // A journal's row is its week, so its pace names what is left.
        let sketches = PageBench.record("list", "sketches", [
            "name": "Sketches", "inputMethod": "note", "visibility": "public", "createdAt": "2026-10-20T10:00:00Z",
            "goal": ["type": "reach", "basis": "count", "targetValue": 30, "deadline": Self.stamp("2026-12-31"), "startDate": Self.stamp("2026-11-01"),
                     "checkpoints": [["value": 25], ["value": 20, "date": Self.stamp("2026-12-15")], ["value": 10, "date": Self.stamp("2026-11-30")]]],
        ], did: B.did)
        let notes = (1 ... 8).map { PageBench.day("2026-11-\($0 * 3 < 10 ? "0" : "")\($0 * 3)", 1) }
            + ["02", "04", "08", "16"].map { PageBench.day("2026-12-\($0)", 1) }
        #expect(said(sketches, notes) == "1 note this week · on pace")
        #expect(said(sketches, Array(notes.dropLast())) == "0 notes this week · 1 note behind the pace")
        #expect(past.subtitle(sketches, notes, none) == "0 notes this week · 18 notes to go, past Dec 31, 2026")
    }

    /// A private column's pace waits for the parts, never a figure short.
    @Test func thePaceWaitsForTheParts() throws {
        let b = try HomeBench().change { $0.now = Self.noon }
        let form = PageBench.record("dataset", "pushups", [
            "name": "Push-ups", "inputMethod": "form", "visibility": "public", "createdAt": "2026-01-01T10:00:00Z",
            "fields": [["key": "reps", "label": "Reps", "type": "number", "scale": 0, "unit": "reps", "visibility": "private"]],
            "goal": ["type": "reach", "basis": "field", "key": "reps", "aggregation": "sum", "targetValue": 3000, "deadline": Self.stamp("2026-12-31"),
                     "startDate": Self.stamp("2026-01-01")],
        ], did: B.did)
        let rows = (1 ... 12).map { m in
            PageBench.entry(["date": .string("2026-\(m < 10 ? "0" : "")\(m)-05"), "trackerKind": "dataset", "fields": [["key": "reps", "value": 200]]], rkey: "r\(m)")
        }
        func said(_ parts: PartsState?) -> String {
            b.subtitle(form, rows, ProjectContext(trackers: [], entriesByTracker: [:], partsState: parts ?? PartsState()))
        }
        #expect(said(nil) == "0 sessions this week" && said(PartsState(read: false, reachable: false)) == "0 sessions this week")
        #expect(said(PartsState(read: true, reachable: true)) == "0 sessions this week · 476 reps behind the pace")
    }

    // MARK: Books and Films

    /// This year's count, by hand: never "today" nor "automatic".
    @Test func aLibrarysRow() throws {
        for cal in [LibraryTests.cal, LibraryTests.london] {
            let now = cal.make(2026, 11, 17, 18, 30), read = ["2025-11-02", "2026-10-07", "2026-12-03"].map { PageBench.day($0, 1) }
            func reading(_ t: TrackerRef, _ entries: [EntryRef]) -> [String] {
                [H.rowReading(t, entries, now: now, ctx: nil, viewer: B.metric, cal: cal, locale: B.en),
                 H.trackerSubtitle(t, entries, now: now, ctx: nil, device: nil, viewer: B.metric, cal: cal, locale: B.en)]
            }
            let books = try PageBench.library("books", "Books", ["visibility": "public"])
            #expect(reading(books, read) == ["2 books this year", "2 books this year"])
            #expect(try reading(PageBench.library("books", "Books", ["visibility": "unlisted"]), read)[1] == "2 books this year · off your profile")
            let posts = PageBench.record("number", "posts", ["name": "Posts", "inputMethod": "value", "visibility": "public",
                                                             "connection": ["collection": "app.bsky.feed.post", "metric": "count", "connectedAt": "2026-12-01T10:00:00Z"]])
            #expect(reading(posts, [])[1] == "Nothing logged yet · automatic")
            let goal: JSONObject = ["visibility": "public", "goal": ["type": "reach", "aggregation": "sum", "targetValue": 24, "cadence": ["frequency": "yearly"]]]
            #expect(try reading(PageBench.library("books", "Books", goal), read) == ["3 of 24 · auto", "3 of 24"])
            let picked: JSONObject = ["visibility": "public", "unit": "books", "goal": ["type": "reach", "aggregation": "sum", "targetValue": 52]]
            #expect(try reading(PageBench.library("books", "Books", picked), [PageBench.day("2026-12-17", 1)])[1] == "1 of 52 books")
        }
    }
}
