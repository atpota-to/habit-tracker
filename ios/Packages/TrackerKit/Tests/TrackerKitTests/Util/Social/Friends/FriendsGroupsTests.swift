// "Groups and challenges" on Friends (docs/ios/port/06-utils-social.md §5.11;
// scripts/check-friends.mjs, scripts/check-preview-social.mjs), at 20:20 on
// Sunday 18 October 2026 in London. Rows marked Node were printed by Node 22.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct FriendsGroupsTests {
    typealias G = FriendsGroups
    typealias B = GroupsBench

    static func challenge(_ rkey: String, _ name: String?, _ start: String?, _ end: String?, space: String? = nil,
                          _ extra: JSONObject = ["visibility": "public"]) -> ChallengeRef {
        var value = extra
        value["name"] = name.map(JSONValue.string)
        value["startDate"] = start.map(JSONValue.string)
        value["endDate"] = end.map(JSONValue.string)
        return B.challenge(value, uri: space.map { "\($0)/did:plc:x/\(B.NS).challenge/\(rkey)" } ?? "at://x/\(B.NS).challenge/\(rkey)")
    }

    static func entries(_ list: [ChallengeRef], _ joined: [ParticipantRef] = []) -> [ChallengeEntry] {
        G.challengeEntries(challenges: list, participations: joined, now: B.NOW, cal: B.cal)
    }

    /// An entry around a challenge's value alone.
    static func card(_ value: JSONObject = [:], space: String? = nil, people: Int? = nil, including: String? = nil) -> ChallengeEntry {
        ChallengeEntry(uri: "at://x/c/y", challenge: B.challenge(value, uri: "at://x/c/y"), joined: false, space: space,
                       lifecycle: .upcoming, when: "", kind: space == nil ? "Challenge" : GroupKind.circle.challenge,
                       spaceKind: space == nil ? nil : .circle, name: "", people: people, including: including)
    }

    // MARK: The list

    @Test func order() throws {
        let list = Self.entries(FriendsBench.preview.challenges, FriendsBench.preview.participations)
        #expect(Set(list.map(\.name)) == ["Autumn kilometres", "Read every day"] && list.allSatisfy { $0.joined && $0.lifecycle == .active })
        #expect(list.first?.when == "13 days left" && list.first?.kind == "Challenge")

        let four = Self.entries([Self.challenge("Old", "Old", "2026-08-01", "2026-08-31"),
                                 Self.challenge("Just", "Just ended", "2026-10-01", "2026-10-15"),
                                 Self.challenge("November", "November", "2026-11-01", "2026-11-30"),
                                 Self.challenge("Soon", "Soon", "2026-10-25", "2026-11-25")])
        #expect(four.map(\.name) == ["Soon", "November", "Just ended"])
        let featured = G.featuredChallenge(four)
        #expect(featured?.name == "Soon")
        #expect(B.plain(G.featuredKicker(featured, locale: B.gb, cal: B.cal)) == "Public challenge · starts Sunday 25 October")
    }

    /// Node 22.
    @Test func everyKind() {
        let a = Self.challenge("a", "B", "2026-10-01", "2026-10-20"), b = Self.challenge("b", "A", "2026-10-01", "2026-10-20")
        let grp = Self.challenge("g", "Grp", "2026-10-25", "2026-11-01", space: B.GROUP)
        let list = Self.entries([a, b, Self.challenge("c", "Ended long", "2026-09-01", "2026-10-11"),
                                 Self.challenge("d", "Ended week", "2026-09-01", "2026-10-12"), Self.challenge("e", "No dates", nil, nil), a, grp],
                                [ChallengeEditTests.part(b.uri, "t")])
        #expect(list.map(\.challenge.rkey) == ["b", "a", "e", "g", "d", "c"])
        #expect(list.map(\.when) == ["2 days left", "2 days left", "", "Starts in 7 days", "Ended", "Ended"])
        #expect(list.map(\.joined) == [true, false, false, false, false, false] && list.map(\.lifecycle.rawValue)
            == ["active", "active", "active", "upcoming", "ended", "ended"])
        #expect(list[3].kind == "Circle challenge" && list[3].spaceKind == .circle && list[0].spaceKind == nil && list[3].space == B.GROUP && list[0].participation?.value["tracker"] == "t")
        #expect(Self.entries([Self.challenge("n", nil, nil, nil)]).first?.name == "Challenge")
        // Ended eight days ago is gone; ended with a day nothing can read too.
        #expect(Self.entries([Self.challenge("z", "z", nil, "2026-10-10")]).isEmpty)
        #expect(G.featuredChallenge([]) == nil && G.featuredChallenge(Array(list.prefix(3))) == nil)
    }

    /// The strip counts a challenge's days as Groups does, from midnight to
    /// midnight, as stored: noon UTC on each (`Groups.dayIso`).
    @Test(arguments: ["Europe/London", "Pacific/Auckland", "America/Los_Angeles", "Asia/Tokyo"])
    func itsDaysAreGroups(_ zone: String) throws {
        let cal = JSCalendar(timeZone: try #require(TimeZone(identifier: zone)))
        let c = Self.challenge("edge", "Edge", Groups.dayIso("2026-10-10"), Groups.dayIso("2026-10-20"))
        func allDay(_ day: Int) throws -> Set<String> {
            Set(try (0 ..< 24).map { hour in
                let now = cal.make(2026, 9, day, hour, 30)
                let e = try #require(G.challengeEntries(challenges: [c], participations: [], now: now, cal: cal).first)
                #expect(e.lifecycle == ChallengeLifecycle(Groups.phaseOf(c.challenge, now: now, cal: cal))
                    && e.when == Groups.whenWords(c.challenge, now: now, cal: cal), "\(day) at \(hour)")
                return e.when
            })
        }
        #expect(try allDay(8) == ["Starts in 2 days"] && allDay(9) == ["Starts tomorrow"])
        #expect(try allDay(10) == ["10 days left"] && allDay(20) == ["Ends today"] && allDay(21) == ["Ended"])
    }

    @Test func discovery() {
        func open(_ c: ChallengeRef, joined: Int = 0) -> OpenChallenge {
            OpenChallenge(uri: c.uri, did: "did:plc:x", value: c.value, joined: joined)
        }
        let running = open(Self.challenge("r", "Running now", "2026-10-01", "2026-10-31"), joined: 9)
        let nov = open(B.november, joined: 214)
        var featured = G.featuredFromDiscovery([running, nov], now: B.NOW, cal: B.cal)
        #expect(featured?.name == "100 km in November" && featured?.people == 214 && featured?.joined == false)
        #expect(featured?.challenge.rkey == "3nov")
        featured?.including = "Jonas"
        #expect(G.featuredLine(featured, locale: B.gb) == "214 people in, including Jonas")
        #expect(B.plain(G.featuredKicker(featured, locale: B.gb, cal: B.cal)) == "Public challenge · starts Sunday 1 November")
        #expect(G.featuredFromDiscovery([running], now: B.NOW, cal: B.cal) == nil && G.featuredFromDiscovery([], now: B.NOW, cal: B.cal) == nil)
    }

    // MARK: Words

    @Test func ordinals() {
        #expect([1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 101].map { G.ordinal($0) }
            == ["1st", "2nd", "3rd", "4th", "11th", "12th", "13th", "21st", "22nd", "23rd", "101st"])
        #expect(G.ordinal(0) == "" && G.ordinal(111) == "111th" && G.ordinal(2.4) == "2nd" && G.ordinal(2.5) == "3rd")
        #expect(G.ordinal(-1) == "" && G.ordinal(nil) == "" && G.ordinal(.nan) == "")
        #expect([5, 1, nil, 0, 2, 2.5].map { G.membersText($0) } == ["5 members", "1 member", "", "", "2 members", "2.5 members"])
        func rows(_ you: Bool...) -> [RankedRow] { you.enumerated().map { RankedRow(id: "\($0)", current: nil, you: $1) } }
        #expect(G.rankOf(rows(false, false, true, false)) == Rank(at: 3, of: 4) && G.rankOf(rows(false, false)) == nil && G.rankOf([]) == nil)
    }

    @Test func featuredWords() {
        func line(_ e: ChallengeEntry?) -> String { G.featuredLine(e, locale: B.gb) }
        #expect(line(Self.card(people: 1)) == "1 person in" && line(Self.card(people: 1204, including: "Jonas")) == "1,204 people in, including Jonas")
        #expect(line(Self.card(["description": " Reach 100 km. "], people: 0)) == "Reach 100 km." && line(nil) == "" && line(Self.card()) == "")
        #expect(G.firstName(displayName: "Jonas Berg", handle: "j") == "Jonas" && G.firstName(displayName: "  ", handle: "tk.bsky.social") == "@tk.bsky.social")
        #expect(G.firstName(displayName: nil, handle: nil) == "")
        let us = Locale(identifier: "en_US"), v: JSONObject = ["startDate": "2026-11-01T12:00:00.000Z", "visibility": "public"]
        #expect(G.featuredKicker(Self.card(v), locale: us, cal: B.cal) == "Public challenge · starts Sunday, November 1")
        #expect(B.plain(G.featuredKicker(Self.card(v, space: B.GROUP), locale: B.gb, cal: B.cal)) == "Circle challenge · starts Sunday 1 November")
        #expect(G.featuredKicker(Self.card(["visibility": "unlisted"]), locale: us, cal: B.cal) == "Challenge" && G.featuredKicker(nil, locale: us, cal: B.cal) == "")
        #expect(G.featuredKicker(Self.card(["startDate": "soon"]), locale: us, cal: B.cal) == "Challenge")
    }

    // MARK: A card's figure

    static func figure(_ value: JSONObject, _ status: GoalStatus?, rank: Rank? = nil, _ viewer: UnitsViewer = B.metric) -> ChallengeFigure? {
        G.challengeFigure(card(value), status: status, rank: rank, locale: B.gb, viewer: viewer)
    }

    @Test func figures() {
        func reach(_ current: Double?, _ target: Double? = nil, _ unit: String = "") -> GoalStatus {
            GoalStatus(type: "reach", current: current, target: target, unit: unit)
        }
        let number: JSONObject = ["substrate": "number"], time: JSONObject = ["substrate": "time"]
        #expect(Self.figure([:], nil, rank: Rank(at: 3, of: 6)) == ChallengeFigure(big: "3rd", small: "of 6"))
        #expect(Self.figure(number, reach(47.6, nil, "km")) == ChallengeFigure(big: "47.6", small: "km"))
        #expect(Self.figure(number, reach(268, 400, "km")) == ChallengeFigure(big: "268", small: "of 400 km"))
        #expect(Self.figure(B.json(#"{"substrate":"time","goal":{"cadence":{"frequency":"daily"}}}"#), GoalStatus(type: "streak", current: 2))
            == ChallengeFigure(big: "2", small: "days in a row", compact: "in a row"))
        #expect(Self.figure(B.json(#"{"goal":{"cadence":{"frequency":"weekly"}}}"#), GoalStatus(type: "streak", current: 1))
            == ChallengeFigure(big: "1", small: "week in a row", compact: "in a row"))
        #expect(Self.figure([:], GoalStatus(type: "streak", current: 3, unit: "days")) == ChallengeFigure(big: "3", small: "days"))
        #expect(Self.figure(time, reach(3960)) == ChallengeFigure(big: "1h 06m", small: ""))
        #expect(Self.figure(time, GoalStatus(type: "limit", current: 3600, target: 7200)) == ChallengeFigure(big: "1h", small: "of 2h"))
        #expect(Self.figure(number, reach(1234.5678, 0, "ml")) == ChallengeFigure(big: "1,234.568", small: "ml"))
        #expect(Self.figure(number, reach(nil)) == ChallengeFigure(big: "0", small: ""))
        #expect(Self.figure([:], nil) == nil && Self.figure([:], GoalStatus(current: 2, indeterminate: true)) == nil)
        #expect(G.figureText(ChallengeFigure(big: "3rd", small: "of 6")) == "3rd of 6" && G.figureText(nil) == "")
        #expect(G.figureText(ChallengeFigure(big: "3", small: "")) == "3")
        // One whose column went private is indeterminate, and reads nothing (P8.3).
        let stopped = GoalStatus(type: "reach", indeterminate: true, stopped: ChallengeCountProblem(key: "hr", label: "Heart rate"))
        #expect(Self.figure(["substrate": "dataset"], stopped) == nil && G.figureText(Self.figure([:], stopped)) == "")
    }

    @Test func measured() {
        let status = GoalStatus(type: "reach", current: 14100, target: 100_000, unit: "m")
        func value(_ goal: JSONValue, _ template: JSONObject = B.baseKm) -> JSONObject {
            ["substrate": "number", "goal": goal, "template": .object(template)]
        }
        let sum: JSONValue = ["type": "reach", "aggregation": "sum", "targetValue": 100_000_000]
        #expect(Self.figure(value(sum), status) == ChallengeFigure(big: "14.10", small: "of 100 km"))
        var open = status
        open.target = nil
        #expect(Self.figure(value(["type": "reach", "aggregation": "sum"]), open) == ChallengeFigure(big: "14.10", small: "km"))
        // A template has no owner, so a pin on it is no one's.
        #expect(Self.figure(value(sum, B.baseKm.merging(["unitOverride": "mi"]) { $1 }), status) == ChallengeFigure(big: "14.10", small: "of 100 km"))
        let miles = Self.figure(value(sum), status, B.imperial)
        #expect(miles == ChallengeFigure(big: "8.76", small: "of 62.14 mi") && G.figureText(miles) == "8.76 of 62.14 mi")
        #expect(Self.figure(value(["type": "streak", "cadence": ["frequency": "daily"]]), GoalStatus(type: "streak", current: 2))
            == ChallengeFigure(big: "2", small: "days in a row", compact: "in a row"))
        #expect(Self.figure(value(sum, ["inputMethod": "value", "unit": "km", "scale": 1]), GoalStatus(type: "reach", current: 47.6, target: 100, unit: "km"))
            == ChallengeFigure(big: "47.6", small: "of 100 km"))
    }

    /// A workout's distance drops its trailing zeros, the figure as the target.
    @Test func workoutDistance() {
        func figure(_ current: Double, _ viewer: UnitsViewer = B.metric) -> ChallengeFigure? {
            Self.figure(ChallengeReadingsTests.run.raw, GoalStatus(type: "reach", current: current, target: 20000, unit: "m"), viewer)
        }
        #expect(figure(14100) == ChallengeFigure(big: "14.1", small: "of 20 km") && figure(10000)?.big == "10" && figure(0)?.big == "0")
        #expect(figure(14100, B.imperial) == ChallengeFigure(big: "8.76", small: "of 12.43 mi"))
    }
}
