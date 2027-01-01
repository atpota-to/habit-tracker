// What the account's other apps hold, over the store (D-45;
// `src/state/trackerStore.js#readOtherApps`, `src/hooks/useAppSuggestions.js`):
// which collections are read, a read that failed never read as none, and the
// model the two screens ask.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct OtherAppsTests {
    typealias V = StoreVectors
    private static let teal = "fm.teal.feed.play", semble = "network.cosmik.card"

    private let world = StoreWorld()
    private var store: TrackerStore { world.store }

    /// Three plays on the day it is, and a link.
    private func signIn() async {
        let today = world.store.clock.cal.dayKey(world.store.clock.now())
        for i in 0 ..< 3 { world.host.put(["playedTime": .string("\(today)T0\(i):00:00Z")], did: V.me, collection: Self.teal, rkey: "p\(i)") }
        world.host.put(["type": "URL", "createdAt": .string("\(today)T01:00:00Z")], did: V.me, collection: Self.semble, rkey: "c")
        await world.signIn()
        world.services.forgetCalls()
    }

    private var reads: [String] { world.services.calls.filter { $0.kind == .read }.map(\.collection).sorted() }

    @Test func onlyWhatTheRepoHas() async throws {
        await signIn()
        let found = try #require(await store.readOtherApps())
        #expect(found.keys.sorted() == [Self.teal, Self.semble] && found[Self.teal]?.records.count == 3 && found[Self.teal]?.capped == false)
        #expect(!reads.contains("app.rocksky.scrobble") && !reads.contains("buzz.bookhive.book"))
        #expect(world.queued.isEmpty)
    }

    @Test func oneThatFailsIsLeftOut() async throws {
        await signIn()
        world.services.fail { $0.collection == "fm.teal.feed.play" ? URLError(.timedOut) : nil }
        let found = try #require(await store.readOtherApps())
        #expect(Array(found.keys) == [Self.semble])
    }

    /// Nobody, or an account whose data is being deleted: nothing is asked.
    @Test func whoseItIs() async {
        #expect(await store.readOtherApps() == nil)
        await signIn()
        #expect(DeletionFlags(kv: world.device.kv).begin(V.me, DeletionFlag()))
        #expect(await store.readOtherApps() == nil && reads.isEmpty)
    }

    // MARK: The model

    private func settled(_ model: AppSuggestionsModel) async { while model.status == .loading { await Task.yield() } }

    @Test func whatItOffers() async {
        await signIn()
        let model = AppSuggestionsModel(store)
        #expect(model.status == .idle && model.suggestions.isEmpty)
        model.read(online: false)
        #expect(model.status == .offline && reads.isEmpty)
        model.read(online: true)
        #expect(model.status == .loading)
        await settled(model)
        #expect(model.status == .ready && model.suggestions.map(\.id) == ["app:music", "app:links"])

        // Another screen asks: it is read once in five minutes.
        world.services.forgetCalls()
        let other = AppSuggestionsModel(store)
        other.read(online: false)
        #expect(other.status == .ready && other.suggestions == model.suggestions && reads.isEmpty)
        world.timers.advance(by: .seconds(300))
        let later = AppSuggestionsModel(store)
        later.read(online: true)
        #expect(later.status == .loading)
        await settled(later)
        #expect(!reads.isEmpty)

        // One the account counts already isn't offered.
        store.seedOnboarding(items: [SeedItem(id: "m", substrate: .number, fields: [
            "name": "Listening", "inputMethod": "value", "connection": ["collection": .string(Self.teal), "metric": "count"],
        ])], groups: [])
        #expect(model.suggestions.map(\.id) == ["app:links"])
        await world.settle()
    }

    /// Never read as having no other apps: asked again when it can be.
    @Test func aFailedRead() async {
        await signIn()
        world.services.fail { _ in URLError(.timedOut) }
        let model = AppSuggestionsModel(store)
        model.read(online: true)
        await settled(model)
        #expect(model.status != .ready && model.suggestions.isEmpty)
        world.services.answer()
        model.read(online: true)
        await settled(model)
        #expect(model.status == .ready && model.suggestions.count == 2)
    }
}
