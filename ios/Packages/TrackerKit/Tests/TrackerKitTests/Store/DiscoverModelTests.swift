// 13-screens-social-you.md §2.9 to §2.11, §9.2: Discover, whom you follow on
// Bluesky, finding people as you type, and the leaderboard.

import Foundation
import Testing
@testable import TrackerKit

private let me = StoreVectors.me, mira = "did:plc:mira", jonas = "did:plc:jonas"
private let discovery = "trackerapp_tracker_discovery", blocks = "trackerapp_block_records", levels = "trackerapp_levels"

@MainActor struct DiscoverModelTests {
    private func row(_ did: String, _ name: String, kind: String = "number", mode: String? = nil, saves: Int = 0) -> JSONValue {
        var record: JSONObject = ["name": .string(name)]
        if let mode { record["entryMode"] = .string(mode) }
        return ["uri": .string("at://\(did)/to.atpota.tracker.\(kind)/\(name)"), "did": .string(did), "handle": "h.test", "name": .string(name),
                "kind": .string(kind), "input_method": .string(kind == "dataset" ? "form" : "toggle"), "save_count": .int(saves),
                "created_at": "2026-10-01T08:00:00.000Z", "record": .object(record)]
    }

    // MARK: Discover

    @Test func otherPeoplesTrackers() async throws {
        let social = try await SocialWorld()
        social.net.rows(discovery, [row(mira, "Swim", saves: 3), row(me, "Mine", saves: 9), row(jonas, "Row", saves: 5), row("did:plc:c", "Walk", saves: 1)])
        social.net.rows(blocks, [["did": .string(jonas), "subject_did": .string(me)]])
        await social.world.signIn()
        social.store.blockUser("did:plc:c")
        let discover = DiscoverModel(social.cx)
        #expect(discover.status == .loading)
        discover.start()
        await social.until { discover.status == .ready && discover.items.count == 1 }
        #expect(discover.items.map(\.name) == ["Swim"] && !discover.hasMore && social.appView.live)
        discover.stop()
    }

    @Test func whichKind() async throws {
        let social = try await SocialWorld()
        social.net.rows(discovery, [row(mira, "Run", kind: "dataset", mode: "workout"), row(mira, "Lifts", kind: "dataset"), row(mira, "Swim")])
        let discover = DiscoverModel(social.cx)
        discover.start()
        await social.until { discover.items.count == 3 }
        discover.kind = "workout"
        // The ones held are told apart at once, and its substrate asked for.
        #expect(discover.items.map(\.name) == ["Run"])
        await social.settle()
        #expect(discover.items.map(\.name) == ["Run"] && social.net.asked(discovery).last?.contains("kind=eq.dataset") == true)
        discover.kind = "dataset"
        // The same question of the AppView: only what is shown changes.
        let asked = social.net.asked(discovery).count
        await social.settle()
        #expect(discover.items.map(\.name) == ["Lifts"] && social.net.asked(discovery).count == asked)
        discover.stop()
    }

    /// Back before the other kind's list has come: that answer is nobody's.
    @Test func aKindTakenBack() async throws {
        let social = try await SocialWorld()
        social.net.rows(discovery, [row(mira, "Swim"), row(mira, "Lifts", kind: "dataset")])
        let discover = DiscoverModel(social.cx)
        discover.start()
        await social.until { discover.items.count == 2 }
        let gate = social.net.hold(discovery)
        discover.kind = "dataset"
        await social.until { gate.waiting > 0 }
        discover.kind = "all"
        await social.settle()
        gate.open()
        await social.until { discover.status == .ready }
        await social.settle()
        #expect(discover.items.map(\.name) == ["Swim", "Lifts"])
        discover.stop()
    }

    /// The next account starts from nothing, and a list asked for the one left
    /// isn't its.
    @Test func anotherAccountsDiscover() async throws {
        let social = try await SocialWorld()
        social.net.rows(discovery, [row(mira, "Swim"), row(jonas, "Row")])
        await social.world.signIn()
        let discover = DiscoverModel(social.cx)
        discover.start()
        await social.until { discover.items.count == 2 }
        let gate = social.net.hold(discovery)
        discover.retry()
        await social.until { gate.waiting > 0 }
        await social.change(to: "did:plc:two")
        #expect(discover.items.isEmpty && discover.status == .loading)
        await social.settle()
        let asked = social.net.asked(discovery).count
        #expect(asked > 2)
        gate.open()
        await social.until { discover.items.count == 2 }
        await social.settle()
        #expect(social.net.asked(discovery).count == asked && discover.status == .ready)
        discover.stop()
    }

