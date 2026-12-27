// The writes of a form's rows the host turned down, or may have taken
// (docs/ios/port/02-store.md §3.4, vectors §5.32; `check-spaces.mjs` "a part
// op's versions", "a write that may have landed", "after a refusal"): each one
// lost a private value once, and none does. The areas' are
// `AreasRefusalTests`.

import Testing
@testable import TrackerKit

@MainActor @Suite struct PartsRefusalTests {
    typealias World = PartsWorld
    typealias Kept = PartsWorld.Kept

    static let v150 = Kept(host: 150, row: 150), wt70 = Kept(host: 70, row: 70)
    static let whole: World.Cells = [("km", 10), ("hr", 150), ("wt", 70)]
    static let landedAlone = World.At(entry: true, part: false, left: ["entryPart"])
    static let lostAnswer = World.At(entry: true, part: false, left: ["entry", "entryPart"])

    // MARK: A part's versions

    @Test func versionsLanded() async {
        let world = await World.signedIn()
        #expect(world.at(await world.landedRow()) == Self.landedAlone)
    }

    /// The host's none is pruned: the write it rode with landed.
    @Test func deleteOverPut() async {
        let world = await World.signedIn(), rkey = await world.landedRow()
        world.setColumn("hr", "public")
        world.edit(rkey, note: "windy")
        let part = world.op("entryPart", rkey)
        #expect(part?.type == .delete && part?.versions?.map(\.type) == [.put, .delete])
        #expect(part?.versions?.contains { $0.host == true } == false)
        // `b1Vis`.
        await world.refuse()
        #expect(world.kept(rkey) == Self.v150)
    }

    @Test func b1Clear() async {
        let world = await World.signedIn(), rkey = await world.landedRow()
        world.edit(rkey, [("km", 10)], note: "cleared")
        await world.refuse()
        #expect(world.kept(rkey) == Self.v150)
    }

    /// A smaller put over the put.
    @Test func b1Wt() async {
        let world = await World.signedIn()
        await world.addWeight()
        let rkey = await world.landedRow(Self.whole)
        world.setColumn("hr", "public")
        world.edit(rkey, note: "windy")
        await world.refuse()
        #expect(world.kept(rkey) == Self.v150 && world.kept(rkey, "wt") == Self.wt70)
    }

    @Test func cDel() async {
        let world = await World.signedIn(), rkey = await world.landedRow()
        world.delete(rkey)
        await world.refuse()
        #expect(world.kept(rkey) == Self.v150 && world.hostEntry(rkey) != nil)
    }

    @Test func cChain3() async {
        let world = await World.signedIn(), rkey = await world.landedRow()
        world.edit(rkey, [("km", 10), ("hr", 160)], note: "two")
        await world.drain()
        world.offline()
        #expect(world.hostEntry(rkey)?["note"] == "two" && world.hostPart(rkey) == nil)
        world.setColumn("hr", "public")
        world.edit(rkey, note: "three")
        await world.refuse()
        #expect(world.kept(rkey) == Kept(host: 160, row: 160))
    }

    /// Nothing is known any more of the write that landed.
    @Test func cRelogin() async {
        let world = await World.signedIn(), rkey = await world.landedRow()
        await world.signIn()
        world.offline()
        world.setColumn("hr", "public")
        world.edit(rkey, note: "windy")
        await world.refuse()
        #expect(world.kept(rkey) == Self.v150)
    }

    /// A ride imported, its part still to go, then the same file again with
    /// Heart rate public.
    @Test func cImport() async {
        let world = await ImportWorld.signedIn(), parts = world.parts, cycling = ImportWorld.cycling
        let rkey = ImportWorld.rkey("fit:c3", "2026-10-12")
        let file = [ImportWorld.read(rkey, "2026-10-12", ImportWorld.ride(("hr", 139)), end: "08:10")]
        parts.offline()
        world.store.importWorkouts(world.tracker(cycling), file, now: ImportWorld.date("2026-10-20T09:00:00Z"))
        parts.down.space = 503
        await parts.drain()
        parts.offline()
        #expect(parts.at(rkey) == Self.landedAlone)
        world.set(cycling, routes: .private)
        world.app.clock.advance(ms: 5)
        world.store.importWorkouts(world.tracker(cycling), file, now: ImportWorld.date("2026-10-21T09:00:00Z"))
        #expect(parts.op("entryPart", rkey)?.type == .delete)
        await parts.refuse()
        #expect(parts.kept(rkey, of: cycling) == Kept(host: 139, row: 139))
    }

