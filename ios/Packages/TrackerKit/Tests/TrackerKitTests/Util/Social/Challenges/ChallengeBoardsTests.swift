// A challenge's board put together: `src/hooks/useChallengeBoard.js`,
// `useChallengeStandings.js`, `useChallengePeople.js`,
// `useChallengeDiscovery.js`, `useSpaceLeaderboard.js`
// (docs/ios/port/13-screens-social-you.md §7.3, §20.1).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ChallengeBoardsTests {
    typealias B = GroupsBench
    typealias Person = ChallengeStandings.Person

    static let me = B.ME, mira = "did:plc:mira", sam = "did:plc:sam"
    /// A list's streak, which the board scores by days logged.
    static let notes = B.challenge(["name": "Write every day", "substrate": "list", "goal": ["type": "streak", "cadence": ["frequency": "daily"]],
                                    "template": ["inputMethod": "note"]], uri: "at://\(B.ME)/\(B.NS).challenge/3notes")
    static func person(_ did: String, _ name: String, _ current: Double?) -> Person { Person(did: did, handle: "", name: name, current: current) }
    static func reading(_ rows: [Person], answered: Bool = true, failed: Bool = false) -> ChallengeStandings.Reading {
        var r = ChallengeStandings.Reading()
        r.land(rows, answered: answered, failed: failed)
        return r
    }
    static let status = GoalStatus(type: "reach", progress: 0, current: 47.6, target: 0, unit: "km")

    static func open(_ r: ChallengeStandings.Reading, _ c: ChallengeRef = B.autumn, blocked: Set<String> = [], joined: Bool = true, counted: Bool = true) -> ChallengeBoard {
        ChallengeBoard.open(c.challenge, r, measure: Groups.boardMeasure(c.challenge), blocked: blocked, myDid: me, joined: joined,
                            counted: counted, status: joined ? status : nil, entries: joined ? [] : nil, now: B.NOW, cal: B.cal)
    }

    // MARK: A public board

    /// Your row is this device's word, where the view may not have caught up.
    @Test func yourOwnRowIsFresh() {
        let board = Self.open(Self.reading([Self.person(Self.mira, "Mira", 60), Self.person(Self.me, "Alex", 12)]))
        #expect(board.kind == .public && board.answered && board.ranked.map(\.did) == [Self.mira, Self.me] && board.ranked.map(\.rank) == [1, 2])
        #expect(board.you?.current == 47.6 && board.you?.name == "Alex")
        // Not in the view yet: added.
        let added = Self.open(Self.reading([Self.person(Self.mira, "Mira", 20)]))
        #expect(added.ranked.map(\.did) == [Self.me, Self.mira] && added.you?.name == "You")
        // Not joined, or not counted: never added.
        #expect(Self.open(Self.reading([Self.person(Self.mira, "Mira", 20)]), joined: false).you == nil)
        #expect(Self.open(Self.reading([Self.person(Self.mira, "Mira", 20)]), counted: false).you == nil)
    }

    /// Past the ones read, your row says where the whole board has you; someone
    /// you blocked among them is counted out of both.
    @Test func aBoardLongerThanOneRead() {
        var r = ChallengeStandings.Reading()
        r.land([Self.person(Self.mira, "Mira", 300), Self.person("did:plc:x", "X", 200), Self.person(Self.me, "Alex", 40)], of: 512, place: 347,
               answered: true, failed: false)
        #expect(Self.open(r).you?.rank == 347 && Self.open(r).you?.of == 512 && Self.open(r).you?.current == 47.6)
        let without = Self.open(r, blocked: ["did:plc:x"])
        #expect(without.you?.rank == 346 && without.you?.of == 511 && without.ranked.count == 2)
    }

    /// With nobody on it there is no board, and your own figure stands.
    @Test func nobodyOnIt() {
        let empty = Self.open(Self.reading([]))
        #expect(empty.kind == .own && empty.ranked.isEmpty && empty.answered && empty.status == Self.status && empty.measure == .total)
        let failed = Self.open(Self.reading([], answered: false, failed: true))
        #expect(failed.kind == .own && failed.failed && !failed.answered)
        let blocked = Self.open(Self.reading([Self.person(Self.mira, "Mira", 20)]), blocked: [Self.mira])
        #expect(blocked.kind == .own && blocked.ranked.isEmpty, "someone blocked never ranks, and you alone make no board")
    }

    @Test func whetherItReads() {
        #expect(ChallengeStandings.reads(B.autumn, configured: true) == .total && ChallengeStandings.reads(Self.notes, configured: true) == .days)
        #expect(ChallengeStandings.reads(B.reading, configured: true) == nil, "the view scores no time")
        #expect(ChallengeStandings.reads(B.autumn, configured: false) == nil && ChallengeStandings.reads(B.autumn, enabled: false, configured: true) == nil)
        let group = B.with(B.autumn, [:], uri: "\(B.GROUP)/\(B.ME)/\(B.NS).challenge/c1")
        #expect(ChallengeStandings.reads(group, configured: true) == nil, "nothing in a space reaches the AppView")
        #expect(ChallengeStandings.reads(nil, configured: true) == nil && ChallengeStandings.reads(B.with(B.autumn, [:], uri: ""), configured: true) == nil)
        #expect(ChallengePeople.reads(B.autumn, configured: true) && !ChallengePeople.reads(group, configured: true) && !ChallengePeople.reads(B.autumn, enabled: false, configured: true))
        #expect(ChallengeDiscovery.reads(enabled: true, configured: true) && !ChallengeDiscovery.reads(enabled: false, configured: true))
    }

    /// The view's scaled whole number, read by the template's scale; the days
    /// for a streak; a time total in its seconds.
    @Test func aRowsFigure() {
        let row = StandingRow(participantDid: Self.mira, participantHandle: "mira.test", total: 476, daysLogged: 9)
        #expect(ChallengeStandings.standingValue(row, B.autumn.challenge) == 47.6 && ChallengeStandings.standingValue(row, Self.notes.challenge) == 9)
        #expect(ChallengeStandings.standingValue(StandingRow(participantDid: "x", total: 47_600_000), B.measuredAutumn.challenge) == 47_600, "metres, the base unit")
        let time = B.value(#"{"substrate":"time","goal":{"type":"reach","aggregation":"sum","targetValue":36000},"template":{"inputMethod":"clock"},"startDate":"2026-10-01","endDate":"2026-10-31"}"#)
        #expect(ChallengeStandings.standingValue(row, time) == 476)
        #expect(ChallengeStandings.standingValue(nil, B.autumn.challenge) == nil && ChallengeStandings.standingValue(StandingRow(participantDid: "x"), B.autumn.challenge) == 0)
    }

    @Test func whoIsBehindARow() {
        let rows = [StandingRow(participantDid: Self.mira, participantHandle: "old.test", total: 10), StandingRow(participantDid: Self.sam, participantHandle: "sam.test", total: 5),
                    StandingRow(participantDid: "did:plc:x", total: 1)]
        let people = ChallengeStandings.people(rows, profiles: OrderedProfiles([BskyProfile(did: Self.mira, handle: "mira.test", displayName: "Mira Okafor")]), B.autumn.challenge)
        #expect(people == [Person(did: Self.mira, handle: "mira.test", name: "Mira Okafor", current: 1), Person(did: Self.sam, handle: "sam.test", name: "sam.test", current: 0.5),
                           Person(did: "did:plc:x", handle: "", name: "Someone", current: 0.1)])
    }

    @Test func aReadingKeepsItsLastWordWhileItReads() {
        var r = Self.reading([Self.person(Self.mira, "Mira", 1)])
        r.begin()
        #expect(r.loading && r.answered && r.rows.count == 1 && r.marksLive)
        r.land([], answered: false, failed: true)
        #expect(!r.loading && r.failed && !r.answered && r.rows.isEmpty && !r.marksLive && r.readsAgain(online: true) && !r.readsAgain(online: false))
        #expect(!ChallengeStandings.Reading().readsAgain(online: true))
    }

    /// The answer for one challenge says nothing about another.
    @Test func howManyAreInIt() {
        var r = ChallengePeople.Reading()
        #expect(r.of("at://a", on: true) == .init())
        r.land("at://a", count: 6, answered: true, failed: false)
        #expect(r.of("at://a", on: true) == .init(count: 6, answered: true) && r.of("at://b", on: true) == .init() && r.of("at://a", on: false) == .init() && r.of(nil, on: true) == .init())
        #expect(ChallengePeople.marksLive(1) && !ChallengePeople.marksLive(0) && !ChallengePeople.marksLive(nil))
    }

    @Test func discovering() {
        typealias Ask = ChallengeDiscovery.Ask
        #expect(Ask(exclude: ["at://b", nil, "at://a", "", "at://b"], blocked: ["y", "x"]) == Ask(exclude: ["at://a", "at://b"], blocked: ["x", "y"]), "order alone asks for nothing new")
        #expect(Ask(exclude: ["at://a"]) != Ask() && Ask().limit == 6 && Ask(viewerDid: "me") != Ask())
        var r = ChallengeDiscovery.Reading(on: true)
        #expect(r.loading && !ChallengeDiscovery.Reading(on: false).loading)
        r.land([OpenChallenge(uri: "at://a", did: Self.mira, value: [:])], answered: true, failed: false)
        #expect(!r.loading && r.answered && r.items.count == 1)
    }

    // MARK: A group's board

    static let uri = "\(B.GROUP)/\(B.ME)/\(B.NS).challenge/c1"
    static let groupChallenge = B.with(B.autumn, [:], uri: uri)

    static func tracker(_ did: String) -> SpaceReadRecord {
        SpaceReadRecord(did: did, collection: "\(B.NS).number", rkey: "run", uri: "\(B.GROUP)/\(did)/\(B.NS).number/run",
                        value: ["name": "Run", "inputMethod": "value", "unit": "km", "scale": 1])
    }
    static func place(_ did: String, _ name: String, in challenge: String = uri) -> SpaceReadRecord {
        SpaceReadRecord(did: did, collection: "\(B.NS).challengeParticipant", rkey: "p", uri: "\(B.GROUP)/\(did)/\(B.NS).challengeParticipant/p",
                        value: ["challenge": .string(challenge), "tracker": .string(tracker(did).uri), "displayName": .string(name)])
    }
    static func entry(_ did: String, _ rkey: String, _ value: Int, on day: String = "2026-10-05") -> SpaceReadRecord {
        SpaceReadRecord(did: did, collection: "\(B.NS).entry", rkey: rkey, uri: "\(B.GROUP)/\(did)/\(B.NS).entry/\(rkey)",
                        value: ["tracker": .string(tracker(did).uri), "trackerKind": "number", "value": .int(value), "date": .string("\(day)T12:00:00.000Z"), "createdAt": .string("\(day)T12:00:00.000Z")])
    }
    static let field = SpaceChallengeField(
        participants: [place(mira, "Mira"), place(sam, "Sam"), place(me, "Alex"), place("did:plc:other", "Elsewhere", in: "at://else")],
        trackers: [tracker(mira), tracker(sam), tracker(me)],
        entriesByTracker: [tracker(mira).uri: [entry(mira, "a", 300), entry(mira, "b", 100), entry(mira, "before", 900, on: "2026-09-20")], tracker(me).uri: [entry(me, "a", 50)]])

    static func mine(_ entries: [EntryRef]) -> GroupBoard.Place {
        .in(GroupBoard.Mine(did: me, participation: record(place(me, "Alex")), tracker: record(tracker(me)), entries: entries))
    }
    static func record(_ r: SpaceReadRecord) -> RepoRecord { RepoRecord(uri: r.uri, rkey: r.rkey, collection: r.collection, value: r.value?.objectValue ?? [:]) }
    static func ranked(_ place: GroupBoard.Place) -> [RankedRow] {
        GroupBoard.ranked(field, groupChallenge, place: place, myDid: me, now: B.NOW, engine: B.engine)
    }

    @Test func everyoneInTheGroup() {
        let rows = Self.ranked(.field)
        #expect(rows.map(\.name) == ["Mira", "Alex", "Sam"] && rows.map(\.current) == [40, 5, 0], "only this challenge's, inside its window")
        #expect(rows.map(\.you) == [false, true, false] && rows.first?.trackerUri == Self.tracker(Self.mira).uri)
        #expect(GroupBoard.ranked(nil, Self.groupChallenge, place: .field, myDid: Self.me, now: B.NOW, engine: B.engine).isEmpty)
    }

    /// Once the store has loaded, your place and your logs are this device's.
    @Test func yourPlaceIsTheStores() {
        let rows = Self.ranked(Self.mine([Self.record(Self.entry(Self.me, "a", 50)), Self.record(Self.entry(Self.me, "b", 500))]))
        #expect(rows.map(\.name) == ["Alex", "Mira", "Sam"] && rows.first?.current == 55 && rows.first?.you == true)
        #expect(Self.ranked(.out(did: Self.me)).map(\.name) == ["Mira", "Sam"], "left: off the board at once")
    }

    /// Your own change asks for the field again once it is up; the store's
    /// arrival is no change.
    @Test func whenTheFieldIsReadAgain() {
        let before = Self.mine([Self.record(Self.entry(Self.me, "a", 50))])
        let after = Self.mine([Self.record(Self.entry(Self.me, "a", 50)), Self.record(Self.entry(Self.me, "b", 50, on: "2026-10-06"))])
        #expect(GroupBoard.Place.field.signature.isEmpty && GroupBoard.Place.out(did: Self.me).signature == "out")
        #expect(before.signature.hasSuffix(" 1 2026-10-05T12:00:00.000Z") && after.signature.hasSuffix(" 2 2026-10-06T12:00:00.000Z"))
        var edited = Self.record(Self.entry(Self.me, "a", 50))
        edited.value["updatedAt"] = "2026-10-18T09:00:00.000Z"
        #expect(Self.mine([edited]).signature.hasSuffix(" 1 2026-10-18T09:00:00.000Z"))

        var r = GroupBoard.Reading()
        func asks(_ r: inout GroupBoard.Reading, _ place: GroupBoard.Place, online: Bool = true, pending: Int = 0, syncing: Bool = false) -> Bool {
            r.wantsAgain(place, online: online, pending: pending, syncing: syncing)
        }
        let unread = asks(&r, before)
        #expect(!unread)
        r.begin(.field)
        r.land(Self.field)
        let arrived = asks(&r, before), same = asks(&r, before)
        #expect(!arrived && !same && r.readWith == before.signature)
        let queued = asks(&r, after, pending: 1), syncing = asks(&r, after, syncing: true), offline = asks(&r, after, online: false), up = asks(&r, after)
        #expect(!queued && !syncing && !offline && up)
        r.begin(after)
        let read = asks(&r, after)
        #expect(!read && r.loading && r.field != nil, "the last field stays while it reads")
        #expect(GroupBoard.settle == .milliseconds(700))
    }

    @Test func aGroupReadThatFails() {
        var r = GroupBoard.Reading()
        r.begin(.field)
        r.land(SpaceChallengeField(partial: true))
        #expect(r.partial && !r.failed)
        r.begin(.field)
        r.fail()
        #expect(r.failed && !r.loading && r.partial && r.field != nil)
        let board = ChallengeBoard.group(r, ranked: Self.ranked(.field), status: Self.status)
        #expect(board.kind == .group && board.failed && board.partial && !board.answered && board.measure == nil && board.you?.name == "Alex")
    }
}
