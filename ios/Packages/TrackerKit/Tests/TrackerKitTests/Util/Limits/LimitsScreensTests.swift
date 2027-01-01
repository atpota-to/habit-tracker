// What each screen makes of a free limit (D-43; docs/ios/port/
// 00-conventions.md §7, C-304): a tracker past it, and the places a tracker
// would be made with no room (`scripts/check-limits.mjs`, "what each surface
// makes of a tracker past the limit"; New area, first run, a new challenge and
// Join). `LimitsTests` has the rules and the words.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct LimitsScreensTests {
    static let water = tracker("water", ["name": "Water", "inputMethod": "counter", "unit": "glasses", "scale": 0, "visibility": "public"])
    static let full = LimitsRoom(limits: FreeLimits(trackers: 10, boards: 1), trackers: 0)
    static let one = LimitsRoom(limits: FreeLimits(trackers: 10, boards: 1), trackers: 1)
    static let archiveOne = "You can keep 10 active trackers without supporting the app. Archive one to make room."

    private static func tracker(_ rkey: String, _ value: JSONObject) -> TrackerRef { PageBench.record("number", rkey, value, did: PageBench.me) }
    private static func over(_ t: TrackerRef) -> TrackerRef {
        var t = t
        t.overLimit = 10
        return t
    }

    // MARK: A tracker past it

    @Test func itsPageAndItsRow() throws {
        let past = Self.over(Self.water)
        #expect(past.isReadOnly && !Self.water.isReadOnly)
        let foot = PageBench.metric.foot(past, []), usual = PageBench.metric.foot(Self.water, [])
        #expect(foot.main?.kind == .support && foot.main?.label == "Support the app" && foot.quick == nil)
        #expect(foot.reason == LimitsWords.readOnly(10))
        #expect(usual.main?.kind != .support && usual.reason.isEmpty)
        #expect(BoardTilesPaceTests.tile(past, []).meta == "Read only" && BoardTilesPaceTests.tile(Self.water, []).meta != "Read only")
        // Archived says so, whatever the limit.
        var archived = past
        archived.value["archivedAt"] = "2026-10-01T08:00:00.000Z"
        #expect(PageBench.metric.foot(archived, []).main?.kind == .unarchive)
    }

    @Test func appleHealthWaitsForIt() {
        var facts = HealthTrackerFacts(uri: "at://x", name: "Steps", pastLimit: true, repo: .publicRepo)
        #expect(facts.pausedFor == .pastLimit)
        facts.archived = true
        #expect(facts.pausedFor == .archived)
        #expect(HealthTrackerFacts(uri: "at://x", name: "Steps", repo: .publicRepo).pausedFor == nil)
        // Kept on the device by name, so a new reason goes last.
        #expect(HoldReason.allCases.last == .pastLimit)
    }

    // MARK: Making more than there is room for

    @Test func aNewAreasTrackers() throws {
        var s = NewAreaDraft()
        s.from = .template("farmer")
        #expect(s.over(Self.full) == nil, "nothing is picked yet")
        let eggs = AreasFixture.tracker(.number, "3ke", "Eggs")
        #expect(s.press(trackers: [eggs], room: Self.one) == .moved(.back))
        // The rows ticked: the farm's starter three, and the one it has.
        let new = s.rows.filter { $0.existing == nil && $0.checked }
        try #require(new.count > 1 && new.count == s.rows.filter(\.checked).count - 1, "the one it has takes no room")
        #expect(s.over(Self.one) == "You picked \(new.count) new trackers. You can add 1 more tracker without supporting the app.")
        #expect(s.press(trackers: [eggs], room: Self.one) == .stopped(.trackers) && !s.isMaking)
        for row in new.dropFirst() { s.tick(row.presetId, false) }
        #expect(s.over(Self.one) == nil)
        guard case .make = s.press(trackers: [AreasFixture.water], room: Self.one) else { return #expect(Bool(false)) }
        // An empty one makes none.
        var empty = NewAreaDraft()
        _ = empty.press(trackers: [])
        empty.name = "Body"
        #expect(empty.press(trackers: [], room: Self.full) == .make(.create(name: "Body")))
    }

    @Test func firstRunsIdeas() {
        let trackers = [FirstRunStateTests.tracker("Water", "w")]
        var s = FirstRunStateTests.begin(FirstRunState.Reading(trackers: trackers, room: Self.one), FirstRunStateTests.replay, picks: "water", "running", "reading")
        #expect(s.pickNote.isEmpty)
        #expect(!s.next() && s.step == .ideas)
        #expect(s.pickNote == "You picked 2 new trackers. You can add 1 more tracker without supporting the app.")
        // It stays until enough are put back.
        s.pick(FirstRunStateTests.idea("mood"), true)
        #expect(s.pickNote.hasPrefix("You picked 3 new trackers."))
        s.pick(FirstRunStateTests.idea("mood"), false)
        s.pick(FirstRunStateTests.idea("reading"), false)
        #expect(s.pickNote.isEmpty)
        #expect(s.next() && s.step != .ideas)
    }

    // MARK: Challenges

    @Test func takingPartInYourOwn() throws {
        typealias N = NewChallengeStateTests
        let challenge = ChallengeRef(uri: "at://\(N.me)/\(TrackerCollection.challenge.nsid)/c", rkey: "c", collection: TrackerCollection.challenge.nsid, value: [:])
        // One of yours counts as it is, and takes no room.
        let mine = N.atWho()
        #expect(mine.who(trackers: N.trackers, room: Self.full).takePartRefusal == nil)
        #expect(mine.part(in: challenge, trackers: N.trackers, room: Self.full) != nil)
        // One from a space would be a new one.
        let copy = N.atWho(N.pulse)
        #expect(copy.who(trackers: N.trackers, room: Self.full).takePartRefusal == Self.archiveOne)
        #expect(copy.part(in: challenge, trackers: N.trackers, room: Self.full) == nil)
        #expect(copy.who(trackers: N.trackers, room: Self.one).takePartRefusal == nil)
        #expect(copy.part(in: challenge, trackers: N.trackers, room: Self.one) != nil)
    }

    @Test func joiningWithNoRoomForACopy() {
        typealias J = ChallengeSheetsTests
        var model = J.model
        model.copyRefusal = Self.archiveOne
        var s = JoinChallengeState(model)
        #expect(!s.isRefused(model), "one of yours can still count")
        s.choose(JoinModel.copyValue)
        let refused = s.join(model, inSpace: false)
        #expect(s.isRefused(model) && refused == nil && !s.busy)
        s.choose(J.run.uri)
        #expect(s.join(model, inSpace: false) == .bind(tracker: J.run.uri, copiesHealth: false))
    }

    @Test func theChallengesPage() {
        typealias P = ChallengePageTests
        let past = Self.over(P.run)
        let f = P.facts(tracker: past, reason: LimitsWords.readOnly(10), kind: "support")
        #expect(P.notes(f).first == LimitsWords.readOnly(10, name: past.value["name"]?.stringValue))
        #expect(!P.notes(P.facts()).contains { $0.contains("read only") })
        #expect(P.foot(f).main)
    }

    // MARK: The Support sheet

    @Test func whatThereIsWithoutIt() {
        let now = Date(timeIntervalSince1970: 1_792_454_400)
        func sheet(_ reading: SupportReading?, _ sample: SupportSample = .offer) -> SupportSheetContent {
            var i = SupportInputs(sample, now: now)
            i.reading = reading
            return SupportSheetModel.resolve(i, now: now) { _ in "Monday 26 October" }
        }
        let limits = FreeLimits(trackers: 10, boards: 1)
        let offer = sheet(SupportReading(limits: limits))
        #expect(offer.without == "Without it you can keep 10 active trackers and 1 custom board.")
        #expect(offer.description == LimitsWords.pitch(limits) && offer.reading == nil)
        #expect(sheet(nil).without == nil && sheet(nil).description == SupportWords.pitch, "with no limits it is as it was")
        #expect(sheet(SupportReading(limits: limits, active: true), .active).without == nil)
        // Ended lately: one line says it, and what follows from when.
        let ended = sheet(SupportReading(limits: limits, endedAt: "2026-10-12T08:00:00.000Z"), .ended)
        #expect(ended.without == "Your support has ended. From Monday 26 October you can keep 10 active trackers and 1 custom board, and the rest will be read only.")
        #expect(ended.reading == nil)
    }
}