    /// The same workout from another file, its entry refused: the host's part
    /// stays as it was, its route too.
    @Test func importedAgain() async {
        let world = await ImportWorld.signedIn(), parts = world.parts, cycling = ImportWorld.cycling, rkey = ImportWorld.c1
        parts.offline()
        world.app.clock.advance(ms: 5)
        world.store.importWorkouts(world.tracker(cycling), [ImportWorld.read(rkey, "2026-10-05", ImportWorld.ride(("hr", 139)))],
                                   now: ImportWorld.date("2026-10-20T09:00:00Z"))
        #expect(parts.queued(rkey) == ["put entry", "put entryPart"])
        let host = parts.op("entryPart", rkey)?.versions?.first
        #expect(host?.host == true && host?.record == world.c1Part)
        await parts.refuse()
        #expect(parts.kept(rkey, of: cycling) == Kept(host: 151, row: 151) && parts.hostPart(rkey)?["route"] == .object(world.c1Route))
    }

    /// Edited while the part's first put is out.
    @Test func b2Two() async {
        let world = await World.signedIn()
        await world.addWeight()
        world.offline()
        let rkey = world.add(Self.whole)
        let put = world.services.hold { $0.puts(.entryPart) && $0.rkey == rkey }
        world.online()
        let pass = Task { await world.store.flush() }
        await world.app.settle()
        #expect(put.isWaiting)
        world.setColumn("hr", "public")
        world.edit(rkey, note: "windy")
        world.down.writes = [.entry: 400]
        put.open()
        await pass.value
        await world.refuse()
        #expect(world.kept(rkey) == Self.v150 && world.kept(rkey, "wt") == Self.wt70)
    }

    /// Refused while a newer edit waits, then that one too.
    @Test func b5Refuse2() async {
        let world = await World.signedIn()
        await world.addWeight()
        world.offline()
        let rkey = world.add(Self.whole)
        await world.drain()
        world.offline()
        world.edit(rkey, [("km", 10), ("hr", 150), ("wt", 71)])
        let put = world.services.hold { $0.puts(.entry) && $0.rkey == rkey }
        world.services.forgetCalls()
        world.online()
        let pass = Task { await world.store.flush() }
        await world.app.settle()
        #expect(put.isWaiting)
        world.setColumn("hr", "public")
        world.edit(rkey, note: "windy")
        put.open(StoreWorld.error(400))
        await pass.value
        await world.refuse()
        #expect(world.kept(rkey) == Self.v150 && world.kept(rkey, "wt") == Self.wt70)
        #expect(!world.sent(rkey).contains { $0.hasSuffix("entryPart") })
    }

    /// `b3Direct` and `v8`: no pass can start inside an edit here, so one right
    /// after it takes the entry and its part together.
    @Test func aPassRightAfterTheEdit() async {
        let world = await World.signedIn()
        world.setColumn("hr", "public")
        await world.drain()
        world.down.writes = [.entry: 400]
        world.edit("r1", note: "one")
        await world.store.flush()
        #expect(world.at("r1") == World.At(entry: true, part: true, left: []))
        world.down.writes = [:]
        await world.app.settle()
        await world.reload()
        #expect(world.kept("r1") == Self.v150)
    }

    @Test func v9Note() async {
        let world = await World.signedIn(), rkey = await world.lostRow()
        #expect(world.at(rkey) == Self.lostAnswer)
        world.edit(rkey, note: "windy")
        await world.refuse()
        #expect(world.kept(rkey) == Self.v150)
    }

    // MARK: A write that may have landed

    /// `kLost`, `k1Note`: this launch didn't queue the op the edit replaces, so
    /// the edit starts a stamp of its own.
    @Test func k1Note() async throws {
        let world = await World.signedIn(), rkey = await world.lostRow()
        #expect(world.at(rkey) == Self.lostAnswer)
        let since = try #require(world.op("entry", rkey)?.since)
        await world.relaunch()
        world.edit(rkey, note: "windy")
        #expect(try #require(world.op("entry", rkey)?.since) > since)
        await world.refuse()
        #expect(world.kept(rkey) == Self.v150)
    }

    @Test func k1Hr() async {
        let world = await World.signedIn(), rkey = await world.lostRow()
        await world.relaunch()
        world.edit(rkey, [("km", 10), ("hr", 160)])
        await world.refuse()
        #expect(world.kept(rkey) == Self.v150)
    }

