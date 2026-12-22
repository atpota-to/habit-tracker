// An area's writes the host turned down, or may have taken
// (docs/ios/port/02-store.md §5.32's area rows; `check-spaces.mjs` "a write
// that may have landed", "after a refusal"): each once lost its private
// trackers, or where they sit in its order, and none does.

import Testing
@testable import TrackerKit

@MainActor @Suite struct AreasRefusalTests {
    typealias V = StoreVectors
    typealias World = AreasWorld

    static let run = World.run, walk = World.walk, resting = World.resting

    /// An area where it is kept: on the host, and as its page reads it.
    struct Kept: Equatable {
        var name: String?
        var folder: [String]?
        var part: [String]?
        var order: [String]
    }

    private func kept(_ world: World, _ rkey: String) -> Kept {
        Kept(name: world.parts.hostRecord("folder", rkey)?["name"]?.stringValue, folder: world.hostMembers("folder", rkey),
             part: world.hostMembers("folderPart", rkey), order: world.order(world.area(rkey)))
    }

    static let small = Kept(name: "Body", folder: [run], part: [run, resting], order: [run, resting])
    static let whole = Kept(name: "Body", folder: [run, walk], part: [run, resting, walk], order: [run, resting, walk])

    /// Body made offline, its folder landing with the answer lost; left
    /// offline.
    private func lostArea(_ world: World) async -> String {
        world.parts.offline()
        let area = world.store.createArea(name: "Body", members: [Self.run, Self.resting])
        await world.parts.drainLosingTheAnswer(area?.rkey ?? "", of: .folder)
        return area?.rkey ?? ""
    }

    /// Body made and sent, Run, Resting and Walk.
    private func sentArea(_ world: World) async -> String {
        let area = world.store.createArea(name: "Body", members: [Self.run, Self.resting, Self.walk])
        await world.parts.drain()
        return area?.rkey ?? ""
    }

    @Test func k3Lost() async {
        let world = await World.signedIn(), rkey = await lostArea(world)
        #expect(world.hostMembers("folder", rkey) == [Self.run] && world.hostMembers("folderPart", rkey) == nil)
        #expect(world.parts.queued(rkey) == ["put folder", "put folderPart"])
        // `k2Area`: sent again, and refused.
        await world.parts.refuse(.folder)
        #expect(kept(world, rkey) == Self.small)
    }

    /// Relaunched offline and renamed: a refusal of the rename says nothing of
    /// the folder that landed.
    @Test func k1Area() async {
        let world = await World.signedIn(), rkey = await lostArea(world)
        await world.parts.relaunch()
        world.app.clock.advance(ms: 5)
        world.store.updateFolder(world.area(rkey), ["name": .set("Body and heart")])
        await world.parts.refuse(.folder)
        #expect(kept(world, rkey) == Self.small)
    }

    /// A new order refused: the host's part, which the queue was told of, stays
    /// as it was.
    @Test func reordered() async {
        let world = await World.signedIn(), rkey = await sentArea(world)
        world.parts.offline()
        world.app.clock.advance(ms: 5)
        let sent = world.parts.hostRecord("folderPart", rkey, space: V.personal)
        world.store.setAreaMembers(world.area(rkey), [Self.walk, World.pulse, Self.run])
        #expect(world.parts.queued(rkey) == ["put folder", "put folderPart"])
        let host = world.parts.op("folderPart", rkey)?.versions?.first
        #expect(host?.host == true && host?.record == sent && sent != nil)
        await world.parts.refuse(.folder)
        #expect(kept(world, rkey) == Self.whole)
    }

