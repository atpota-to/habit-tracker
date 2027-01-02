// Areas written, split between the folder and its private part
// (docs/ios/port/02-store.md §1.21, §2.28, §3.4, vectors §5.35;
// `check-spaces.mjs`'s area groups, `src/state/trackerStore.js#setAreaMembers`
// and what is beside it): the folder holds the public members, the part the
// whole order, and no public record names a space.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct AreasStoreTests {
    typealias V = StoreVectors
    typealias World = AreasWorld

    static let run = World.run, walk = World.walk, swim = World.swim, crew = World.crew
    static let resting = World.resting, pulse = World.pulse
    static let ok = AreaWriteResult(ok: true)
    static let groupWords = "A tracker in a group or circle can’t be in an area."
    static let unavailableWords = "A private tracker wasn’t saved in the area: it’s kept in your private space, which isn’t available here."
    static let loadingWords = "Resting wasn’t saved in the area: it’s kept in your private space, which hasn’t loaded yet."
    static let fresh: Set<String> = ["$type", "visibility", "members", "name", "createdAt", "updatedAt"]

    // MARK: Reading

    @Test func theTwoJoined() async {
        let world = await World.signedIn(), store = world.store
        #expect(store.folderParts.map(\.uri) == [V.uri(in: V.personal, "folderPart", "body")] && store.folderPartsAt != nil)
        #expect(Set(store.folders.map(\.rkey)) == ["body", "home", "d1"] && World.members(world.body.value) == [Self.run, Self.walk])
        let area = store.areaMembers(of: world.body)
        #expect(area.order == [Self.run, Self.resting, Self.walk, Self.pulse] && area.unavailable.isEmpty)
        #expect(area.members.filter(\.isPrivate).map(\.uri) == [Self.resting, Self.pulse])
        #expect(store.folderPart(of: world.home) == nil && store.folderPart(of: nil) == nil)
        #expect(store.areaGate(for: world.body) == .ready && store.areaGate(for: world.home) == .ready, "the parts were read whole")
        #expect([Self.resting, Self.run, Self.swim, Self.crew].map { store.areas(containing: $0).map(\.rkey) } == [["body"], ["body"], ["home"], []])
        #expect(store.foldersContaining(Self.resting).isEmpty)
        #expect(store.areaPartsState == AreaPartsState(partSpace: V.personal, read: true, reachable: true, privateRead: true))
    }

    /// The snapshot holds the part, and no word of when it was read.
    @Test func paintedFromTheSnapshot() async {
        let world = await World.signedIn()
        await world.parts.relaunch()
        #expect(world.heldMembers(world.body) == [Self.run, Self.resting, Self.walk, Self.pulse] && world.store.folderPartsAt == nil)
        #expect(world.store.areaGate(for: world.body) == .ready && world.store.areaGate(for: world.home) == .loading)
    }

    /// One personal tracker collection that didn't read: a private tracker the
    /// store lacks may only be unread.
    @Test func thePrivateTrackersRead() async {
        let world = await World.signedIn()
        world.parts.put("folderPart", "home", World.part("home", [Self.swim, V.uri(in: V.personal, "time", "deep")]), space: V.personal)
        world.parts.down.parts = [.time]
        await world.parts.reload()
        let deep = V.uri(in: V.personal, "time", "deep")
        #expect(!world.store.areaPartsState.privateRead && world.store.areaMembers(of: world.home).unavailable == [deep])
        world.parts.down.parts = []
        await world.parts.reload()
        #expect(world.store.areaPartsState.privateRead && world.order(world.home) == [Self.swim], "gone")
    }

    // MARK: Making one

    @Test func madeWithAPrivateOne() async throws {
        let world = await World.signedIn()
        var made: RepoRecord?
        let step = await world.step { made = $0.createFolder(["name": "Mix", "members": World.list([Self.run, Self.resting])]) }
        let area = try #require(made), record = try #require(step.record("folder"))
        #expect(step.ops == ["put folder/\(area.rkey)", "put folderPart/\(area.rkey) personal"] && step.sent == step.ops)
        #expect(step.queued[1].ts > step.queued[0].ts && step.members("folder") == [Self.run] && step.namesNoSpace)
        #expect(step.record("folderPart") == ["$type": .string(TrackerCollection.folderPart.nsid), "folder": .string(area.uri),
                                              "members": World.list([Self.run, Self.resting]), "createdAt": record["createdAt"]!,
                                              "updatedAt": record["createdAt"]!])
        #expect(world.order(area) == [Self.run, Self.resting])
    }

    @Test func madePublic() async {
        let world = await World.signedIn()
        let step = await world.step { $0.createFolder(["name": "Legs", "members": World.list([Self.run, Self.walk])]) }
        let record = step.record("folder") ?? [:]
        #expect(step.ops.count == 1 && Set(record.keys) == Self.fresh && record["createdAt"] == record["updatedAt"])
        #expect(record["visibility"] == "unlisted" && step.members("folder") == [Self.run, Self.walk])
    }

    @Test func aGroupsTrackerLeftOut() async {
        let world = await World.signedIn()
        let made = await world.step { $0.createFolder(["name": "Crew too", "members": World.list([Self.run, Self.crew])]) }
        #expect(made.ops.count == 1 && made.members("folder") == [Self.run] && made.said == [Self.groupWords])
        let before = world.store.folders
        var got: AreaWriteResult?
        let added = await world.step { got = $0.setAreaMembers(world.body, world.order(world.body) + [Self.crew]) }
        #expect(got == Self.ok && added.ops.isEmpty && added.said == [Self.groupWords] && world.store.folders == before)
    }

    /// Before the parts are read, too: no device has one under a new rkey.
    @Test func madeNeverWaits() async {
        let world = World()
        world.parts.down.parts = [.folderPart]
        await world.parts.signIn()
        #expect(world.store.loadedAt != nil && world.store.folderPartsAt == nil && world.store.areaGate(for: world.home) == .loading)
        #expect(world.store.areaPartsState == AreaPartsState(partSpace: V.personal, read: false, reachable: true, privateRead: true))
        let step = await world.step { $0.createFolder(["name": "New", "members": World.list([Self.swim, Self.resting])]) }
        #expect(step.queued.map(\.collection) == [TrackerCollection.folder.nsid, TrackerCollection.folderPart.nsid])
    }

    @Test func createArea() async {
        let world = await World.signedIn()
        let step = await world.step { $0.createArea(name: "  Mind  ", description: "  ", members: [Self.run, Self.resting, Self.crew, Self.run]) }
        #expect(Set((step.record("folder") ?? [:]).keys) == Self.fresh && step.record("folder")?["name"] == "Mind")
        #expect(step.members("folder") == [Self.run] && step.members("folderPart") == [Self.run, Self.resting] && step.said == [Self.groupWords])
        let quiet = await world.step { $0.createArea(name: "Quiet", members: [Self.run, Self.crew], quiet: true) }
        #expect(quiet.members("folder") == [Self.run] && quiet.said.isEmpty)
        let pool = await world.step { $0.createArea(name: "Pool", description: " Lengths ", members: [Self.swim]) }
        #expect(pool.record("folder")?["description"] == "Lengths" && pool.ops.count == 1)
    }

    /// `vec/area.mjs`: with no spaces.
    @Test func createAreaPlain() async throws {
        let world = await World.signedIn(.off)
        func made(_ name: String?, _ description: String? = nil, _ members: [String] = [], quiet: Bool = false) async -> PartsWorld.Step {
            await world.step { $0.createArea(name: name, description: description, members: members, quiet: quiet) }
        }
        let body = await made("  Body  ", "  ")
        #expect(Set((body.record("folder") ?? [:]).keys) == Self.fresh && body.record("folder")?["name"] == "Body" && body.ops.count == 1)
        #expect(await made("   ").record("folder")?["name"] == "")
        #expect(await made(nil).record("folder")?["name"] == "")
        let long = await made(String(repeating: "x", count: 130), "Lengths ")
        #expect(long.record("folder")?["name"] == .string(String(repeating: "x", count: 100)) && long.record("folder")?["description"] == "Lengths")
        #expect(await made("A", nil, [Self.run, Self.run, "", Self.walk]).members("folder") == [Self.run, Self.walk])
        let alone = await made("A", nil, [Self.resting])
        #expect(alone.members("folder") == [] && alone.said == [Self.unavailableWords])
        let quiet = await made("A", nil, [Self.resting], quiet: true)
        #expect(quiet.members("folder") == [] && quiet.said.isEmpty)
        let mixed = await world.step { $0.createFolder(["name": "Off", "members": World.list([Self.run, Self.resting])]) }
        #expect(mixed.ops.count == 1 && mixed.members("folder") == [Self.run] && mixed.said == [Self.unavailableWords])
    }

    /// The new trackers, then the area in the template's order, the one you
    /// had joining.
    @Test func seedArea() async throws {
        let world = await World.signedIn(), store = world.store
        await world.step { $0.createTracker(.number, fields: ["name": "coffee ", "inputMethod": "counter"]) }
        let coffee = try #require(store.trackers.first { $0.value["name"] == "coffee " })
        let draft = Areas.templateDraft(id: "taster", trackers: store.trackers)
        // Its starter three of five are ticked (D-60); the rest are left for the checklist.
        #expect(draft.map(\.presetId) == ["coffee-cups", "coffee-log", "wine-journal", "taste-restaurants", "taste-new"])
        #expect(draft.map(\.existing?.uri) == [coffee.uri, nil, nil, nil, nil] && draft.map(\.checked) == [true, true, true, false, false])
        var seeded = AreaSeedResult(folder: nil)
        let step = await world.step { seeded = $0.seedArea(name: "Tasting", draft: draft, system: .metric) }
        #expect(seeded.created.map { $0.value["name"] } == ["Coffee log", "Wine journal"] && seeded.folder?.value["name"] == "Tasting")
        #expect(step.queued.map { String($0.collection.dropFirst(V.ns.count + 1)) } == ["dataset", "dataset", "folder"])
        #expect(step.members("folder") == [coffee.uri, seeded.created[0].uri, seeded.created[1].uri])
    }

    /// The units a new measured tracker starts in are the ones asked for, else
    /// the account's.
    @Test func seedAreaUnits() async {
        let world = await World.signedIn(), store = world.store
        let draft = Areas.templateDraft(id: "farmer")
        func made(_ system: UnitSystem?) -> [JSONObject] {
            // A project's steps have ids of their own each time.
            store.seedArea(name: "Farm", draft: draft, system: system).created.filter { $0.substrate != .project }.map(\.value)
        }
        let metric = made(.metric), imperial = made(.imperial)
        #expect(!metric.isEmpty && metric != imperial)
        await store.setUnits(.metric)
        #expect(made(nil) == metric)
        await store.setUnits(.imperial)
        #expect(made(nil) == imperial)
    }

    /// A template's tracker that counts another app's records starts counting.
    @Test func seedAreaCounts() async throws {
        // The collection teal.fm writes now, which the Music lover ideas count
        // (the older one, `fm.teal.alpha.feed.play`, is picked by hand).
        let world = World(), play = "fm.teal.feed.play"
        for rkey in ["1", "2"] {
            world.parts.host.put(["trackName": "Norupo", "artists": [["artistName": "Heilung"]],
                                  "playedTime": .string("2026-10-18T09:0\(rkey):00.000Z")],
                                 did: V.me, collection: play, rkey: rkey)
        }
        await world.parts.signIn()
        let made = world.store.seedArea(name: "Listening", draft: Areas.templateDraft(id: "musiclover")).created
        await world.app.settle()
        let songs = try #require(made.first { $0.value["connection"]?.objectValue?["metric"] == "count" })
        #expect(world.store.entries(for: songs.uri).map { [$0.value["date"], $0.value["value"], $0.value["auto"]] } == [["2026-10-18", 2, true]])
        // And its new artists: one, heard twice (a play's artists are a list).
        let artists = try #require(made.first { $0.value["connection"]?.objectValue?["metric"] == "distinct" })
        #expect(artists.value["connection"]?.objectValue?["field"] == "artists.artistName")
        #expect(world.store.entries(for: artists.uri).map { [$0.value["date"], $0.value["value"], $0.value["auto"]] } == [["2026-10-18", 1, true]])
    }

    // MARK: Its order

    @Test func ordered() async {
        let world = await World.signedIn()
        var got: AreaWriteResult?
        let moved = await world.step { got = $0.setAreaMembers(world.body, [Self.walk, Self.resting, Self.run, Self.pulse]) }
        #expect(got == Self.ok && moved.ops == ["put folder/body", "put folderPart/body personal"] && moved.sent == moved.ops && moved.namesNoSpace)
        #expect(moved.members("folder") == [Self.walk, Self.run] && moved.members("folderPart") == [Self.walk, Self.resting, Self.run, Self.pulse])
        #expect(moved.record("folderPart")?["createdAt"] == .string(World.t0) && moved.record("folderPart")?["updatedAt"] != .string(World.t0))

        let privateOnly = await world.step { $0.setAreaMembers(world.body, [Self.walk, Self.run, Self.resting, Self.pulse]) }
        #expect(privateOnly.ops == ["put folderPart/body personal"] && privateOnly.members("folderPart") == [Self.walk, Self.run, Self.resting, Self.pulse])
        let same = await world.step { got = $0.setAreaMembers(world.body, world.order(world.body)) }
        #expect(got == Self.ok && same.ops.isEmpty)

        let added = await world.step { got = $0.toggleFolderMember(world.body, memberUri: Self.swim) }
        #expect(got == Self.ok && added.members("folder") == [Self.walk, Self.run, Self.swim])
        #expect(added.members("folderPart") == [Self.walk, Self.run, Self.resting, Self.pulse, Self.swim])

        let renamed = await world.step { got = $0.updateFolder(world.body, ["name": .set("  Body and mind  ")]) }
        #expect(got == nil && renamed.ops == ["put folder/body"] && renamed.record("folder")?["name"] == "Body and mind")
        #expect(renamed.members("folder") == [Self.walk, Self.run, Self.swim])
        let whole = World.list([Self.walk, Self.run, Self.resting, Self.pulse, Self.swim])
        let both = await world.step { got = $0.updateFolder(world.body, ["name": .set("Body"), "members": .set(whole)]) }
        #expect(got == Self.ok && both.ops == ["put folder/body"] && both.record("folder")?["name"] == "Body")

        let last = await world.step { got = $0.setAreaMembers(world.body, [Self.walk, Self.run, Self.swim]) }
        #expect(got == Self.ok && last.ops == ["delete folderPart/body personal"] && world.store.folderPart(of: world.body) == nil)
    }

    /// Taken out, and what the part holds stays where it is.
    @Test func toggledOut() async {
        let world = await World.signedIn()
        let out = await world.step { $0.toggleFolderMember(world.body, memberUri: Self.resting) }
        #expect(out.ops == ["put folderPart/body personal"] && out.members("folderPart") == [Self.run, Self.walk, Self.pulse])
        let first = await world.step { $0.toggleFolderMember(world.home, memberUri: Self.resting) }
        #expect(first.ops == ["put folderPart/home personal"] && first.members("folderPart") == [Self.swim, Self.resting], "a plain area's first private one")
    }

    /// A group's name is written into its space as it always was.
    @Test func aGroupsName() async throws {
        let world = await World.signedIn()
        let crew = try #require(world.store.folders.first { $0.rkey == "d1" })
        var got: AreaWriteResult?
        let step = await world.step { got = $0.setAreaMembers(crew, []) }
        #expect(got == Self.ok && step.ops == ["put folder/d1 group"])
        #expect(world.store.setAreaMembers(V.row("folder", "x", uri: "at://did:plc:mira/\(V.ns).folder/x"), []) == AreaWriteResult(ok: false), "someone else's")
    }

    /// A plain area's edit keeps every other member where the record lists it,
    /// one that is gone and a board too: only what changed is written.
    @Test func aPlainOne() async throws {
        let world = World()
        let members = [Self.swim, World.gone, World.dash]
        world.parts.put("folder", "home", World.folder("Home", members))
        await world.parts.signIn()
        let before = world.home.value
        var got: AreaWriteResult? = Self.ok
        let added = await world.step { got = $0.toggleFolderMember(world.home, memberUri: Self.run) }
        var expected = before
        expected["members"] = World.list(members + [Self.run])
        expected["updatedAt"] = added.record("folder")?["updatedAt"]
        #expect(got == nil && added.ops == ["put folder/home"] && added.record("folder") == expected)
        let swim = try #require(world.store.currentTracker(Self.swim))
        world.parts.offline()
        await world.store.deleteTracker(swim)
        #expect(World.members(world.home.value) == [World.gone, World.dash, Self.run])
        #expect(PartsWorld.Step(queued: world.app.queued.filter { $0.collection.contains("folder") }).ops == ["put folder/home"])
    }

    // MARK: Deleting

    @Test func deletedAndUndone() async throws {
        let world = await World.signedIn(), before = world.body
        var deletion: AreaDeletion?
        let gone = await world.step { deletion = $0.deleteFolder(world.body) }
        #expect(gone.ops == ["delete folder/body", "delete folderPart/body personal"] && deletion?.folder == before && deletion?.part?.rkey == "body")
        #expect(!world.store.folders.contains { $0.rkey == "body" } && world.store.folderParts.isEmpty)
        let undo = try #require(deletion)
        let back = await world.step { $0.restoreArea(undo) }
        #expect(back.ops == ["put folder/body", "put folderPart/body personal"] && back.namesNoSpace)
        let folder = try #require(back.record("folder")), part = try #require(back.record("folderPart"))
        #expect(World.members(folder) == [Self.run, Self.walk] && folder["createdAt"] == .string(World.t0) && folder["name"] == "Body")
        #expect(folder["updatedAt"] != .string(World.t0) && part["createdAt"] == .string(World.t0))
        #expect(World.members(part) == [Self.run, Self.resting, Self.walk, Self.pulse] && world.order(world.body) == World.members(part))
    }

    /// Undone before it was sent: the puts take the deletes' place.
    @Test func undoneInTheQueue() async {
        let world = await World.signedIn()
        let step = await world.step { store in
            if let deletion = store.deleteFolder(world.body) { store.restoreArea(deletion) }
        }
        #expect(step.ops == ["put folder/body", "put folderPart/body personal"] && world.store.folders.count == 3)
    }

    /// The parts read and none held: another device may have made one since.
    @Test func deletedBlind() async {
        let world = await World.signedIn()
        var deletion: AreaDeletion?
        let step = await world.step { deletion = $0.deleteFolder(world.home) }
        #expect(step.ops == ["delete folder/home", "delete folderPart/home personal"] && deletion?.part == nil)
    }

    /// With no part space, only the folder's.
    @Test func deletedPlain() async throws {
        let world = await World.signedIn(.off), body = world.body
        var deletion: AreaDeletion?
        let gone = await world.step { deletion = $0.deleteFolder(body) }
        #expect(gone.ops == ["delete folder/body"] && deletion == AreaDeletion(folder: body))
        let undo = try #require(deletion)
        let back = await world.step { $0.restoreArea(undo) }
        #expect(back.ops == ["put folder/body"] && back.record("folder")?["name"] == "Body" && back.record("folder")?["createdAt"] == .string(World.t0))
    }

    /// Before the parts are read, the host's stays: an Undo couldn't put it
    /// back.
    @Test func deletedBeforeThePartsAreRead() async throws {
        let world = World()
        world.parts.down.parts = [.folderPart]
        await world.parts.signIn()
        #expect(world.store.areaGate(for: world.body) == .loading)
        var deletion: AreaDeletion?
        let gone = await world.step { deletion = $0.deleteFolder(world.body) }
        #expect(gone.ops == ["delete folder/body"] && deletion?.part == nil)
        let undo = try #require(deletion)
        #expect(await world.step { $0.restoreArea(undo) }.ops == ["put folder/body"])
        #expect(world.hostMembers("folderPart", "body") == [Self.run, Self.resting, Self.walk, Self.pulse])
    }

    /// A tracker deleted goes from the areas holding it, through the part.
    @Test func itsTrackerDeleted() async throws {
        let world = await World.signedIn()
        func deleted(_ uri: String) async throws -> PartsWorld.Step {
            let tracker = try #require(world.store.currentTracker(uri))
            world.parts.offline()
            await world.store.deleteTracker(tracker)
            let step = PartsWorld.Step(queued: world.app.queued.filter { $0.collection.contains("folder") })
            await world.parts.drain()
            return step
        }
        let resting = try await deleted(Self.resting)
        #expect(resting.ops == ["put folderPart/body personal"] && resting.members("folderPart") == [Self.run, Self.walk, Self.pulse])
        let walk = try await deleted(Self.walk)
        #expect(walk.ops == ["put folder/body", "put folderPart/body personal"] && walk.members("folder") == [Self.run])
        #expect(world.heldMembers(world.body) == [Self.run, Self.pulse])
    }

    /// A challenge deleted, or someone else's left, goes from your areas; your
    /// own left stays.
    @Test func itsChallenge() async throws {
        func challenges() async -> World {
            let world = World()
            world.parts.put("folder", "body", World.folder("Body", [Self.run, Self.walk, World.mine]))
            world.parts.put("folder", "home", World.folder("Home", [Self.swim, World.mine, World.theirs]))
            world.parts.put("folderPart", "body", World.part("body", [Self.run, Self.resting, Self.walk, Self.pulse, World.mine]), space: V.personal)
            world.parts.put("challenge", "mine", ["$type": .string("\(V.ns).challenge"), "name": "Mine", "createdAt": .string(World.t0)])
            for (rkey, challenge, tracker) in [("p1", World.mine, Self.run), ("p2", World.theirs, Self.swim)] {
                world.parts.put("challengeParticipant", rkey, ["$type": .string("\(V.ns).challengeParticipant"), "challenge": .string(challenge),
                                                               "tracker": .string(tracker), "joinedAt": .string(World.t0), "createdAt": .string(World.t0)])
            }
            await world.parts.signIn()
            return world
        }
        let world = await challenges()
        let mine = try #require(world.store.challenges.first { $0.uri == World.mine })
        #expect(world.store.participations.count == 2)
        let gone = await world.step { $0.deleteChallenge(mine) }
        #expect(gone.ops.first == "delete challenge/mine" && Set(gone.ops) == ["delete challenge/mine", "put folder/home", "put folder/body", "put folderPart/body personal"])
        #expect(gone.members("folder", "home") == [Self.swim, World.theirs] && gone.members("folder", "body") == [Self.run, Self.walk])
        #expect(gone.members("folderPart") == [Self.run, Self.resting, Self.walk, Self.pulse] && gone.namesNoSpace)

        let other = await challenges()
        #expect(await other.step { $0.leaveChallenge(World.mine) }.ops == ["delete challengeParticipant/p1"])
        let left = await other.step { $0.leaveChallenge(World.theirs) }
        #expect(left.ops == ["delete challengeParticipant/p2", "put folder/home"] && left.members("folder") == [Self.swim, World.mine])
    }

    /// Before a load a member the store doesn't hold may only be unread, so an
    /// edit keeps it; after one it is gone.
    @Test func whatItLacks() async {
        let world = World()
        world.parts.put("folder", "body", World.folder("Body", [Self.run, World.gone, Self.walk]))
        await world.parts.signIn()
        await world.parts.relaunch()
        #expect(world.store.loadedAt == nil && world.store.areaGate(for: world.body) == .ready)
        let painted = await world.step { $0.toggleFolderMember(world.body, memberUri: Self.walk) }
        #expect(painted.members("folder") == [Self.run, World.gone] && painted.members("folderPart") == [Self.run, Self.resting, Self.pulse, World.gone])
        await world.parts.reload()
        let loaded = await world.step { $0.toggleFolderMember(world.body, memberUri: Self.walk) }
        #expect(loaded.members("folder") == [Self.run, Self.walk] && loaded.members("folderPart") == [Self.run, Self.resting, Self.pulse, Self.walk])
    }

    // MARK: The last private one taken out, before the parts are read

    /// An area holding one private tracker, its part held from the snapshot
    /// alone.
    private func snapshotOnly() async -> World {
        let world = await World.signedIn()
        await world.step { $0.setAreaMembers(world.body, [Self.run, Self.resting]) }
        world.parts.down.parts = [.folderPart]
        await world.parts.signIn()
        return world
    }

    /// The part goes with it, and this area's is known to be gone, so its Undo
    /// isn't refused.
    @Test func takenOutAndUndone() async {
        let world = await snapshotOnly(), before = world.store.folderPart(of: world.body)?.value["createdAt"]
        #expect(world.store.folderPartsAt == nil && world.order(world.body) == [Self.run, Self.resting] && before != nil)
        let out = await world.step { $0.setAreaMembers(world.body, [Self.run]) }
        #expect(out.ops == ["delete folderPart/body personal"] && world.hostMembers("folderPart", "body") == nil)
        #expect(world.store.areaGate(for: world.body) == .ready && world.store.areaGate(for: world.home) == .loading)
        var got: AreaWriteResult?
        let undo = await world.step { got = $0.setAreaMembers(world.body, [Self.run, Self.resting]) }
        #expect(got == Self.ok && undo.said.isEmpty && undo.ops == ["put folderPart/body personal"])
        #expect(world.order(world.body) == [Self.run, Self.resting] && world.hostMembers("folderPart", "body") == [Self.run, Self.resting])
        #expect(world.store.folderPart(of: world.body)?.value["createdAt"] == before)
    }

    /// The same with the delete not sent yet.
    @Test func undoneBeforeItIsSent() async {
        let world = await snapshotOnly()
        let step = await world.step {
            $0.setAreaMembers(world.body, [Self.run])
            #expect($0.setAreaMembers(world.body, [Self.run, Self.resting]) == Self.ok)
        }
        #expect(step.ops == ["put folderPart/body personal"] && step.said.isEmpty)
        #expect(world.hostMembers("folderPart", "body") == [Self.run, Self.resting])
    }

    /// The area deleted then: only its folder, no part's delete sent blind. The
    /// next session waits for the parts again.
    @Test func takenOutThenDeleted() async {
        let world = await snapshotOnly()
        await world.step { $0.setAreaMembers(world.body, [Self.run]) }
        #expect(await world.step { $0.deleteFolder(world.body) }.ops == ["delete folder/body"])
        let next = await snapshotOnly()
        await next.step { $0.setAreaMembers(next.body, [Self.run]) }
        await next.parts.signIn()
        #expect(next.store.areaGate(for: next.body) == .loading)
    }

    // MARK: Where the part can't be written

    /// The parts not read: a private one added is left out and said.
    @Test func loading() async {
        let world = World()
        world.parts.down.parts = [.folderPart]
        await world.parts.signIn()
        var got: AreaWriteResult?
        let step = await world.step { got = $0.setAreaMembers(world.home, [Self.swim, Self.resting]) }
        #expect(got == AreaWriteResult(ok: true, refused: [Self.resting]) && step.ops.isEmpty && step.said == [Self.loadingWords])
        #expect(World.members(world.home.value) == [Self.swim])
    }

    /// Spaces off, a part held: its private ones keep their slots, only the
    /// folder is written, and the copy here follows.
    @Test func unavailable() async throws {
        let world = await World.signedIn()
        await world.parts.signIn(.off)
        let area = world.store.areaMembers(of: world.body)
        #expect(area.unavailable == [Self.resting, Self.pulse] && area.order == [Self.run, Self.resting, Self.walk, Self.pulse])
        #expect(world.store.areaGate(for: world.body) == .unavailable && world.store.folderPartsAt == nil)
        #expect(world.store.areaPartsState == AreaPartsState(partSpace: nil, read: false, reachable: false, privateRead: false))
        var got: AreaWriteResult?
        let moved = await world.step { got = $0.setAreaMembers(world.body, [Self.walk, Self.resting, Self.run, Self.pulse]) }
        #expect(got == Self.ok && moved.ops == ["put folder/body"] && moved.members("folder") == [Self.walk, Self.run])
        let copy = try #require(world.store.folderPart(of: world.body)).value
        #expect(World.members(copy) == [Self.walk, Self.resting, Self.run, Self.pulse])
        #expect(copy["createdAt"] == .string(World.t0) && copy["updatedAt"] == .string(World.t0))

        let added = await world.step { got = $0.setAreaMembers(world.home, [Self.swim, Self.resting]) }
        #expect(got == AreaWriteResult(ok: true, refused: [Self.resting]) && added.ops.isEmpty && added.said == [Self.unavailableWords])

        var deletion: AreaDeletion?
        let gone = await world.step { deletion = $0.deleteFolder(world.body) }
        #expect(gone.ops == ["delete folder/body"] && world.store.folderParts.isEmpty)
        #expect(World.members(deletion?.part?.value) == [Self.walk, Self.resting, Self.run, Self.pulse])
        let undo = try #require(deletion)
        let back = await world.step { $0.restoreArea(undo) }
        #expect(back.ops == ["put folder/body"] && world.heldMembers(world.body) == [Self.walk, Self.resting, Self.run, Self.pulse])
        #expect(world.hostMembers("folderPart", "body") == [Self.run, Self.resting, Self.walk, Self.pulse], "never touched")
    }

    @Test func unavailableTakesOneOut() async {
        let world = await World.signedIn()
        await world.parts.signIn(.off)
        let step = await world.step { $0.setAreaMembers(world.body, world.order(world.body).filter { $0 != Self.walk }) }
        #expect(step.ops == ["put folder/body"] && step.members("folder") == [Self.run] && world.heldMembers(world.body) == [Self.run, Self.resting, Self.pulse])
    }

    /// Spaces work and none is personal: there is no part anywhere.
    @Test func noPersonalSpace() async {
        let world = World()
        world.app.spaces.update { $0.status = .ready; $0.supported = true; $0.reason = nil; $0.personal = nil }
        await world.app.signIn()
        #expect(world.store.folderPartsAt != nil && world.store.folderParts.isEmpty && world.store.areaGate(for: world.home) == .unavailable)
        #expect(world.store.areaPartsState == AreaPartsState(partSpace: nil, read: true, reachable: false, privateRead: true))
    }

    /// A folder from before the leak rule names a private tracker itself. An
    /// edit moves it to the part, or, where there is no part to write, is
    /// refused whole rather than losing it.
    @Test func fromBeforeTheLeakRule() async {
        func legacy(_ known: PartsWorld.Spaces, unread: Bool = false) async -> World {
            let world = World()
            world.parts.put("folder", "legacy", World.folder("Old", [Self.run, Self.resting]))
            if unread { world.parts.down.parts = [.folderPart] }
            await world.parts.signIn(known)
            return world
        }
        let world = await legacy(.ready)
        let renamed = await world.step { $0.updateFolder(world.area("legacy"), ["name": .set("Older")]) }
        #expect(renamed.ops == ["put folder/legacy", "put folderPart/legacy personal"] && renamed.namesNoSpace)
        #expect(renamed.record("folder")?["name"] == "Older" && renamed.members("folder") == [Self.run] && renamed.members("folderPart") == [Self.run, Self.resting])

        for (world, gate, words) in [(await legacy(.ready, unread: true), AreaPartGate.loading, Self.loadingWords),
                                     (await legacy(.off), .unavailable, Self.unavailableWords)] {
            let before = world.area("legacy")
            #expect(world.store.areaGate(for: before) == gate)
            for patch in 0 ..< 2 {
                var got: AreaWriteResult?
                let step = await world.step {
                    got = patch == 0 ? $0.toggleFolderMember(before, memberUri: Self.swim) : $0.updateFolder(before, ["name": .set("Older")])
                }
                #expect(got == AreaWriteResult(ok: false, refused: [Self.resting]) && step.ops.isEmpty && step.said == [words])
                #expect(world.area("legacy") == before)
            }
        }
    }

    /// One whose part lists it too has it kept there, so the edit goes on.
    @Test func namedInBoth() async {
        let world = World()
        world.parts.put("folder", "body", World.folder("Body", [Self.run, Self.resting]))
        await world.parts.signIn()
        await world.parts.signIn(.off)
        var got: AreaWriteResult?
        let step = await world.step { got = $0.toggleFolderMember(world.body, memberUri: Self.swim) }
        #expect(got == Self.ok && step.ops == ["put folder/body"] && step.members("folder") == [Self.run, Self.swim] && step.said.isEmpty)
        #expect(world.heldMembers(world.body)?.contains(Self.resting) == true)
    }

    /// A restored one from before the leak rule comes back without the name.
    @Test func restoredWithoutASpace() async {
        let world = await World.signedIn()
        let old = V.row("folder", "legacy", World.folder("Old", [Self.run, Self.resting]))
        let step = await world.step { $0.restoreArea(AreaDeletion(folder: old)) }
        #expect(step.ops == ["put folder/legacy"] && step.members("folder") == [Self.run])
    }

    // MARK: The parts read

    /// A part whose folder is gone goes, once two loads in a row have read both
    /// the folders and the parts and found it so.
    @Test func swept() async {
        let world = World()
        world.parts.put("folderPart", "old", World.part("old", [Self.resting]), space: V.personal)
        world.parts.down.reads = [.folder]
        await world.parts.signIn()
        #expect(world.app.services.writes.isEmpty)
        world.parts.down.reads = []
        world.parts.down.parts = [.folderPart]
        await world.parts.signIn()
        #expect(world.app.services.writes.isEmpty && world.hostMembers("folderPart", "old") != nil)
        world.parts.down.parts = []
        await world.parts.signIn()
        #expect(world.parts.queued("old").isEmpty && world.store.folderParts.map(\.rkey) == ["body"])
        await world.store.load()
        await world.app.settle()
        #expect(world.parts.queued("old") == ["delete folderPart"])
        await world.parts.drain()
        #expect(world.parts.sent() == ["delete folderPart/old"] && world.store.folderParts.map(\.rkey) == ["body"])
        #expect(world.hostMembers("folderPart", "old") == nil && world.hostMembers("folderPart", "body") != nil)
    }

    /// A read of the parts that fails holds them, and never counts towards
    /// believing a space's trackers gone.
    @Test func heldWhenUnread() async {
        let world = await World.signedIn(), store = world.store
        let partsAt = store.folderPartsAt, loadedAt = store.loadedAt
        world.parts.down.parts = [.folderPart]
        func load() async {
            world.app.clock.advance(seconds: 60)
            await store.load()
            await world.app.settle()
        }
        await load()
        #expect(store.folderParts.map(\.rkey) == ["body"] && store.folderPartsAt == partsAt && store.loadedAt != loadedAt)
        #expect(store.areaGate(for: world.body) == .ready)
        for _ in 0 ..< 4 { await load() }
        let believed = store.loadedAt
        world.parts.down.parts = [.folderPart, .number]
        await load()
        #expect(store.currentTracker(Self.resting) != nil && store.loadedAt == believed)
    }

    /// A part queued offline outlives the load that finds the host without it.
    @Test func aQueuedPartSurvivesALoad() async {
        let world = await World.signedIn()
        world.parts.offline()
        world.store.setAreaMembers(world.home, [Self.swim, Self.resting])
        world.app.network.isOnline = true
        await world.store.load()
        #expect(world.heldMembers(world.home) == [Self.swim, Self.resting] && world.parts.queued() == ["put folderPart/home"])
        await world.parts.drain()
        #expect(world.hostMembers("folderPart", "home") == [Self.swim, Self.resting])
    }

    // MARK: What is refused

    @Test func backstops() async {
        let world = await World.signedIn()
        let part = World.part("body", [Self.run, Self.resting])
        func put(_ collection: String, _ rkey: String, _ record: JSONObject, _ space: String?) async -> PartsWorld.Step {
            await world.step { $0.enqueuePut("\(V.ns).\(collection)", rkey, record, space: space) }
        }
        var unlisted = part
        unlisted["members"] = nil
        for step in [await put("folderPart", "body", part, nil), await put("folderPart", "body", part, V.group),
                     await put("folderPart", "home", part, V.personal), await put("folderPart", "body", unlisted, V.personal),
                     await put("folderPart", "body", World.part("body", [Self.run, Self.crew]), V.personal),
                     await put("folder", "body", World.folder("Body", [Self.run, Self.resting]), nil)] {
            #expect(step.ops.isEmpty && step.said == [StoreRefusal.privateLeak.message])
        }
        let fine = await put("folderPart", "body", part, V.personal)
        #expect(fine.ops == ["put folderPart/body personal"] && fine.said.isEmpty)
        #expect(await put("folder", "d1", World.folder("Crew", [Self.crew]), V.group).ops == ["put folder/d1 group"])

        var made: RepoRecord? = V.row("folder", "x")
        let leak = await world.step { made = $0.createFolder(["name": "Leak", "description": .string(Self.resting), "members": World.list([Self.run])]) }
        #expect(made == nil && leak.ops.isEmpty && leak.said == [StoreRefusal.privateLeak.message])
        #expect(!world.store.folders.contains { $0.value["name"] == "Leak" })
    }

    /// One queued with no space, however it came there, is never sent.
    @Test func aStrayPart() async {
        let world = await World.signedIn()
        world.parts.queue(V.op("stray", "folderPart", "zz", World.part("zz", [Self.resting])))
        world.app.services.forgetCalls()
        world.app.toasts.clear()
        await world.parts.drain()
        #expect(world.app.services.writes.isEmpty && world.app.queued.isEmpty && world.app.messages.contains(StoreRefusal.privateLeak.message))
    }

    @Test func theWords() {
        #expect(Areas.privateUnsavedWords(["Resting", "Pulse"], .loading)
            == "Resting and Pulse weren’t saved in the area: they’re kept in your private space, which hasn’t loaded yet.")
        #expect(Areas.privateUnsavedWords(["Resting", "Pulse", "Sleep"], .unavailable)
            == "Resting, Pulse and Sleep weren’t saved in the area: they’re kept in your private space, which isn’t available here.")
        #expect(Areas.privateUnsavedWords(["", " "], .unavailable) == Self.unavailableWords)
        #expect(Areas.privateUnsavedWords([], .unavailable) == Self.unavailableWords)
    }

    /// The readers with no account. What the actions do is `StoreCoreTests`'.
    @Test func signedOut() {
        let store = StoreWorld().store, body = V.row("folder", "body", World.folder("Body", [Self.run]))
        #expect(store.folderPart(of: body) == nil && store.areas(containing: Self.run).isEmpty && store.areaMembers(of: body).members.isEmpty)
        #expect(store.areaPartsState.partSpace == nil && store.areaGate(for: body) == .unavailable)
    }
}
