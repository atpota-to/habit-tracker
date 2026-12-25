// Where a private value goes, followed from the write to every way out
// (docs/ios/port/00-conventions.md C-103, C-129; 01-data-model.md's leak rule;
// docs/SPACES.md "Private fields", "Areas"; the privacy page's "Signing out
// removes … the device's copy of its data, except changes that haven't synced
// yet"). Every private thing here carries a mark, and the marks are looked for
// in each request the hosts were sent, in what is made to be shared or handed
// over, and in everything this device keeps.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct PrivacyMarksTests {
    private static let a = "did:plc:a", b = "did:plc:b"
    private static let personal = "at://did:plc:a/space/to.atpota.tracker.personal/self"
    private static let route = ImportWorld.Loop.c.private

    /// What may be seen by nobody else: a private column's values, a tracker in
    /// the personal space with its words and figures, a private route.
    private static let marks = ["7770001", "7770002", "7770003", "7770004", "Zebrafinch", "zebra words", "zebra title", "7780001",
                                route["polyline"]?.stringValue ?? "?"]

    // MARK: The world

    /// Signed in as `b` and then `a`, whose host keeps a personal space.
    private func signedIn() async -> AccountsWorld {
        let world = AccountsWorld()
        for did in [Self.a, Self.b] {
            world.backend.allowSpaces(did)
            world.backend.host(did).has(space: "at://\(did)/space/to.atpota.tracker.personal/self", members: [did])
        }
        await world.start()
        await world.signIn(Self.b)
        await world.settle { world.store.status == .ready }
        world.device.clock.advance(seconds: 1)
        await world.signIn(Self.a)
        await world.settle { world.store.status == .ready && world.store.partsAt != nil && world.spaces.personal != nil }
        return world
    }

    private struct Made {
        var ride: RepoRecord
        var cycling: RepoRecord
        var finch: RepoRecord
        var steps: RepoRecord
        var body: RepoRecord
    }

    private static func cells(_ km: Int, _ hr: Int) -> [FieldValue] {
        [FieldValue(raw: ["key": "km", "value": .int(km)]), FieldValue(raw: ["key": "hr", "value": .int(hr)])]
    }

    /// One of everything private, logged, edited and deleted.
    private func makeEverything(_ world: AccountsWorld) throws -> Made {
        let store = world.store
        func tick() { world.device.clock.advance(seconds: 2) }
        let form = PartsWorld.form("Ride", [("km", "Distance", nil), ("hr", "Heart rate", "private")],
                                   ["share": ["enabled": true, "every": 1, "trigger": "cadence"]])
        let ride = try #require(store.createTracker(.dataset, fields: form))
        let cycling = try #require(store.createTracker(.dataset, fields: ImportWorld.workout("Cycling", .ride, routes: .private, private: ["hr"])))
        let finch = try #require(store.createTracker(.list, fields: ["name": "Zebrafinch", "inputMethod": "note"], space: Self.personal))
        let steps = try #require(store.createTracker(.number, fields: ["name": "Zebrafinch steps", "inputMethod": "value", "scale": 0], space: Self.personal))
        tick()
        let first = store.addRow(ride, fields: Self.cells(10, 7_770_001), date: "2026-10-18")
        #expect(first.ok)
        tick()
        let row = try #require(store.entries(for: ride.uri).first)
        #expect(store.editRow(ride, entry: row, fields: Self.cells(11, 7_770_002)).ok)
        tick()
        store.addRow(ride, fields: Self.cells(12, 7_770_003), date: "2026-10-17")
        if let gone = store.entries(for: ride.uri).first(where: { $0.value["date"] == "2026-10-17" }) { store.deleteRow(ride, entry: gone) }
        tick()
        let workout = ImportWorkout(rkey: ImportWorld.c2, startedAt: "2026-10-12T07:00:00.000Z", endedAt: "2026-10-12T08:00:00.000Z",
                                    fields: [["key": "distance", "value": 24_300_000], ["key": "hr", "value": 7_770_004]], route: Self.route)
        #expect(store.importWorkouts(cycling, [workout], now: world.device.clock.now()).ok)
        tick()
        store.addListEntry(finch, text: "zebra words", title: "zebra title")
        store.logNumber(steps, value: 7_780_001)
        let body = try #require(store.createArea(name: "Body", members: [ride.uri, finch.uri]))
        tick()
        store.setAreaMembers(body, [finch.uri, cycling.uri, ride.uri])
        return Made(ride: ride, cycling: cycling, finch: finch, steps: steps, body: body)
    }

    // MARK: Looking

    private static func found(_ marks: [String], in text: String) -> [String] { marks.filter { text.contains($0) } }

    /// What a request says, all of it: where it goes, its headers, its body.
    private static func text(_ r: HTTPRequest) -> String {
        let url = r.url.absoluteString
        return ([url, url.removingPercentEncoding ?? ""] + r.headers.map { "\($0.key): \($0.value)" }
            + [String(decoding: r.body ?? Data(), as: UTF8.self)]).joined(separator: "\n")
    }

    private static func method(_ r: HTTPRequest) -> String { r.headers["X-XRPC-Method"] ?? r.path }

    /// Everything the device keeps: the outbox, the files and the small values.
    private static func kept(_ world: AccountsWorld) -> [String: String] {
        let device = world.device.store
        var out = ["outbox": device.log.text]
        let files = FileManager.default.enumerator(at: device.files.root, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []
        for file in files { if let data = try? Data(contentsOf: file) { out[file.lastPathComponent] = String(decoding: data, as: UTF8.self) } }
        for key in device.kv.keys { out[key] = device.kv.string(forKey: key) ?? device.kv.data(forKey: key).map { String(decoding: $0, as: UTF8.self) } }
        return out
    }

    // MARK: The wire

    /// A private value goes to the personal space alone, through the account's
    /// own backend; the session's token to that backend alone.
    @Test func nothingPrivateInAPublicRequest() async throws {
        let world = await signedIn(), store = world.store
        let made = try makeEverything(world)
        await store.flush()
        await world.settle { world.queued(Self.a).isEmpty }
        let host = world.backend.host(Self.a)
        #expect(host.record("to.atpota.tracker.entryPart", ImportWorld.c2, space: Self.personal)?["route"]?.objectValue == Self.route)

        // The form renamed and copied, and a clock on a private tracker, which stays on this device.
        store.updateTracker(made.ride, ["name": .set("Rides")])
        _ = store.copyTracker(.dataset, record: made.ride.value, source: nil)
        store.startClock(try #require(store.createTracker(.time, fields: ["name": "Zebrafinch time"], space: Self.personal)))
        await store.flush()
        await world.settle { world.queued(Self.a).isEmpty }

        var spaces = 0
        for request in world.net.requests {
            let text = Self.text(request), method = Self.method(request)
            if text.contains("tok-") {
                #expect(request.url.host() == BFFRig.config().backendURL?.host(), "a token went to \(request)")
                #expect(!request.url.absoluteString.contains("tok-") && !String(decoding: request.body ?? Data(), as: UTF8.self).contains("tok-"))
            }
            if method.hasPrefix("com.atproto.space.") || method.hasPrefix("com.atproto.simplespace.") {
                spaces += 1
                continue
            }
            #expect(Self.found(Self.marks, in: text).isEmpty, "\(method): \(text.prefix(600))")
            #expect(!text.contains("/space/"), "\(method) names a space: \(text.prefix(600))")
        }
        #expect(spaces > 8, "and the private ones did go")
        for (collection, rkey) in [("folder", made.body.rkey), ("dataset", made.ride.rkey)] {
            let record = try #require(host.record("to.atpota.tracker.\(collection)", rkey))
            #expect(!LeakRule.namesSpace(record))
        }
    }

    // MARK: What is handed over

    /// A post, its card and the instructions for an agent say nothing private;
    /// the account's own file keeps each private value in its part.
    @Test func nothingPrivateInWhatIsShared() async throws {
        let world = await signedIn(), store = world.store
        _ = try makeEverything(world)
        var posts: [SharePayload] = []
        store.compose.setHandler { posts.append($0) }
        #expect(!posts.isEmpty, "a form that shares each row asked for a post")
        for post in posts {
            #expect(Self.found(Self.marks, in: "\(post)").isEmpty)
            #expect(!"\(post)".contains("/space/"))
        }
        let words = AgentInstructions.build(AgentContext(handle: "a.test", did: Self.a, trackers: store.trackers, viewer: store.unitsViewer))
        #expect(words.contains("Ride") && Self.found(Self.marks, in: words).isEmpty && !words.contains("/space/"))

        let file = try #require(try TrackerJSON.decode(ExportData.exportAllFile(store.snapshot, now: world.device.clock.now()).data).objectValue)
        for (key, rows) in file where !["entryParts", "folderParts"].contains(key) {
            for row in rows.arrayValue ?? [] where row.objectValue?["space"]?.stringValue == nil {
                let text = String(decoding: try TrackerJSON.encode(row), as: UTF8.self)
                #expect(Self.found(["7770001", "7770002", "7770003", "7770004", Self.marks[8]], in: text).isEmpty, "\(key): \(text)")
            }
        }
    }

    // MARK: What stays behind

    /// Signed out of, with everything sent: nothing it logged is left on this
    /// device, in any file or value.
    @Test func nothingLeftOnceSignedOut() async throws {
        let world = await signedIn(), store = world.store
        _ = try makeEverything(world)
        await store.flush()
        await world.settle { world.queued(Self.a).isEmpty }
        store.persistNow()
        #expect(Self.kept(world).contains { !Self.found(Self.marks, in: $0.value).isEmpty }, "it was here")
        #expect(await world.auth.logout() == SignOutResult(ok: true, next: Self.b))
        await world.follow()
        #expect(store.did == Self.b)
        for (name, text) in Self.kept(world) {
            #expect(Self.found(Self.marks + ["Ride", "Cycling", "tok-2"], in: text).isEmpty, "\(name) still says it")
        }
    }

    /// What never went is kept, and only that; as it goes, so do its words.
    @Test func onlyWhatNeverWent() async throws {
        let world = await signedIn(), store = world.store
        let finch = try #require(store.createTracker(.list, fields: ["name": "Zebrafinch", "inputMethod": "note"], space: Self.personal))
        store.addListEntry(finch, text: "zebra words")
        await store.flush()
        await world.settle { world.queued(Self.a).isEmpty }
        world.backend.refuseWrites(503)
        world.device.clock.advance(seconds: 2)
        store.addListEntry(finch, text: "still to send")
        #expect(await world.auth.logout() == SignOutResult(ok: true, next: Self.b))
        await world.follow()
        #expect(world.queued(Self.a).count == 1)
        #expect(!world.device.store.log.text.contains("zebra words") && world.device.store.log.text.contains("still to send"))
        #expect(try world.device.store.log.open().count(for: Self.a) == 1, "a launch after it reads the same")
    }

    /// A write on its way as the account was signed out of: once it has
    /// landed, nothing of it stays.
    @Test func aWriteThatLandsAfterTheSignOut() async throws {
        let world = await signedIn(), store = world.store
        let finch = try #require(store.createTracker(.list, fields: ["name": "Zebrafinch", "inputMethod": "note"], space: Self.personal))
        await store.flush()
        await world.settle { world.queued(Self.a).isEmpty }
        store.addListEntry(finch, text: "zebra words")
        let gate = world.backend.holdWrite()
        Task { await store.flush() }
        await world.settle { gate.isWaiting }
        await world.signOut.resetAfterSignOut(carryOn: true)
        await world.signOut.switchStores(to: Self.b)
        #expect(world.queued(Self.a).count == 1)
        gate.open()
        await world.settle { world.queued(Self.a).isEmpty }
        #expect(Self.found(Self.marks, in: world.device.store.log.text).isEmpty)
    }

    /// Taken off this device while another is in.
    @Test func nothingLeftOfOneForgotten() async throws {
        let world = await signedIn(), store = world.store
        _ = try makeEverything(world)
        #expect(await world.auth.switchAccount(Self.b).ok)
        await world.follow()
        await world.settle { store.did == Self.b && world.queued(Self.a).isEmpty }
        #expect(await world.auth.signOutAccount(Self.a).ok)
        for (name, text) in Self.kept(world) {
            #expect(Self.found(Self.marks + ["Ride", "tok-2"], in: text).isEmpty, "\(name) still says it")
        }
    }
}