    /// `k1bChecking`, `k1bNoAnswer`.
    @Test(arguments: [World.Spaces.checking, .noAnswer])
    func k1b(_ known: World.Spaces) async {
        let world = await World.signedIn(), rkey = await world.lostRow()
        await world.relaunch(known)
        world.edit(rkey, note: "windy")
        await world.refuse()
        #expect(world.kept(rkey) == Self.v150)
    }

    /// The same op sent again, no edit between.
    @Test func k2Add() async {
        let world = await World.signedIn(), rkey = await world.lostRow()
        #expect(world.at(rkey) == Self.lostAnswer)
        await world.refuse()
        #expect(world.kept(rkey) == Self.v150)
    }

    @Test func k2Relaunch() async {
        let world = await World.signedIn(), rkey = await world.lostRow()
        await world.relaunch()
        await world.refuse()
        #expect(world.kept(rkey) == Self.v150)
    }

    /// Heart rate in the entry, then moved into the part by a write whose
    /// answer is lost.
    @Test func k2Flip() async {
        let world = await World.signedIn()
        world.setColumn("hr", "public")
        await world.drain()
        world.offline()
        let rkey = world.add([("km", 10), ("hr", 150)], on: "2026-10-14")
        await world.drain()
        #expect(World.words(world.hostEntry(rkey)?["fields"]) == ["km 10", "hr 150"] && world.hostPart(rkey) == nil)
        world.setColumn("hr", "private")
        await world.drain()
        world.offline()
        world.edit(rkey, note: "moved")
        await world.drainLosingTheAnswer(rkey)
        #expect(World.words(world.hostEntry(rkey)?["fields"]) == ["km 10"] && world.hostEntry(rkey)?["note"] == "moved")
        #expect(world.at(rkey) == Self.lostAnswer)
        await world.refuse()
        #expect(world.kept(rkey) == Self.v150)
    }

    /// Three rides in one import, the second landing with its answer lost.
    @Test func k2Import() async {
        let world = await ImportWorld.signedIn(), parts = world.parts, cycling = ImportWorld.cycling
        let days = ["2026-10-15", "2026-10-16", "2026-10-17"]
        let file = days.enumerated().map { i, day in
            ImportWorld.read(ImportWorld.rkey("fit:k\(i)", day), day, [("distance", 20_000_000 + i), ("moving", 3600), ("hr", 140 + i)], end: "08:00")
        }
        let rkeys = file.compactMap(\.rkey)
        parts.offline()
        world.store.importWorkouts(world.tracker(cycling), file, now: ImportWorld.date("2026-10-20T09:00:00Z"))
        await parts.drainLosingTheAnswer(rkeys[1])
        #expect(rkeys.map { [parts.at($0).entry, parts.at($0).part] } == [[true, false], [true, false], [false, false]])
        parts.down.rkeys = [rkeys[1]: 400]
        for _ in 0 ..< 3 { await parts.drain() }
        parts.down = World.Down()
        await parts.reload()
        for (i, rkey) in rkeys.enumerated() {
            #expect(parts.hostEntry(rkey) != nil && parts.kept(rkey, of: cycling) == Kept(host: 140 + i, row: 140 + i))
        }
    }

    /// `kSignOutLost`, `kSignOut`.
    @Test func aSignOutWhileTheWriteIsOut() async {
        let world = await World.signedIn()
        world.offline()
        let rkey = world.add([("km", 10), ("hr", 150)], on: "2026-10-14")
        let put = world.services.hold { $0.puts(.entry) && $0.rkey == rkey }
        world.services.loseAnswers { $0.puts(.entry) ? StoreWorld.error(502, "Bad gateway") : nil }
        world.online()
        let pass = Task { await world.store.flush() }
        await world.app.settle()
        #expect(put.isWaiting)
        world.store.reset()
        put.open()
        await pass.value
        await world.app.settle()
        world.services.loseAnswers { _ in nil }
        #expect(world.at(rkey) == Self.lostAnswer)

        world.offline()
        await world.app.signIn()
        world.edit(rkey, note: "windy")
        await world.refuse()
        #expect(world.kept(rkey) == Self.v150)
    }