    /// The same with the parts not read since: the order asked for is still the
    /// one held here, and never reached the host, so asked for again it is
    /// written again, once.
    @Test func askedAgain() async {
        let world = await World.signedIn(), rkey = await sentArea(world), order = [Self.walk, World.pulse, Self.run]
        world.parts.offline()
        world.app.clock.advance(ms: 5)
        world.store.setAreaMembers(world.area(rkey), order)
        world.parts.down.parts = [.folderPart]
        await world.parts.refuse(.folder)
        #expect(world.store.folderPartsAt == nil && world.heldMembers(world.area(rkey)) == order)
        #expect(world.hostMembers("folder", rkey) == Self.whole.folder && world.hostMembers("folderPart", rkey) == Self.whole.part)
        #expect(await world.step { $0.setAreaMembers(world.area(rkey), order) }.ops == ["put folder/\(rkey)", "put folderPart/\(rkey) personal"])
        #expect(await world.step { $0.setAreaMembers(world.area(rkey), order) }.ops.isEmpty)
        #expect(world.hostMembers("folderPart", rkey) == order)
    }

    /// Its delete refused, and the parts not read since: a tracker added waits
    /// for them rather than writing a part without the rest.
    @Test func r2() async {
        let world = await World.signedIn(), rkey = await sentArea(world)
        #expect(kept(world, rkey) == Self.whole)
        world.parts.down.writes = [.folder: 400]
        world.parts.down.parts = [.folderPart]
        world.store.deleteFolder(world.area(rkey))
        await world.parts.drain()
        world.parts.down = PartsWorld.Down()
        #expect(world.store.currentFolder(V.uri("folder", rkey)) != nil && world.store.areaGate(for: world.area(rkey)) == .loading)

        #expect(world.store.toggleFolderMember(world.area(rkey), memberUri: World.pulse) == AreaWriteResult(ok: true, refused: [World.pulse]))
        await world.parts.drain()
        await world.parts.reload()
        #expect(kept(world, rkey) == Self.whole)
    }

    /// Deleted while the spaces were still being asked about, so its part
    /// stayed; a whole load after doesn't sweep it, and the Undo has it back.
    @Test(arguments: [PartsWorld.Spaces.checking, .noAnswer])
    func u1(_ known: PartsWorld.Spaces) async throws {
        let world = await World.signedIn(), rkey = await sentArea(world)
        world.store.reset()
        world.parts.forgetSnapshot()
        await world.parts.signIn(known)
        #expect(world.store.areaGate(for: world.area(rkey)) == .unavailable)
        let deletion = try #require(world.store.deleteFolder(world.area(rkey)))
        await world.parts.drain()
        world.parts.spaces(.ready)
        await world.parts.reload()
        #expect(world.hostMembers("folder", rkey) == nil && world.hostMembers("folderPart", rkey) != nil)
        world.app.clock.advance(ms: 5)
        world.store.restoreArea(deletion)
        await world.parts.drain()
        await world.parts.reload()
        #expect(kept(world, rkey) == Self.whole)
    }

    enum Launch: CaseIterable { case relaunch, signIn, later }

    /// The same, its delete still failing when the parts are read, then refused
    /// for good. `later`: relaunched with the delete queued, so only the queue
    /// says the area may come back.
    @Test(arguments: Launch.allCases)
    func u2(_ launch: Launch) async {
        let world = await World.signedIn(), rkey = await sentArea(world)
        if launch == .signIn {
            world.store.reset()
            world.parts.forgetSnapshot()
            await world.parts.signIn(.checking)
        } else {
            await world.parts.relaunch(.checking, online: true)
        }
        world.parts.down.writes = [.folder: 503]
        world.store.deleteFolder(world.area(rkey))
        await world.parts.drain()
        if launch == .later {
            await world.parts.relaunch(.ready, online: true)
        } else {
            world.parts.spaces(.ready)
            await world.store.load()
            await world.app.settle()
        }
        #expect(world.parts.queued(rkey) == ["delete folder"])
        world.parts.down.writes = [.folder: 400]
        await world.parts.drain()
        await world.parts.drain()
        world.parts.down = PartsWorld.Down()
        await world.parts.reload()
        #expect(kept(world, rkey) == Self.whole)
    }
}
