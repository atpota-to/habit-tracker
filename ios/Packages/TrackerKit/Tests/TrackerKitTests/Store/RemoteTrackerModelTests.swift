// 12-screens-trackers.md §9: someone else's tracker over a fake network: its
// record, a block either way, its tiles from what others may read, a copy of
// your own, and one in a space.

import Foundation
import Testing
@testable import TrackerKit

private let me = StoreVectors.me, mira = "did:plc:mira"
private let run = "at://did:plc:mira/app.ethogram.number/run"
private let crew = StoreVectors.group, crewKm = "\(StoreVectors.group)/did:plc:mira/app.ethogram.number/km"
private let blocks = "trackerapp_block_edges", record = "com.atproto.repo.getRecord", list = "com.atproto.repo.listRecords"

@MainActor struct RemoteTrackerModelTests {
    private static let value: JSONObject = [
        "$type": "app.ethogram.number", "name": "Run", "inputMethod": "value", "unit": "km", "createdAt": "2026-10-01T10:00:00.000Z",
        "goal": ["type": "reach", "aggregation": "sum", "targetValue": 25, "cadence": ["frequency": "weekly"]],
        "metrics": [["key": "month", "label": "This month", "basis": "value", "aggregation": "sum", "period": "month"]],
    ]

    private func world(dark: Bool = false) async throws -> SocialWorld {
        let social = try await SocialWorld(dark: dark, now: "2026-10-18T20:20:00.000Z", timeZone: "UTC")
        social.net.put(mira, .number, "run", Self.value)
        social.net.put(mira, .entry, "a", ["tracker": .string(run), "date": "2026-10-18", "value": 8, "createdAt": "2026-10-18T10:00:00.000Z"])
        social.net.answer("app.bsky.actor.getProfiles") { _ in
            ["profiles": [["did": .string(mira), "handle": "mira.test", "displayName": "Mira Okafor"]]]
        }
        return social
    }

    private func signedIn() async throws -> SocialWorld {
        let social = try await world()
        await social.world.signIn()
        return social
    }

    private func shown(_ page: RemoteTrackerModel) -> TrackerRef? { if case .page(let tracker) = page.state { tracker } else { nil } }
    private func why(_ page: RemoteTrackerModel) -> MissingRecord? { if case .missing(let record, _) = page.state { record } else { nil } }

    // MARK: A public one

    @Test func itsPage() async throws {
        let social = try await signedIn(), page = RemoteTrackerModel(social.cx, uri: run), gate = social.net.hold(list)
        #expect(page.state == .loading && page.did == mira && page.space == nil)
        page.start()
        await social.until { shown(page) != nil && gate.waiting > 0 && page.person.name != nil }
        let tracker = try #require(shown(page)), now = social.cx.clock.now()
        #expect(page.name(of: tracker) == "Run" && page.eyebrow == "Someone else's tracker" && !page.isMine)
        #expect(page.goal(of: tracker, now: now) == "25 km a week")
        // Its tiles wait for the entries.
        #expect(page.tilesHold == .loading && page.tiles(of: tracker, now: now).map(\.pending) == [true])
        gate.open()
        await social.until { page.tilesHold == nil }
        #expect(page.tiles(of: tracker, now: now).map(\.reading) == ["8 km"])
        let target = try #require(page.reportTarget(tracker))
        #expect(target.type == "tracker" && target.uri == run && target.name == "Mira Okafor" && target.handle == "mira.test" && target.label == "Run")
        page.stop()
    }

    /// Only a record with a metric it may show asks for the entries.
    @Test func noMetricsNoRead() async throws {
        let social = try await signedIn()
        var plain = Self.value
        plain["metrics"] = nil
        plain["name"] = nil
        social.net.put(mira, .number, "run", plain)
        let page = RemoteTrackerModel(social.cx, uri: run)
        page.start()
        await social.until { shown(page) != nil }
        await social.settle()
        let tracker = try #require(shown(page))
        #expect(social.net.asked(list).allSatisfy { !$0.contains(mira) } && page.tilesHold == nil)
        #expect(page.tiles(of: tracker, now: social.cx.clock.now()).isEmpty && page.name(of: tracker) == "Untitled")
        page.stop()
    }

