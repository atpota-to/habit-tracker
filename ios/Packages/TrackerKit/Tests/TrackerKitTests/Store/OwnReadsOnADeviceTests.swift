// The account's own public records read straight from its host, with nothing
// stubbed between the store and the wire (docs/ios/port/03-services.md §3.5a,
// 02-store.md §2.10; C-330): what goes to the host and what stays with the
// backend, and what a session that is over leaves on the device.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct OwnReadsOnADeviceTests {
    private static let a = "did:plc:a", b = "did:plc:b"
    private static let personal = "at:space/did:plc:a/app.ethogram.personal/self"

    private static func put(_ host: FakeRepoAgent, _ collection: TrackerCollection, _ rkey: String, _ value: JSONObject = [:], space: String = "") {
        host.put(collection.nsid, rkey, ["$type": .string(collection.nsid), "name": .string(rkey), "createdAt": "2026-10-01T10:00:00.000Z"].merging(value) { $1 }, space: space)
    }

    /// Signed in to `a`, whose host answers anyone, past first run and with a tracker.
    private func world(spaces: Bool = false) async -> AccountsWorld {
        let world = AccountsWorld(), host = world.backend.host(Self.a)
        world.backend.openHosts()
        Self.put(host, .preferences, "self", ["onboardedAt": "2026-10-01T10:00:00.000Z"])
        Self.put(host, .number, "run")
        for n in 100 ..< 350 { Self.put(host, .entry, "e\(n)", ["tracker": "at://did:plc:a/app.ethogram.number/run", "value": 1, "date": "2026-10-01"]) }
        if spaces {
            world.backend.allowSpaces(Self.a)
            host.has(space: Self.personal)
            Self.put(host, .number, "pulse", space: Self.personal)
        }
        await world.start()
        await world.signIn(Self.a)
        await world.settle { world.store.status == .ready }
        return world
    }

    /// A launch reads the public repo from the host and nothing of it through
    /// the backend, and with a space or without one, reads it once.
    @Test(arguments: [false, true]) func aLaunch(spaces: Bool) async {
        let world = await world(spaces: spaces)
        await world.settle { world.store.trackers.count == (spaces ? 2 : 1) }
        await world.settle()
        let asked = world.backend.takeStraight()
        #expect(asked.filter { $0 == "listRecords entry" }.count == 9, "two and a half pages, and six ranges under them with nothing in them")
        #expect(asked.filter { $0 == "listRecords folder" }.count == 1)
        let proxied = world.net.requests.filter { $0.path == "/oauth/proxy" }.compactMap { $0.headers["X-XRPC-Method"] }
        #expect(!proxied.contains { $0.hasPrefix("com.atproto.repo.list") }, "\(proxied)")
        #expect(proxied.contains { $0.hasPrefix("com.atproto.space.") } == spaces)
        #expect(world.store.entries(for: "at://did:plc:a/app.ethogram.number/run").count == 250)
        // A write is the backend's, with the account's token.
        world.create(.number, "swim")
        await world.store.flush()
        #expect(world.backend.takeWrites() == ["tok-1-a put number/swim"] && world.backend.crossed.isEmpty)
    }

    /// A later load asks the session once, beside its reads.
    @Test func alaterLoadAsksTheSession() async {
        let world = await world(), checks = world.backend.checks
        await world.store.refresh()
        #expect(world.backend.checks == checks + 1)
    }

    /// The session ended elsewhere: what is on screen stays, and it says sign in.
    @Test func theSessionEndedElsewhere() async {
        let world = await world()
        world.backend.end(Self.a)
        world.backend.host(Self.a).remove(TrackerCollection.number.nsid, "run")
        await world.store.refresh()
        await world.settle { world.auth.needsSignIn }
        #expect(world.store.trackers.map(\.rkey) == ["run"] && world.store.status == .ready)
        // And asks nothing more of the host.
        _ = world.backend.takeStraight()
        await world.store.refresh()
        #expect(world.backend.takeStraight().isEmpty && world.store.trackers.count == 1)
    }

    /// Its data was deleted on another device: an empty repo is never taken
    /// for an account with nothing in it, and this device lets go of it.
    @Test func deletedOnAnotherDevice() async {
        let world = await world(), host = world.backend.host(Self.a)
        for collection in host.held { for call in 0 ..< 400 { host.remove(collection, "e\(call)") }; host.remove(collection, "run"); host.remove(collection, "self") }
        #expect(host.held.isEmpty)
        world.backend.empty(Self.a)
        await world.store.refresh()
        #expect(world.store.trackers.map(\.rkey) != [] || world.store.did == nil)
        await world.settle { world.auth.session == nil }
        await world.follow()
        #expect(world.store.did == nil && !FileManager.default.fileExists(atPath: world.device.store.files.snapshot(did: Self.a).path))
    }

    /// The app left the account with a page of it out at the host: nothing more
    /// of it is asked, and nothing of it reaches the next one.
    @Test func leftWithAPageOut() async {
        let world = await world()
        await world.signIn(Self.b)
        await world.settle { world.store.status == .ready }
        #expect(await world.auth.switchAccount(Self.a).ok)
        await world.follow()
        await world.settle { world.store.status == .ready }
        let gate = world.backend.holdPage(of: TrackerCollection.entry.nsid, as: Self.a)
        Task { await world.store.refresh() }
        await world.settle { gate.isWaiting }
        #expect(await world.auth.switchAccount(Self.b).ok)
        await world.follow()
        await world.settle { world.store.status == .ready }
        _ = world.backend.takeStraight()
        gate.open()
        await world.settle()
        #expect(world.store.did == Self.b && world.store.trackers.isEmpty)
        #expect(!world.backend.takeStraight().contains("listRecords entry"), "its next page is asked of nobody")
    }

    /// What the host gave is what is written back: a change to one key leaves
    /// every other byte of the record as it was, whatever this app knows of it.
    @Test func whatWasReadGoesBackAsItCame() async throws {
        let long = String(repeating: "👩‍👩‍👧‍👦 un cafe\u{301} et un caf\u{E9}\u{0}\u{2028} ", count: 2000)
        let theirs: JSONObject = [
            "$type": "com.example.more#part", "big": .int(.max), "low": .int(-9_007_199_254_740_993), "none": .null, "deep": [[["x": [[:], []]]]],
            "bytes": ["$bytes": "AAEC/w"], "link": ["$link": "bafyreib"], "cafe\u{301}": 1, "10": "b", "9": "a", "": "",
        ]
        let world = AccountsWorld(), host = world.backend.host(Self.a), tracker = "at://did:plc:a/app.ethogram.number/run"
        world.backend.openHosts()
        Self.put(host, .preferences, "self", ["onboardedAt": "2026-10-01T10:00:00.000Z", "theirs": .object(theirs), "timeFormat": "24h", "theme": "sepia"])
        Self.put(host, .number, "run", ["inputMethod": "value", "description": .string(long), "theirs": .object(theirs), "tile": "spiral",
                                        "goal": ["type": "reach", "target": .int(.max), "theirs": .object(theirs)]])
        Self.put(host, .folder, "body", ["members": [.string(tracker), "at://did:plc:a/com.example.more/x"], "theirs": .object(theirs)])
        await world.start()
        await world.signIn(Self.a)
        await world.settle { world.store.loadedAt != nil }
        #expect(world.backend.takeStraight().contains("listRecords number"))
        let rows = [(TrackerCollection.number, "run", "name"), (.folder, "body", "name"), (.preferences, "self", "haptics")]
        let before = rows.map { host.record($0.0.nsid, $0.1) }

        world.store.updateTracker(try #require(world.store.trackers.first), ["name": .set("Runs")])
        _ = world.store.updateFolder(try #require(world.store.folders.first), ["name": .set("Runs")])
        await world.store.savePreferences(["haptics": .set(false)])
        await world.store.flush()
        for ((collection, rkey, changed), before) in zip(rows, before) {
            var (was, now) = (try #require(before), try #require(host.record(collection.nsid, rkey)))
            #expect(now[changed] != was[changed], "\(rkey)")
            for key in [changed, "updatedAt"] { (was[key], now[key]) = (nil, nil) }
            let isSame = try TrackerJSON.encode(.object(was)) == TrackerJSON.encode(.object(now))
            #expect(isSame, "\(rkey)")
        }
    }

    /// The host stops answering: the load goes on through the backend.
    @Test func theHostStopsAnswering() async {
        let world = await world()
        world.backend.answerOddly { _, _ in HTTPResponse(status: 502) }
        Self.put(world.backend.host(Self.a), .number, "swim")
        await world.store.refresh()
        #expect(Set(world.store.trackers.map(\.rkey)) == ["run", "swim"] && world.store.status == .ready)
        // The next load asks it again.
        world.backend.answerOddly(nil)
        _ = world.backend.takeStraight()
        await world.store.refresh()
        #expect(world.backend.takeStraight().count > 20)
    }
}