    /// `snapshotInside`, `snapshotLock`: a pass reads the two edits as one op,
    /// never the first alone.
    @Test func snapshotLock() async {
        let world = await World.signedIn()
        world.offline()
        world.edit("r1", [("km", 10), ("hr", 160)])
        world.online()
        world.down.space = 503
        world.down.writes = [.entry: 400]
        world.services.forgetCalls()
        world.edit("r1", note: "x")
        await world.store.flush()
        #expect(world.sent("r1").isEmpty)
        world.down = World.Down()
        await world.app.settle()
        await world.reload()
        #expect(world.outcome("r1") == .kept150)
        #expect(World.words(world.hostEntry("r1")?["fields"]) == ["km 10"] && world.hostEntry("r1")?["note"] == nil)
    }

    // MARK: After a refusal

    /// `r1Delete`, `r1Clear`: the reload after it can't read the parts, and a
    /// private value is typed: no part is written from nothing.
    @Test(arguments: [true, false])
    func r1(deletes: Bool) async throws {
        let world = await World.signedIn()
        await world.addWeight()
        world.offline()
        let rkey = world.add(Self.whole, on: "2026-10-03")
        await world.drain()
        world.down.writes = [.entry: 400]
        world.down.parts = [.entryPart]
        if deletes { world.delete(rkey) } else { world.edit(rkey, [("km", 10)]) }
        await world.drain()
        world.down = World.Down()
        #expect(world.store.partsAt == nil && world.row(rkey) != nil && world.row(rkey)?.part == nil)

        world.edit(rkey, [("km", 10), ("hr", 160)])
        await world.drain()
        await world.reload()
        #expect(world.kept(rkey) == Self.v150 && world.kept(rkey, "wt") == Self.wt70)
    }

    /// Edited between the refusal and the reload: the edit queues the part too.
    @Test func r3() async {
        let world = await World.signedIn()
        await world.addWeight()
        world.offline()
        let first = world.add(Self.whole, on: "2026-10-03"), second = world.add([("km", 20)], on: "2026-10-04")
        world.down.rkeys = [first: 400]
        let put = world.services.hold { $0.puts(.entry) && $0.rkey == second }
        world.online()
        let pass = Task { await world.store.flush() }
        await world.app.settle()
        #expect(put.isWaiting && world.row(first)?.part != nil && world.queued(first).isEmpty)
        world.edit(first, note: "windy")
        world.down = World.Down()
        put.open()
        await pass.value
        await world.drain()
        await world.reload()
        #expect(world.hostEntry(first)?["note"] == "windy")
        #expect(world.kept(first) == Self.v150 && world.kept(first, "wt") == Self.wt70)
    }

    /// `r4Checking`, `r4NoAnswer`: the clear may have landed, so the part sent
    /// is the two together, and an Undo puts that one back.
    @Test(arguments: [World.Spaces.checking, .noAnswer])
    func r4(_ known: World.Spaces) async throws {
        let world = await World.signedIn()
        await world.addWeight()
        world.offline()
        let rkey = world.add(Self.whole, on: "2026-10-03")
        await world.drain()
        world.offline()
        world.edit(rkey, [("km", 10), ("wt", 70)])
        world.down.writes = [.entry: 400]
        await world.relaunch(known, online: true)
        await world.drain()
        world.down = World.Down()
        #expect(world.value("hr", of: rkey) == 150)

        let back = try #require(world.row(rkey))
        world.store.deleteRow(world.tracker, entry: back)
        world.store.restoreEntry(world.tracker, entry: back)
        await world.drain()
        world.spaces(.ready)
        await world.reload()
        await world.reload()
        #expect(world.kept(rkey) == Self.v150 && world.kept(rkey, "wt") == Self.wt70)
    }

    /// The queue of `r5` and `r6`: the entry carries Weight, the part only Heart rate.
    private func weightMovedOut(_ world: World) async -> String {
        await world.addWeight()
        let rkey = world.add(Self.whole, on: "2026-10-03")
        await world.drain()
        world.offline()
        world.edit(rkey, [("km", 10), ("hr", 160), ("wt", 70)])
        world.setColumn("wt", "public")
        world.edit(rkey, note: "flipped")
        #expect(World.words(world.op("entry", rkey)?.record?["fields"]) == ["km 10", "wt 70"])
        #expect(World.words(world.op("entryPart", rkey)?.record?["fields"]) == ["hr 160"])
        return rkey
    }