    @Test func oneThatDidntLoadIsAskedAgain() async throws {
        let social = try await signedIn()
        social.net.fail(record)
        let page = RemoteTrackerModel(social.cx, uri: run)
        page.start()
        await social.until { page.state == .missing(.someoneElses(.failed), .record) }
        let gate = social.net.hold(record)
        page.retry(.record)
        await social.until { page.isBusy(.record) && gate.waiting > 0 }
        #expect(page.state == .missing(.someoneElses(.failed), .record) && !page.isBusy(.blocks))
        social.net.mend(record)
        gate.open()
        await social.until { shown(page) != nil }
        // A blip leaves it; an answer without it takes it away.
        social.net.release(record)
        social.net.fail(record)
        page.retry(.record)
        await social.settle()
        #expect(shown(page) != nil && !page.isBusy(.record))
        social.net.mend(record)
        social.net.put(mira, .number, "run", nil)
        page.retry(.record)
        await social.until { page.state == .missing(.someoneElses(.missing), nil) }
        page.stop()
    }

    @Test func offline() async throws {
        let social = try await signedIn()
        await social.set(online: false)
        let page = RemoteTrackerModel(social.cx, uri: run)
        page.start()
        #expect(page.state == .missing(.someoneElses(.offline), nil))
        await social.set(online: true)
        await social.until { shown(page) != nil }
        // What was read stays.
        await social.set(online: false)
        #expect(shown(page) != nil)
        page.stop()
    }

    @Test func anAddressThatNamesNothing() async throws {
        let social = try await signedIn(), page = RemoteTrackerModel(social.cx, uri: "at://did:plc:mira")
        page.start()
        #expect(page.state == .missing(.someoneElses(.missing), nil))
        page.stop()
    }

    // MARK: A block

    @Test func aBlockEitherWay() async throws {
        let social = try await signedIn(), page = RemoteTrackerModel(social.cx, uri: run)
        page.start()
        await social.until { shown(page) != nil && page.tilesHold == nil && page.person.name != nil }
        social.store.blockUser(mira)
        #expect(page.state == .blockedByYou(who: "Mira Okafor"))
        page.unblock()
        #expect(shown(page) != nil && social.cx.toasts.toasts.isEmpty)
        // One Bluesky still has is said to be undone only here (D-36).
        await social.store.setBskyGraph(follows: false, blocks: true, read: .init(blocks: [mira], here: [mira]))
        #expect(page.state == .blockedByYou(who: "Mira Okafor"))
        page.unblock()
        #expect(shown(page) != nil)
        #expect(social.cx.toasts.toasts.map(\.message) == ["Unblocked Mira Okafor here. You still block them on Bluesky."])
        page.stop()

        // They blocked you: nothing of theirs is shown, or read.
        let theirs = try await signedIn()
        theirs.net.rows(blocks, [["did": .string(mira), "subject_did": .string(me)]])
        let hidden = RemoteTrackerModel(theirs.cx, uri: run)
        hidden.start()
        await theirs.until { hidden.state == .blockedByThem }
        await theirs.settle()
        #expect(theirs.net.asked(list).allSatisfy { !$0.contains(mira) } && hidden.tilesHold == nil)
        hidden.stop()
    }

    /// Your own records didn't load, so only the AppView knows whom you blocked.
    @Test func aBlockOfYoursBeforeTheStoreHasThem() async throws {
        let social = try await world()
        social.world.services.fail { $0.reads(.block) ? StoreWorld.error(502) : nil }
        await social.world.signIn()
        #expect(social.store.ownRecords == .failed)
        social.net.rows(blocks, [["did": .string(me), "subject_did": .string(mira)]])
        let page = RemoteTrackerModel(social.cx, uri: run)
        page.start()
        await social.until { page.state != .loading && page.person.name != nil }
        #expect(page.state == .blockedByYou(who: "Mira Okafor"))
        #expect(social.net.asked(list).allSatisfy { !$0.contains(mira) })
        page.unblock()
        await social.until { shown(page) != nil }
        page.stop()
    }