    @Test func theSearchWaitsForThePause() async throws {
        let social = try await SocialWorld()
        social.net.rows(discovery, [row(mira, "Swim"), row(mira, "Run")])
        let discover = DiscoverModel(social.cx)
        discover.start()
        await social.until { discover.items.count == 2 }
        discover.search = "sw"
        discover.search = "swi"
        #expect(discover.isSearching)
        social.world.timers.advance(ms: 299)
        await social.settle()
        #expect(social.net.asked(discovery).count == 1)
        social.world.timers.advance(ms: 1)
        await social.until { discover.items.count == 1 }
        #expect(!discover.isSearching && social.net.asked(discovery).count == 2 && social.net.asked(discovery)[1].contains("name=ilike."))
        // The same words with a space more ask nothing.
        discover.search = "swi "
        #expect(!discover.isSearching)
        discover.stop()
    }

    @Test func pagesOfSixty() async throws {
        let social = try await SocialWorld()
        social.net.rows(discovery, (0 ..< 70).map { row(mira, String(format: "t%02d", $0)) })
        let discover = DiscoverModel(social.cx)
        discover.start()
        await social.until { discover.items.count == 60 }
        #expect(discover.hasMore && !discover.isLoadingMore)
        discover.loadMore()
        #expect(discover.isLoadingMore && discover.items.count == 60)
        await social.until { discover.items.count == 70 }
        #expect(!discover.hasMore && !discover.isLoadingMore)
        // Another question starts at one page.
        discover.sort = .recent
        await social.until { discover.items.count == 60 }
        discover.stop()
    }

    @Test func whatItSaysWithNothingToShow() async throws {
        let dark = try await SocialWorld(dark: true)
        let none = DiscoverModel(dark.cx)
        none.start()
        #expect(none.status == .dark && none.items.isEmpty)
        none.stop()

        let social = try await SocialWorld()
        social.net.fail(discovery)
        let discover = DiscoverModel(social.cx)
        discover.start()
        await social.until { discover.status == .failed }
        social.net.mend(discovery)
        await social.set(online: false)
        await social.until { discover.status == .offline }
        social.net.rows(discovery, [row(mira, "Swim")])
        await social.set(online: true)
        await social.until { discover.status == .ready }
        // Offline afterwards, what it has stays; a question it hasn't asked can't be.
        await social.set(online: false)
        #expect(discover.status == .ready && discover.items.count == 1)
        discover.kind = "time"
        await social.until { discover.status == .offline }
        #expect(discover.items.isEmpty)
        discover.stop()
    }

    @Test func yoursMadeFromOne() async throws {
        let social = try await SocialWorld()
        await social.world.signIn()
        social.store.trackers = [StoreVectors.row("number", "swim", ["name": "Swim", "source": ["uri": "at://theirs", "did": .string(mira)]])]
        #expect(social.store.savedCopy(of: "at://theirs")?.rkey == "swim" && social.store.savedCopy(of: "at://other") == nil)
    }