    /// The row as the host has it, with no part joined.
    private func expectBare(_ world: World, _ rkey: String) {
        #expect(world.store.partsAt == nil && world.row(rkey)?.part == nil)
        #expect(World.words(world.row(rkey)?.value["fields"]) == ["km 10"])
    }

    private func expectWhole(_ world: World, _ rkey: String) {
        #expect(world.hostEntry(rkey)?["note"] == "windy")
        #expect(world.kept(rkey) == Self.v150 && world.kept(rkey, "wt") == Self.wt70)
    }

    /// `r5Note`, `r5Flip`: the refused write's part, which lacks Weight, is
    /// never joined to the host's entry nor put over the host's part.
    @Test(arguments: [false, true])
    func r5(privateAgain: Bool) async {
        let world = await World.signedIn(), rkey = await weightMovedOut(world)
        world.down.writes = [.entry: 400]
        world.down.parts = [.entryPart]
        await world.drain()
        world.down.writes = [:]
        expectBare(world, rkey)
        if privateAgain { world.setColumn("wt", "private") }
        world.edit(rkey, note: "windy")
        await world.drain()
        world.down = World.Down()
        await world.reload()
        expectWhole(world, rkey)
    }

    /// The app closes while the pass is still out, before the reload.
    @Test func r5Relaunch() async {
        let world = await World.signedIn(), rkey = await weightMovedOut(world)
        let second = world.add([("km", 20)], on: "2026-10-04")
        world.down.rkeys = [rkey: 400]
        world.down.parts = [.entryPart]
        let put = world.services.hold { $0.puts(.entry) && $0.rkey == second }
        world.online()
        let closed = world.store
        let pass = Task { await closed.flush() }
        await world.app.settle()
        #expect(put.isWaiting)
        world.down.rkeys = [:]
        await world.relaunch(online: true)
        expectBare(world, rkey)
        world.edit(rkey, [("km", 10), ("hr", 170)], note: "windy")
        await world.drain()
        world.down = World.Down()
        await world.reload()
        expectWhole(world, rkey)
        put.open(StoreWorld.error(400))
        await pass.value
    }

    /// `r6`: the same refusal while a load is out, whose reads are back but one.
    @Test func r6() async {
        let world = await World.signedIn(), rkey = await weightMovedOut(world)
        world.down.parts = [.entryPart]
        world.online()
        let bundle = world.services.hold { $0.kind == .read && $0.space != nil }
        let load = Task { await world.store.load() }
        await world.app.settle()
        #expect(bundle.isWaiting)
        #expect(World.words(world.store.entryParts.first { $0.rkey == rkey }?.value["fields"]) == ["hr 160"])
        world.down.writes = [.entry: 400]
        await world.store.flush()
        world.down.writes = [:]
        bundle.open()
        await load.value
        await world.app.settle()
        expectBare(world, rkey)
        world.edit(rkey, note: "windy")
        await world.drain()
        world.down = World.Down()
        await world.reload()
        expectWhole(world, rkey)
    }

    // MARK: A dropped part, afterwards

    /// The row saved again before the reload: its new part is this device's
    /// own once it is sent, so a load that can't read the parts keeps it.
    @Test func aPartSentAfterTheRefusal() async {
        let world = await World.signedIn()
        world.offline()
        world.edit("r1", [("km", 11), ("hr", 199)])
        world.down.writes = [.entry: 400]
        world.down.parts = [.entryPart]
        let read = world.services.hold { $0.kind == .read && $0.collection == TrackerCollection.entry.nsid }
        world.online()
        let pass = Task { await world.store.flush() }
        await world.app.settle()
        #expect(read.isWaiting && world.op("entryPart", "r1") == nil)
        world.down.writes = [:]
        world.edit("r1", [("km", 12), ("hr", 188)])
        read.open()
        await pass.value
        await world.drain()
        #expect(world.app.queued.isEmpty && world.kept("r1") == World.Kept(host: 188, row: 188))
        await world.reload()
        #expect(world.kept("r1") == World.Kept(host: 188, row: 188))
    }

    /// The host's part read whole again after a refusal: it is held from then
    /// on, through a load that can't read the parts.
    @Test func aPartReadAfterTheRefusal() async {
        let world = await World.signedIn()
        world.offline()
        world.edit("r1", [("km", 11), ("hr", 199)])
        await world.refuse()
        #expect(world.kept("r1") == Self.v150)
        world.down.parts = [.entryPart]
        await world.reload()
        #expect(world.kept("r1") == Self.v150)
    }
}