    @Test func aBlockThatCantBeReadHoldsThePage() async throws {
        let social = try await signedIn(), page = RemoteTrackerModel(social.cx, uri: run), out = social.net.hold(blocks)
        page.start()
        await social.until { out.waiting > 0 && !social.net.asked(record).isEmpty }
        await social.settle()
        #expect(page.state == .loading && social.net.asked(list).allSatisfy { !$0.contains(mira) })
        social.net.fail(blocks)
        out.open()
        await social.until { page.state == .missing(.someoneElses(.blocksUnread(online: true)), .blocks) }
        await social.set(online: false)
        #expect(page.state == .missing(.someoneElses(.blocksUnread(online: false)), nil))
        social.net.mend(blocks)
        await social.set(online: true)
        await social.until { shown(page) != nil }
        #expect(!page.isBusy(.blocks))
        page.stop()
    }

    // MARK: The figures

    /// The preview account's own trackers, as someone else finds them on its
    /// host: its records, never its private parts.
    private func theirs(_ variant: String, _ names: [String], see: (String, TrackerRef, RemoteTrackerModel, Date) throws -> Void) async throws {
        let account = try PreviewRig.world(PreviewArguments(variant)), alex = try #require(account.did)
        let social = try await SocialWorld(now: "2026-10-18T19:20:00.000Z")
        await social.world.signIn()
        await social.store.savePreferences(["units": .set("metric")])
        let trackers = TrackerCollection.allCases.filter { $0.substrate != nil }.flatMap { account.services.records(did: alex, collection: $0.nsid) }
        for name in names {
            let theirs = try #require(trackers.first { $0.value["name"] == .string(name) }), uri = "at://\(mira)/\(theirs.collection)/\(theirs.rkey)"
            social.net.put(mira, try #require(theirs.trackerCollection), theirs.rkey, theirs.value)
            for entry in account.services.records(did: alex, collection: "app.ethogram.entry") where entry.value["tracker"] == .string(theirs.uri) {
                var value = entry.value
                value["tracker"] = .string(uri)
                social.net.put(mira, .entry, entry.rkey, value)
            }
            let page = RemoteTrackerModel(social.cx, uri: uri)
            page.start()
            await social.until { shown(page) != nil && page.tilesHold == nil }
            try see(name, #require(shown(page)), page, social.cx.clock.now())
            page.stop()
        }
    }

    private func line(_ tile: MetricTile) -> String { tile.note.isEmpty ? "\(tile.label) \(tile.reading)" : "\(tile.label) \(tile.reading) · \(tile.note)" }

    /// A workout has no head here, so every metric of it is a tile.
    @Test func aRunnersTiles() async throws {
        try await theirs("routes", ["Running"]) { _, tracker, page, now in
            #expect(page.tiles(of: tracker, now: now).map(line) == ["This week’s distance 27.5 km", "Pace this month 5:30 /km", "Longest run 21.1 km · All time", "Runs this week 4"])
            #expect(RemoteTrackerWords.whatItTracks(tracker) == "Runs")
        }
    }

    /// Off your profile still shows here; kept in their private space never does.
    @Test func nothingPrivateIsOnATile() async throws {
        try await theirs("private-fields", ["Ride"]) { _, tracker, page, now in
            let tiles = page.tiles(of: tracker, now: now)
            #expect(tiles.map { "\($0.label) \($0.reading)" } == ["This week’s distance 27.50 km", "Longest ride 44.30 km", "Speed 22.4 km/h", "Pace 2:37 /km", "Calories this week 613 kcal"])
            #expect(tiles.first?.note == "At least 60 km")
        }
    }

    /// Books and films read by how they are logged, and their copy is one of yours.
    @Test func aLibrary() async throws {
        try await theirs("library", ["Books", "Films"]) { name, tracker, page, now in
            #expect(RemoteTrackerWords.whatItTracks(tracker) == "An amount" && page.goal(of: tracker, now: now) == "No goal")
            let copy = RepoRecord(uri: "at://\(me)/\(tracker.collection)/c", rkey: "c", collection: tracker.collection, value: TrackerPage.foreignCopy(tracker.value))
            #expect(copy.value["connection"] == tracker.value["connection"] && Library.libraryOf(copy)?.rawValue == name.lowercased())
        }
    }

    // MARK: Track this too

    @Test func trackThisToo() async throws {
        let social = try await signedIn(), page = RemoteTrackerModel(social.cx, uri: run)
        page.start()
        await social.until { shown(page) != nil }
        let tracker = try #require(shown(page)), made = try #require(page.trackThisToo(tracker))
        #expect(page.asking(tracker) == nil)
        #expect(made.uri.hasPrefix("at://\(me)/app.ethogram.number/"))
        #expect(social.cx.toasts.toasts.map(\.message) == ["Run is in your trackers now."] && social.cx.toasts.isShowing(made.toast))
        let copy = try #require(social.store.trackers.first { $0.uri == made.uri })
        #expect(copy.value["source"] == ["uri": .string(run), "did": .string(mira)] && copy.value["visibility"] == .string(social.store.defaultVisibility.rawValue))
        #expect(copy.value["metrics"] == Self.value["metrics"] && social.store.entries(for: copy.uri).isEmpty)
        // A way to it now, and never a second.
        #expect(page.copying(tracker) == .have(copy) && page.trackThisToo(tracker) == nil && social.store.trackers.count == 1)
        page.stop()
    }

    /// Until yours are read, having no copy here proves nothing.
    @Test func itWaitsForYourOwn() async throws {
        let social = try await world()
        social.world.services.fail { $0.reads(.number) ? StoreWorld.error(502) : nil }
        await social.world.signIn()
        let page = RemoteTrackerModel(social.cx, uri: run)
        page.start()
        await social.until { shown(page) != nil }
        let tracker = try #require(shown(page)), said = "Couldn’t load your trackers, so whether you track this already isn’t known."
        #expect(page.copying(tracker) == .offer(note: said, waits: TrackThisToo.waits(.failed), isLoading: false))
        #expect(page.trackThisToo(tracker) == nil && social.store.trackers.isEmpty)
        #expect(social.cx.toasts.toasts.last?.message == said && social.cx.toasts.toasts.last?.kind == .info)
        page.stop()
    }

    // MARK: Signed out

    /// 12 §9.4: the same page with nothing that needs an account.
    @Test func aVisitor() async throws {
        let social = try await world(), page = RemoteTrackerModel(social.cx, uri: run), gate = social.net.hold("app.bsky.actor.getProfiles")
        page.start()
        await social.until { shown(page) != nil && page.tilesHold == nil }
        let tracker = try #require(shown(page))
        #expect(page.eyebrow == "Tracker")
        gate.open()
        await social.until { page.eyebrow == "Mira Okafor’s tracker" }
        #expect(page.copying(tracker) == .notOffered && page.reportTarget(tracker) == nil && page.trackThisToo(tracker) == nil)
        #expect(social.net.asked(blocks).isEmpty && page.tiles(of: tracker, now: social.cx.clock.now()).map(\.reading) == ["8 km"])
        page.stop()

        let kept = RemoteTrackerModel(social.cx, uri: crewKm)
        kept.start()
        #expect(why(kept) == .someoneElses(.space(.other, why: SpacesView.remoteSpaceWhy(.signedOut))))
        kept.stop()
    }

    // MARK: In a space

    private static let km: JSONObject = ["name": "Crew km", "inputMethod": "value", "unit": "km", "goal": ["type": "reach", "aggregation": "sum", "targetValue": 400],
                                         "metrics": value["metrics"]!]

    private func inCrew(_ rows: [JSONValue]) async throws -> SocialWorld {
        try await SocialWorld.inGroups([SocialWorld.Net.row(crew, me, .folder, "self", ["name": "Crew", "members": []])] + rows)
    }

    @Test func aMembersTracker() async throws {
        let social = try await inCrew([
            SocialWorld.Net.row(crew, mira, .number, "km", Self.km), SocialWorld.Net.row(crew, "did:plc:jonas", .number, "km", ["name": "Not this"]),
            SocialWorld.Net.row(crew, mira, .entry, "a", ["tracker": .string(crewKm), "date": "2026-10-18", "value": 48]),
        ])
        let page = RemoteTrackerModel(social.cx, uri: crewKm)
        page.start()
        await social.until { shown(page) != nil && page.tilesHold == nil && page.groupName != nil }
        let tracker = try #require(shown(page))
        #expect(page.group == crew && page.groupName == "Crew" && page.space == crew && page.name(of: tracker) == "Crew km")
        #expect(page.tiles(of: tracker, now: social.cx.clock.now()).map(\.reading) == ["48 km"] && social.net.asked(record).isEmpty)
        // Its copy stays in the group.
        let made = try #require(page.trackThisToo(tracker))
        let copy = try #require(social.store.trackers.first { $0.uri == made.uri })
        #expect(copy.spaceURI == crew && page.copying(tracker) == .have(copy))
        // A host that doesn't answer leaves what was read; one that answers without it doesn't.
        social.net.space([], partial: true)
        page.retry(.record)
        await social.settle()
        #expect(shown(page) != nil)
        social.net.space([])
        page.retry(.record)
        await social.until { why(page) == .someoneElses(.space(.other, why: SpacesView.remoteSpaceWhy(.missing))) }
        page.stop()
    }

    /// Why each can't be read, and which is asked for again.
    @Test func whyItCantBeRead() async throws {
        let social = try await inCrew([])
        func state(_ reason: RemoteSpaceReason, of uri: String = crewKm) async {
            let page = RemoteTrackerModel(social.cx, uri: uri)
            page.start()
            let want = RemoteTrackerPageTests.state(.space(reason), inSpace: true, online: social.cx.sync.online)
            await social.until { page.state == want }
            page.stop()
        }
        social.net.space([], partial: true)
        await state(.partial)
        social.net.refuse("read", (403, ["error": "Not a member of this space"]))
        await state(.refused)
        social.net.refuse("read", (401, ["error": "Session expired", "code": "FRONTEND_SESSION_INVALID"]))
        await state(.signin)
        social.net.refuse("read", nil)
        social.net.fail("read")
        await state(.error)
        // Nothing is asked of someone's own space.
        let asked = social.net.asked("read").count
        await state(.personal, of: "at://did:plc:mira/space/app.ethogram.personal/self/did:plc:mira/app.ethogram.number/x")
        #expect(social.net.asked("read").count == asked)
        await social.set(online: false)
        await state(.offline)
    }

    @Test func aReadThatFailedInASpaceIsAskedAgain() async throws {
        let social = try await inCrew([SocialWorld.Net.row(crew, mira, .number, "km", Self.km)]), page = RemoteTrackerModel(social.cx, uri: crewKm)
        social.net.fail("read")
        page.start()
        await social.until { why(page)?.why == .failed }
        let gate = social.net.hold("read")
        page.retry(.record)
        await social.until { page.isBusy(.record) && gate.waiting > 0 }
        #expect(why(page)?.why == .failed)
        social.net.mend("read")
        gate.open()
        await social.until { shown(page) != nil }
        // Another account never sees what this one read.
        await social.change(to: nil)
        #expect(shown(page) == nil)
        page.stop()
    }

    /// Spaces off here, and before it is known.
    @Test func whereSpacesDontWork() async throws {
        let social = try await signedIn(), page = RemoteTrackerModel(social.cx, uri: crewKm)
        social.world.spaces.status = .checking
        page.start()
        #expect(page.state == .loading)
        social.world.spaces.status = .unsupported
        await social.until { why(page) == .someoneElses(.space(.other, why: SpacesView.remoteSpaceWhy(.unsupported))) }
        page.stop()
    }
}