    /// A page of someone's asks for them all at once, and gets what each asks for.
    @Test func everyCopyByItsSource() async throws {
        let social = try await SocialWorld()
        await social.world.signIn()
        social.store.trackers = [
            StoreVectors.row("number", "swim", ["name": "Swim", "source": ["uri": "at://theirs", "did": .string(mira)]]),
            StoreVectors.row("number", "again", ["name": "Swim", "source": ["uri": "at://theirs", "did": .string(mira)]]),
            StoreVectors.row("time", "read", ["name": "Reading", "source": ["uri": "at://hers"]]),
            StoreVectors.row("number", "own", ["name": "Run"]), StoreVectors.row("number", "odd", ["source": ["uri": ""]]),
        ]
        let copies = social.store.copiesBySource
        #expect(copies.mapValues(\.rkey) == ["at://theirs": "swim", "at://hers": "read"])
        for (source, copy) in copies { #expect(social.store.savedCopy(of: source)?.uri == copy.uri) }
    }

    // MARK: Whom you follow on Bluesky

    @Test func peopleYouFollowThere() async throws {
        let social = try await SocialWorld()
        social.net.answer("app.bsky.graph.getFollows") { _ in
            ["follows": [["did": .string(mira), "handle": "mira.test", "displayName": "Mira"], ["did": .string(jonas), "handle": "jonas.test"],
                         ["did": "did:plc:c", "handle": "c.test"], ["did": "did:plc:d", "handle": "d.test"]]]
        }
        social.net.rows(discovery, [row(mira, "Swim"), row(jonas, "Row"), row("did:plc:c", "Walk")])
        social.net.rows(blocks, [["did": .string(jonas), "subject_did": .string(me)]])
        let model = BlueskySuggestionsModel(social.cx)
        // Signed out there is nobody to ask for.
        #expect(model.isReady && model.people.isEmpty)
        await social.world.signIn()
        #expect(!model.isReady)
        model.start()
        await social.until { model.isReady && model.people.count == 2 }
        #expect(model.people.map(\.did) == [mira, "did:plc:c"])
        // A follow from the card turns the button; the row stays.
        social.store.followUser(mira)
        #expect(model.people.map(\.did) == [mira, "did:plc:c"])
        model.stop()
        model.start()
        await social.settle()
        #expect(model.people.map(\.did) == ["did:plc:c"] && social.net.asked("app.bsky.graph.getFollows").count == 1)
        await social.change(to: "did:plc:two")
        await social.until { social.net.asked("app.bsky.graph.getFollows").count == 2 }
        model.stop()
    }

    // MARK: As you type

    @Test func findingPeople() async throws {
        let social = try await SocialWorld(), method = "app.bsky.actor.searchActorsTypeahead"
        social.net.answer(method) { request in
            let asked = SocialWorld.Net.query(request)["q"] ?? ""
            return ["actors": [["did": .string("did:plc:\(asked)"), "handle": .string("\(asked).test")]]]
        }
        let search = ActorSearchModel(social.cx, minLength: 2)
        search.type("m")
        #expect(!search.search.loading)
        search.type("mi")
        search.type("mir")
        #expect(search.search.loading)
        social.world.timers.advance(ms: 219)
        await social.settle()
        #expect(social.net.asked(method).isEmpty)
        social.world.timers.advance(ms: 1)
        await social.until { search.search.settled }
        #expect(search.search.results().map(\.handle) == ["mir.test"] && social.net.asked(method).count == 1)

        // An answer to what is no longer typed is nobody's.
        let gate = social.net.hold(method)
        search.type("jo")
        social.world.timers.advance(ms: 220)
        await social.until { gate.waiting == 1 }
        social.net.release(method)
        search.type("jonas")
        social.world.timers.advance(ms: 220)
        await social.until { search.search.settled }
        gate.open()
        await social.settle()
        #expect(search.search.results().map(\.handle) == ["jonas.test"])

        social.net.fail(method)
        search.type("sam")
        social.world.timers.advance(ms: 220)
        await social.until { search.search.failed }
        social.net.mend(method)
        search.retry()
        social.world.timers.advance(ms: 220)
        await social.until { search.search.results().map(\.handle) == ["sam.test"] }
    }

    // MARK: The leaderboard

    private func level(_ did: String, _ xp: Int, handle: String = "") -> JSONValue {
        ["did": .string(did), "handle": .string(handle), "xp": .int(xp), "equipped_badge": ""]
    }

    @Test func theLeaderboard() async throws {
        let social = try await SocialWorld()
        social.net.rows(levels, [level(mira, 900), level(jonas, 1200), level(me, 700, handle: "me.test"), level("did:plc:c", 500), level("did:plc:dddddddddddddd", 100)])
        social.net.rows(blocks, [["did": .string(jonas), "subject_did": .string(me)]])
        social.net.rows("trackerapp_supporters", [["did": .string(mira), "status": "active"]])
        social.net.answer("app.bsky.actor.getProfiles") { _ in ["profiles": [["did": .string(mira), "handle": "mira.test", "displayName": "Mira"]]] }
        await social.world.signIn()
        social.store.blockUser("did:plc:c")
        let board = LeaderboardModel(social.cx)
        #expect(board.isLoading && !board.isSettled && board.rows.isEmpty)
        board.start()
        await social.until { board.isSettled && board.rows.count == 3 }
        // The ranks close up over whoever is left out.
        #expect(board.rows.map(\.rank) == [1, 2, 3] && board.rows.map(\.name) == ["Mira", "me.test", "did:plc:dddddddd…"])
        #expect(board.rows.map(\.you) == [false, true, false] && board.rows[0].level == Leveling.fromXp(900).level && social.appView.live)
        await social.until { social.cx.caches.supporters.isSupporter(mira) }
        // A read that failed isn't an empty board.
        social.net.fail(levels)
        await board.refresh()
        #expect(board.hasFailed && board.rows.count == 3)
        social.net.mend(levels)
        await social.set(online: false)
        await social.set(online: true)
        await social.until { !board.hasFailed }
        // It marks whoever is here now.
        await social.change(to: mira)
        #expect(board.rows.first { $0.did == mira }?.you == true && board.rows.first { $0.did == me }?.you == false)
        board.stop()
    }

    @Test func twentyAtATime() async throws {
        let social = try await SocialWorld()
        social.net.rows(levels, (0 ..< 60).map { level("did:plc:p\($0)", 6000 - $0 * 10) })
        let board = LeaderboardModel(social.cx)
        board.start()
        await social.until { board.isSettled }
        #expect(board.rows.count == 20 && board.hasMore)
        board.showMore()
        board.showMore()
        #expect(board.rows.count == 50 && !board.hasMore)
        await board.refresh()
        #expect(board.rows.count == 20)
        board.stop()
    }
}
