// Several accounts on one device with nothing stubbed between the session and
// the wire (docs/ios/port/02-store.md §5.37's design rows; 00-conventions.md
// C-127, C-128): a write is its own account's, whoever the app is in when it
// goes, and what an account left here is there when it is back.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct AccountsOnADeviceTests {
    private static let a = "did:plc:a", b = "did:plc:b"

    /// Signed in as both, the app in `a`; `tok-1-b`, then `tok-2-a`.
    /// The hosts hold what a first run leaves there, as every account past it does.
    private func fresh() -> AccountsWorld {
        let world = AccountsWorld(), preferences = TrackerCollection.preferences.nsid
        for did in [Self.a, Self.b] {
            world.backend.host(did).put(preferences, "self", ["$type": .string(preferences), "onboardedAt": "2026-10-01T10:00:00.000Z"])
        }
        return world
    }

    private func world() async -> AccountsWorld {
        let world = fresh()
        await world.start()
        #expect(world.store.did == nil)
        await world.signIn(Self.b)
        #expect(world.store.did == Self.b && world.heard.isEmpty, "a sign-in with nothing bound isn't a change")
        world.device.clock.advance(seconds: 1)
        await world.signIn(Self.a)
        await world.settle { world.store.status == .ready }
        #expect(world.store.did == Self.a && world.auth.session?.did == Self.a)
        #expect(world.heard == ["leaving \(Self.b) switched", "arrived \(Self.a)"])
        return world
    }

    /// A put the pass had already sent as the app moved on goes with its own
    /// account's session and lands there; the rest wait for that account.
    @Test func aPutHeldAcrossASwitch() async {
        let world = await world()
        world.create(.number, "one")
        world.create(.number, "two")
        let gate = world.backend.holdWrite()
        Task { await world.store.flush() }
        await world.settle { gate.isWaiting }
        #expect(await world.auth.switchAccount(Self.b, leavePending: true).ok)
        await world.follow()
        #expect(world.store.did == Self.b)
        gate.open()
        await world.settle { world.queued(Self.a) == ["put number/two"] }
        #expect(world.backend.takeWrites() == ["tok-2-a put number/one"])
        #expect(world.backend.host(Self.a).record(Substrate.number.collection.nsid, "one") != nil)
        #expect(world.store.trackers.isEmpty && world.store.refused.isEmpty && world.sync.pending == 0 && !world.sync.syncing)

        // B's own go as B, and A's with A's when it is back.
        world.create(.number, "theirs")
        #expect(await world.auth.switchAccount(Self.a).ok)
        await world.follow()
        await world.settle { world.queued(Self.a).isEmpty && world.store.status == .ready }
        #expect(world.backend.takeWrites() == ["tok-1-b put number/theirs", "tok-2-a put number/two"])
        #expect(Set(world.store.trackers.map(\.rkey)) == ["one", "two"])
    }

    /// A load under way as the app moved on finishes with its own account's
    /// session: the next one's host is never asked for a record of it.
    @Test func aLoadHeldAcrossASwitch() async {
        let world = await world(), entry = TrackerCollection.entry.nsid, host = world.backend.host(Self.b)
        for n in 100 ..< 350 { host.put(entry, "e\(n)", ["$type": .string(entry), "value": 1, "date": "2026-10-01"]) }
        let gate = world.backend.holdPage(of: entry, as: Self.b)
        #expect(await world.auth.switchAccount(Self.b).ok)
        await world.settle { gate.isWaiting }
        #expect(await world.auth.switchAccount(Self.a).ok)
        let before = world.backend.asked(as: Self.b)
        gate.open()
        await world.follow()
        await world.settle { world.store.status == .ready }
        #expect(world.store.did == Self.a && world.backend.crossed.isEmpty)
        #expect(world.backend.asked(as: Self.b) > before, "its later pages are its own")
    }

    /// Its session gone from this device, a write isn't sent as anyone: it
    /// stays, for when the account signs in here again.
    @Test func aWriteWithNoSessionLeft() async {
        let world = await world()
        world.create(.number, "one")
        await world.client.signOut()
        await world.store.flush()
        await world.settle()
        #expect(world.backend.takeWrites().isEmpty && world.queued(Self.a) == ["put number/one"])
        #expect(world.store.refused.isEmpty && world.store.trackers.map(\.rkey) == ["one"])
    }

    /// What can't be sent is asked about first, and nothing moves.
    @Test func whatASwitchWouldHoldBack() async {
        let world = await world()
        world.create(.number, "one")
        world.backend.refuseWrites(503)
        #expect(await world.auth.switchAccount(Self.b) == AccountSwitch(ok: false, reason: .pending, pending: 1))
        #expect(world.store.did == Self.a && world.heard.count == 2)
        world.backend.refuseWrites(nil)
        #expect(await world.auth.switchAccount(Self.b).ok)
        #expect(world.store.did == Self.b && world.queued(Self.a).isEmpty)
    }

    /// The phone's storage is full and the host is away: signing out would
    /// lose what only memory holds, so it is said first, and only a yes to as
    /// many goes on.
    @Test func aSignOutThatWouldLoseThem() async {
        let world = await world()
        world.backend.refuseWrites(503)
        world.create(.number, "one")
        world.device.store.log.failsWrites = true
        world.create(.number, "two")
        #expect(await world.auth.switchAccount(Self.b) == AccountSwitch(ok: false, reason: .pending, pending: 2, unkept: 1))
        #expect(await world.auth.logout() == SignOutResult(ok: false, reason: "unkept", unkept: 1))
        #expect(world.store.did == Self.a && world.auth.session?.did == Self.a && world.heard.count == 2)
        #expect(await world.auth.logout(losing: 1) == SignOutResult(ok: true, next: Self.b))
        await world.follow()
        #expect(world.store.did == Self.b)
    }

    /// Signed out of the account you're in, the app carries on as the other,
    /// and this device keeps nothing of the one left but its queued writes.
    @Test func aSignOutThatCarriesOn() async {
        let world = await world()
        world.device.store.kv.setString("{}", forKey: "tracker-checkin-device-\(Self.a)")
        world.backend.refuseWrites(503)
        world.create(.number, "one")
        world.store.persistNow()
        #expect(FileManager.default.fileExists(atPath: world.device.store.files.snapshot(did: Self.a).path))
        #expect(await world.auth.logout() == SignOutResult(ok: true, next: Self.b))
        await world.follow()
        #expect(world.store.did == Self.b && world.auth.session?.did == Self.b)
        #expect(world.heard.suffix(2) == ["leaving \(Self.a) signedOut", "arrived \(Self.b)"])
        #expect(!FileManager.default.fileExists(atPath: world.device.store.files.snapshot(did: Self.a).path))
        #expect(world.device.store.kv.string(forKey: "tracker-checkin-device-\(Self.a)") == nil)
        #expect(world.queued(Self.a) == ["put number/one"])

        // Taking the other off this device would lose what waits, so it is said first.
        #expect(await world.auth.forgetAccount(Self.a) == .unsent(1))
        #expect(world.heard.count == 4 && world.queued(Self.a) == ["put number/one"])

        // Signed in again, what waited goes out with the new session.
        world.backend.refuseWrites(nil)
        _ = world.backend.takeWrites()
        await world.signIn(Self.a)
        await world.settle { world.queued(Self.a).isEmpty && world.store.status == .ready }
        #expect(world.backend.takeWrites() == ["tok-3-a put number/one"] && world.store.trackers.map(\.rkey) == ["one"])
    }

    /// Forget takes everything of the account off this device, what it never
    /// sent too once that was said, and nothing of yours.
    @Test func forgetTakesEverything() async {
        let world = await world(), kv = world.device.store.kv
        for did in [Self.a, Self.b] { kv.setString("{}", forKey: "tracker-share-\(did)") }
        world.backend.refuseWrites(503)
        world.create(.number, "one")
        #expect(await world.auth.logout() == SignOutResult(ok: true, next: Self.b))
        await world.follow()
        #expect(kv.string(forKey: "tracker-share-\(Self.a)") != nil, "a sign-out leaves it")
        #expect(await world.auth.forgetAccount(Self.b) == .refused)
        #expect(await world.auth.forgetAccount(Self.a, losing: true) == .forgotten)
        #expect(world.heard.last == "leaving \(Self.a) erased(inUse: false)" && world.store.did == Self.b)
        #expect(world.queued(Self.a).isEmpty && kv.keys.filter { $0.contains(Self.a) }.isEmpty)
        #expect(kv.string(forKey: "tracker-share-\(Self.b)") != nil && world.auth.accounts.map(\.entry.did) == [Self.b])
    }

    /// A session found over in the middle of a pass: the pass stops, what is
    /// queued waits, and signing in again sends it.
    @Test func signedInAgain() async {
        let world = await world()
        world.backend.end(Self.a)
        world.create(.number, "one")
        world.create(.number, "two")
        await world.store.flush()
        await world.follow()
        #expect(world.auth.isAuthenticated && world.auth.needsSignIn && world.auth.signInReason == .expired)
        #expect(world.queued(Self.a) == ["put number/one", "put number/two"] && world.store.refused.isEmpty)
        #expect(world.auth.accounts.map(\.signedIn) == [true, true], "its token goes at the next launch")
        await world.signIn(Self.a)
        await world.settle { world.queued(Self.a).isEmpty }
        #expect(world.backend.takeWrites() == ["tok-3-a put number/one", "tok-3-a put number/two"])
        #expect(!world.auth.needsSignIn && world.store.did == Self.a && world.heard.count == 2)
    }

    /// The host ends the session, and a trip through it finds out: the stores
    /// let go, nothing on this device is lost, and the next sign-in is as the
    /// launch's.
    @Test func aSessionThatEnds() async {
        let world = fresh()
        await world.start()
        await world.signIn(Self.a)
        await world.settle { world.store.status == .ready }
        world.backend.refuseWrites(503)
        world.create(.number, "one")
        await world.store.flush()
        world.backend.end(Self.a)
        world.web.then(.address("to.atpota.tracker://oauth/callback?error=Denied"))
        await world.auth.login("a.test")
        await world.follow()
        #expect(!world.auth.isAuthenticated && world.store.did == nil && world.store.trackers.isEmpty)
        #expect(world.heard == ["leaving \(Self.a) switched"] && world.queued(Self.a) == ["put number/one"])
        world.backend.refuseWrites(nil)
        _ = world.backend.takeWrites()
        await world.signIn(Self.a)
        await world.settle { world.queued(Self.a).isEmpty && world.store.status == .ready }
        #expect(world.store.trackers.map(\.rkey) == ["one"] && world.backend.takeWrites() == ["tok-2-a put number/one"])
        #expect(world.heard.count == 1, "nothing was bound to leave, and nobody's place was taken")
    }

    /// A clock on a tracker in a space runs on this device alone: it waits in
    /// its account's snapshot, and signing out of that account asks first.
    @Test func aClockOnlyHere() async {
        let world = await world(), clock = "at://\(Self.a)/space/to.atpota.tracker.personal/self/\(Self.a)/to.atpota.tracker.time/x"
        world.store.runningTimer = RunningClock(trackerUri: clock, startedAt: "2026-10-18T10:00:00.000Z")
        world.store.persist()
        #expect(await world.auth.switchAccount(Self.b).ok)
        #expect(world.store.runningTimer == nil && world.signOut.deviceClock(of: Self.a) && !world.signOut.deviceClock(of: Self.b))
        #expect(await world.auth.signOutAccount(Self.a) == SignOutResult(ok: false, reason: "clock"))
        #expect(world.signOut.deviceClock(of: Self.a))
        #expect(await world.auth.switchAccount(Self.a).ok)
        #expect(world.store.runningTimer?.trackerUri == clock)
        #expect(await world.auth.switchAccount(Self.b).ok)
        #expect(await world.auth.signOutAccount(Self.a, discardClock: true).ok)
        #expect(!world.signOut.deviceClock(of: Self.a) && world.store.did == Self.b)
    }
}
