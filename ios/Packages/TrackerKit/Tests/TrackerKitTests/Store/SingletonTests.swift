// The records an account has one of, written over what it has (docs/ios/port/
// 02-store.md §1.13, §2.7, §2.20; vectors §5.19): the preferences and the
// quick log in them, the app's own profile, the badge and level, and first
// run's end. The units are `UnitsViewerTests`'.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct SingletonTests {
    typealias V = StoreVectors
    let world = StoreWorld()
    var store: TrackerStore { world.store }
    static let now: JSONValue = "2026-10-18T19:20:00.000Z", made: JSONValue = "2026-10-01T08:00:00.000Z"

    func put(_ collection: TrackerCollection, _ value: JSONObject) {
        world.host.put(value, did: V.me, collection: collection.nsid, rkey: "self")
    }

    /// Signed in, with one of them never read, and the host answering again.
    func signIn(without slice: SingletonSlice) async {
        world.services.fail { $0.reads(slice.collection) ? StoreWorld.error(502) : nil }
        await world.signIn()
        #expect(!store.isKnown(slice) && world.queued.isEmpty)
        world.services.answer()
        world.services.forgetCalls()
    }

    // MARK: Known first

    /// 1 and 5. Never read, and no network to read it with.
    @Test(arguments: SingletonSlice.allCases)
    func neverRead(_ slice: SingletonSlice) async {
        await signIn(without: slice)
        world.network.isOnline = false
        switch slice {
        case .preferences: await store.savePreferences(["theme": .set("dark")])
        case .profile: #expect(await store.saveProfile(["displayName": .set("Al")]) == OkResult(ok: false, refusal: .notLoaded(.profile)))
        case .checkins: await store.saveCheckins(["checkins": .set([])])
        case .progress: await store.markLevelClaimed(3)
        case .referral: #expect(await store.recordReferral("did:plc:mira") == ReferralResult(ok: false, reason: .unconfirmed))
        }
        #expect(world.queued.isEmpty && store[slice] == nil && !store.isKnown(slice) && world.services.calls.isEmpty)
        #expect(world.messages == (NotLoadedRefusal(rawValue: slice.rawValue).map { [$0.message] } ?? []))
        #expect(world.toasts.toasts.allSatisfy { $0.kind == .info })
        world.timers.advance(ms: 3999)
        #expect(world.messages.isEmpty == [.progress, .referral].contains(slice))
        world.timers.advance(ms: 1)
        #expect(world.messages.isEmpty)
    }

    /// 2. Read by the write itself, and merged over.
    @Test func readFirst() async {
        await signIn(without: .preferences)
        put(.preferences, ["handedness": "left", "createdAt": Self.made])
        await store.savePreferences(["theme": .set("dark")])
        let value: JSONObject = ["$type": .string(TrackerCollection.preferences.nsid), "handedness": "left", "theme": "dark",
                                 "createdAt": Self.made, "updatedAt": Self.now]
        #expect(store.preferences?.value == value && world.queued.map(\.record) == [value] && world.messages.isEmpty)
        #expect(world.services.calls.map(\.kind) == [.read])
    }

    /// 3. A write of it still queued from an earlier launch is what its host
    /// will have, so that is gone over, not the read.
    @Test func overAWriteStillQueued() async throws {
        try world.outbox.add(V.op("old", "preferences", "self", ["handedness": "right", "createdAt": Self.made]))
        world.services.fail { $0.writes || $0.reads(.preferences) ? StoreWorld.error(503) : nil }
        await world.signIn()
        store.preferences = nil
        store.known = []
        world.services.fail { $0.writes ? StoreWorld.error(503) : nil }
        put(.preferences, ["handedness": "left"])
        await store.savePreferences(["theme": .set("dark")])
        #expect(world.queued.count == 1 && world.queued[0].id != "old")
        #expect(world.queued[0].record?["handedness"] == "right" && world.queued[0].record?["theme"] == "dark")
        #expect(world.queued[0].record?["createdAt"] == Self.made)
    }

    /// Another account is bound before the read answers.
    @Test func whoeverSignsInMeanwhile() async {
        await signIn(without: .profile)
        let gate = world.services.hold { $0.reads(.profile) }
        async let saved = store.saveProfile(["displayName": .set("Al")])
        await world.settle()
        #expect(gate.isWaiting)
        store.reset()
        store.initialize(did: "did:plc:other", handle: nil)
        gate.open()
        #expect(await saved == OkResult(ok: false, refusal: .notLoaded(.profile)))
        await world.settle()
        #expect(world.queued.isEmpty && world.outbox.ops(for: "did:plc:other").isEmpty && store.profile == nil && world.messages.isEmpty)
    }

    // MARK: The profile

    /// 4. A key cleared goes; the rest stays as it was.
    @Test(arguments: [PatchValue.remove, .set(.null)])
    func aPictureCleared(_ clear: PatchValue) async {
        put(.profile, ["displayName": "Alex", "avatar": ["$type": "blob"], "description": "Runs", "createdAt": Self.made])
        await world.signIn()
        #expect(await store.saveProfile(["avatar": clear, "displayName": .set("Al")]) == OkResult(ok: true))
        #expect(store.profile?.value == ["$type": .string(TrackerCollection.profile.nsid), "displayName": "Al", "description": "Runs",
                                         "createdAt": Self.made, "updatedAt": Self.now])
        #expect(world.queuedKeys == ["put profile/self"] && world.queued[0].record == store.profile?.value)
    }

    @Test func fromBluesky() async throws {
        let blob: JSONValue = ["$type": "blob", "ref": ["$link": "bafy"], "mimeType": "image/jpeg", "size": 9]
        await world.signIn()
        #expect(try await store.getBskyProfileRecord() == nil)
        #expect(try await store.importBskyProfile() == ProfileImportResult(ok: false, empty: true) && world.queued.isEmpty)
        // One that couldn't be read is not none.
        let down = StoreWorld.error(502)
        world.services.fail { $0.collection == "app.bsky.actor.profile" ? down : nil }
        await #expect(throws: down) { try await store.getBskyProfileRecord() }
        await #expect(throws: down) { try await store.importBskyProfile() }
        world.services.answer()

        world.host.put(["$type": "app.bsky.actor.profile", "displayName": "Alex", "description": "", "avatar": blob, "pinnedPost": [:]],
                       did: V.me, collection: "app.bsky.actor.profile", rkey: "self")
        await store.saveProfile(["description": .set("Mine")])
        #expect(try await store.importBskyProfile() == ProfileImportResult(ok: true))
        #expect(store.profile?.value == ["$type": .string(TrackerCollection.profile.nsid), "displayName": "Alex", "description": "Mine",
                                         "avatar": blob, "createdAt": Self.now, "updatedAt": Self.now])
    }

    @Test func fromBlueskyRefused() async throws {
        world.host.put(["displayName": "Alex"], did: V.me, collection: "app.bsky.actor.profile", rkey: "self")
        world.services.fail { $0.reads(.profile) ? StoreWorld.error(502) : nil }
        await world.signIn()
        #expect(try await store.importBskyProfile() == ProfileImportResult(ok: false, refused: true))
        #expect(world.messages == [NotLoadedRefusal.profile.message] && world.queued.isEmpty)
    }

    /// Never into the profile of whoever signed in while it was read.
    @Test func fromBlueskyForSomeoneElse() async throws {
        world.host.put(["displayName": "Alex"], did: V.me, collection: "app.bsky.actor.profile", rkey: "self")
        await world.signIn()
        let gate = world.services.hold { $0.collection == "app.bsky.actor.profile" }
        async let result = store.importBskyProfile()
        await world.settle()
        store.reset()
        store.initialize(did: "did:plc:other", handle: nil)
        await world.settle()
        #expect(store.isKnown(.profile))
        gate.open()
        #expect(try await result == ProfileImportResult(ok: false, refused: true))
        #expect(store.profile == nil && world.outbox.ops(for: "did:plc:other").isEmpty)
    }

    // MARK: The badge and the level

    /// 6.
    @Test(arguments: [(7.9, 7), (-3, 0), (0, 0), (.nan, 0), (12, 12)] as [(Double, Int)])
    func aLevelSeen(_ level: Double, _ claimed: Int) async {
        await world.signIn()
        await store.equipBadge("first-week")
        await store.markLevelClaimed(level)
        #expect(store.progress?.value["claimedLevel"] == .int(claimed) && store.progress?.value["equippedBadge"] == "first-week")
        await store.equipBadge(nil)
        #expect(store.progress?.value["equippedBadge"] == "" && world.queuedKeys == ["put progress/self"])
        #expect(world.queued[0].record == store.progress?.value)
    }

    // MARK: First run

    @Test func firstRunIsOver() async {
        await world.signIn()
        await store.completeOnboarding()
        #expect(store.preferences?.value["onboardedAt"] == Self.now && world.queuedKeys == ["put preferences/self"])
    }

    // MARK: The quick log

    static let run = V.uri("number", "run"), read = V.uri("time", "read"), mood = V.uri(in: V.personal, "number", "mood")

    /// The preferences are public, so a tracker in a space is never named in
    /// them, in a folder or among those taken out either.
    @Test func theQuickLog() async {
        await world.signIn()
        #expect(store.quickLog() == QuickLogState() && store.quickLogMode(Self.run) == .full)
        await store.saveQuickLog(QuickLog.normalize(V.json("""
        {"items":[{"type":"tracker","uri":"\(Self.run)","size":"square","presetId":"p1"},{"uri":"\(Self.mood)"},
         {"type":"folder","id":"f","icon":"x","items":[{"uri":"\(Self.mood)"},{"uri":"\(Self.read)"}]}],
         "removed":["\(Self.mood)","\(V.uri("list", "old"))"]}
        """)))
        #expect(store.preferences?.value["quickLog"] == V.json("""
        {"items":[{"type":"tracker","uri":"\(Self.run)","size":"square","tap":"p1"},
         {"type":"folder","id":"f","name":"Folder","icon":"x","items":[{"type":"tracker","uri":"\(Self.read)","size":"full"}]}],
         "removed":["\(V.uri("list", "old"))"]}
        """))
        #expect(world.queued.count == 1 && world.queued[0].record == store.preferences?.value)

        #expect(store.quickLogMode(Self.run) == .square && store.quickLogMode(V.uri("list", "old")) == .off)
        await store.setQuickLogMode(Self.run, .off)
        await store.setQuickLogMode(Self.mood, .square)
        #expect(store.quickLogMode(Self.run) == .off && store.quickLogMode(Self.mood) == .full)
        #expect(store.quickLog().removed == [V.uri("list", "old"), Self.run] && store.quickLog().items.count == 1)
    }

    /// An arrangement built before the preferences were read was built from an
    /// empty one: it is never written, even when they can be read now.
    @Test func aQuickLogNeverRead() async {
        await signIn(without: .preferences)
        put(.preferences, ["quickLog": ["items": [["type": "tracker", "uri": .string(Self.read), "size": "square"]], "removed": []]])
        await store.saveQuickLog(QuickLogState(removed: [Self.run]))
        #expect(world.queued.isEmpty && store.quickLogMode(Self.read) == .square && world.messages.isEmpty)
        await store.saveQuickLog(QuickLog.applyMode(store.quickLog(), uri: Self.run, mode: .off))
        #expect(world.queued.count == 1 && store.quickLogMode(Self.read) == .square && store.quickLogMode(Self.run) == .off)
    }

    /// One tracker's place is worked out after the read, so it can wait for it.
    @Test func aPlaceNeverRead() async {
        await signIn(without: .preferences)
        put(.preferences, ["quickLog": ["items": [["type": "tracker", "uri": .string(Self.read), "size": "square"]], "removed": []]])
        await store.setQuickLogMode(Self.run, .square)
        #expect(store.quickLog().items.count == 2 && store.quickLogMode(Self.read) == .square && store.quickLogMode(Self.run) == .square)

        let other = StoreWorld()
        other.services.fail { $0.reads(.preferences) ? StoreWorld.error(502) : nil }
        await other.signIn()
        await other.store.setQuickLogMode(Self.run, .square)
        await other.store.saveQuickLog(QuickLogState(removed: [Self.run]))
        #expect(other.queued.isEmpty && Set(other.messages) == [NotLoadedRefusal.preferences.message])
    }
}
