// The real store over a preview launch (docs/ios/README.md A4.3): every
// variant loads and reads what the web's fixture says
// (`preview-worlds-london.json`), through the preview's own services and
// through the live ones on its transport; what is written stays written; and
// each launch argument that makes something go wrong does, where it should.
// 00 §4.6 names no suite for it.

import Foundation
import Testing
@testable import TrackerKit

@Suite(.enabled(if: PreviewRig.isInRepo, "the app's fixtures aren't here"))
@MainActor struct PreviewStoreTests {
    /// Each variant once, at the first moment it was checked at. A launch with
    /// private fields has the space they are in, or says it is off.
    nonisolated static let variants: [PreviewWorldTests.Check] = {
        var seen: Set<String> = []
        return PreviewWorldTests.checks.filter { !$0.arguments.variant.contains("private-fields") || $0.arguments.spaces == .on }.filter { seen.insert($0.says["fixture"]?.stringValue ?? "").inserted }
    }()

    /// A few with something of their own to read: private parts, imported
    /// routes, another app's records, a clock running, a thousand entries.
    nonisolated static let read = variants.filter { ["artboard", "private-fields", "areas", "routes", "connected", "double-stop", "depth"].contains($0.arguments.variant) }

    @Test func everyVariantIsHere() throws {
        let names = try #require(PreviewRig.json("fixture-default.json")["variants"]?.arrayValue).compactMap(\.stringValue)
        #expect(Set(Self.variants.map(\.arguments.variant)) == Set(names + ["artboard"]))
        #expect(Self.read.count == 7)
    }

    private func names(_ run: PreviewRun, _ isIn: (RepoRecord) -> Bool) -> [String] {
        run.store.trackers.filter(isIn).compactMap { $0.value["name"]?.stringValue }.sorted()
    }

    private func expected(_ check: PreviewWorldTests.Check) -> JSONObject { (check.says["snapshot"]?.objectValue ?? [:]).filter { $0.value.arrayValue?.first != .int(0) } }

    @Test(arguments: variants)
    func theStoreReadsWhatTheWebs(_ check: PreviewWorldTests.Check) async throws {
        var arguments = check.arguments
        arguments.social = false
        let run = try PreviewRun(arguments)
        try await run.start()
        // Drawn from what this device saved, before anything is read.
        #expect(run.store.status == .ready)
        #expect(run.digests == expected(check))
        try await run.loaded()
        #expect(run.digests == expected(check))
        #expect(run.sync.pending == 0 && run.store.error == nil)
    }

    @Test(arguments: read)
    func theLiveServicesReadTheSame(_ check: PreviewWorldTests.Check) async throws {
        var arguments = check.arguments
        arguments.social = false
        arguments.cold = true
        let run = try PreviewRun(arguments, through: .live)
        try await run.start()
        #expect(run.store.status == .loading)
        try await run.loaded()
        #expect(run.digests == expected(check))
    }

    // MARK: Spaces

    @Test(arguments: [PreviewRun.Through.preview, .live])
    func spacesAreRead(_ through: PreviewRun.Through) async throws {
        let run = try PreviewRun(PreviewArguments(cold: true).with { $0.spaces = .on }, through: through)
        try await run.open()
        #expect(run.spaces.supported && run.spaces.groups.map(\.mine) == [true])
        #expect(names(run) { $0.spaceURI != nil } == ["Crew km", "Resting pulse"])
        let did = try #require(run.world.did)
        #expect(try await run.spaceService.ownSpaces(did: did) == [run.spaces.personal].compactMap(\.self) + run.spaces.groups.map(\.uri))
        // As the reference host, for a listing the sign-in's grants don't cover.
        await #expect(throws: (any Error).self) { try await run.client.agent.listSpaces(limit: 1) }
        await #expect(throws: (any Error).self) { try await run.spaceService.listSpaces(.personal) }
    }

    /// `-spaces member`: a group somebody else made, whose list of members is
    /// the one it publishes. `member-closed` publishes none.
    @Test(arguments: [PreviewArguments.Spaces.member, .memberClosed], [PreviewRun.Through.preview, .live])
    func someoneElsesGroup(_ mode: PreviewArguments.Spaces, _ through: PreviewRun.Through) async throws {
        let run = try PreviewRun(PreviewArguments(cold: true).with { $0.spaces = mode }, through: through)
        try await run.open()
        let me = try #require(run.world.did), rowan = "did:plc:preview7member7rowan"
        let group = try #require(run.spaces.groups.first)
        #expect(run.spaces.groups.count == 1 && !group.mine && group.authority == rowan)
        #expect(await run.spaces.loadLabel(group.uri) == "Morning run crew")

        let members = await run.spaces.loadMembers(group.uri), isPublished = mode == .member
        #expect(members.contains { $0.did == me } == isPublished && members.contains { $0.did == rowan } == isPublished && members.isEmpty != isPublished)
        #expect(run.spaces.membersUnread == (isPublished ? [] : [group.uri]))
        // Only its maker's to change, or to ask the host of.
        await #expect(throws: (any Error).self) { try await run.spaceService.listMembers(group.uri) }
        await #expect(throws: (any Error).self) { try await run.spaceService.putMember(group.uri, did: "did:plc:preview7friend7mira") }
        await #expect(throws: (any Error).self) { try await run.spaceService.deleteSpace(group.uri) }

        // Your own tracker in it with what you logged, in a challenge of theirs.
        let own = try #require(run.store.trackers.first { $0.value["name"] == "Crew km" })
        #expect(own.spaceURI == group.uri && SpaceURI.parse(own.uri)?.did == me && run.store.entriesByTracker[own.uri]?.isEmpty == false)
        let field = try await run.spaceService.loadSpaceChallengeField(space: group.uri, substrate: "number")
        #expect(Set(field.trackers.map(\.did)).count > 1 && field.participants.count > 1)
        #expect(field.entriesByTracker[own.uri]?.isEmpty == false)
        let joined = try #require(run.store.participations.first { $0.spaceURI == group.uri }?.value["challenge"]?.stringValue)
        #expect(SpaceURI.parse(joined)?.did == rowan)
        // The personal space is the account's as ever.
        #expect(run.spaces.personal == "at:space/\(me)/\(SpaceType.personal.nsid)/self" && names(run) { $0.spaceURI == run.spaces.personal } == ["Resting pulse"])
    }

    @Test(arguments: [PreviewArguments.Spaces.unset, .off])
    func aHostWithoutSpacesHasNone(_ mode: PreviewArguments.Spaces) async throws {
        let run = try PreviewRun(PreviewArguments("areas").with { $0.spaces = mode })
        try await run.open()
        #expect(run.spaces.status == .unsupported && run.spaces.reason == .backend && run.spaces.personal == nil)
        #expect(run.store.trackers.allSatisfy { $0.spaceURI == nil })
        // Said off, a device that read an area's private part still has it.
        #expect(run.store.folderParts.count == (mode == .off ? 1 : 0))
        #expect(await run.client.initialize().session != nil)
    }

    @Test func aGroupIsReadAcrossItsMembers() async throws {
        let run = try PreviewRun(PreviewArguments().with { $0.spaces = .on })
        try await run.open()
        let group = try #require(run.spaces.groups.first?.uri), me = try #require(run.world.did)
        let members = try await run.spaceService.listMembers(group)
        #expect(members.contains { $0.did == me } && members.count > 1)
        let field = try await run.spaceService.loadSpaceChallengeField(space: group, substrate: "number")
        #expect(Set(field.trackers.map(\.did)).count > 1 && field.participants.count > 1)
        // Its people by name, with nobody else served.
        let people = await BskyService(appView: PublicAppView(hosts: run.hosts, transport: run.world.transport)).getProfiles(members.map(\.did))
        #expect(members.allSatisfy { $0.did == me || people[$0.did]?.displayName.isEmpty == false })
    }

    // MARK: Writing

    @Test func aWriteStaysWritten() async throws {
        let run = try PreviewRun(PreviewArguments(social: true))
        try await run.open()
        let did = try #require(run.world.did)
        let water = try #require(run.store.trackers.first { $0.value["name"] == "Water" })
        let rkey = run.world.ids.tid()
        #expect(rkey > water.rkey && rkey.count == 13)

        // The store's way out, from its outbox.
        run.store.enqueuePut(.like, rkey, ["$type": .string(TrackerCollection.like.nsid), "subject": .string(water.uri)])
        await run.store.flush()
        #expect(run.world.services.record(did: did, collection: TrackerCollection.like.nsid, rkey: rkey) != nil)

        // On the address everyone else reads it at, and in the backend's list.
        let there = try await run.identity.getRecordFromPds(did, collection: TrackerCollection.like.nsid, rkey: rkey)
        #expect(there.value["subject"] == .string(water.uri))
        let listed = try await run.client.agent.listRecords(repo: did, collection: TrackerCollection.like.nsid)
        #expect(listed.records.map(\.uri).contains(there.uri))
        try await run.client.agent.deleteRecord(repo: did, collection: TrackerCollection.like.nsid, rkey: rkey)
        await #expect(throws: (any Error).self) { try await run.identity.getRecordFromPds(did, collection: TrackerCollection.like.nsid, rkey: rkey) }
    }

    @Test func aSpaceIsMadeAndWrittenTo() async throws {
        let run = try PreviewRun(PreviewArguments().with { $0.spaces = .on })
        try await run.open()
        let did = try #require(run.world.did)
        let made = try #require(await run.spaces.createGroupSteps(name: "Lunch club", members: ["did:plc:preview7friend7mira"]))
        let space = try #require(made.uri)
        #expect(made.failed == nil)
        #expect(try await run.spaceService.ownSpaces(did: did).contains(space))
        #expect(try await run.spaceService.loadSpaceLabel(space) == "Lunch club")
        #expect(try await run.spaceService.listMembers(space).map(\.did) == [did, "did:plc:preview7friend7mira"])
        // Those it lets in can read who else is.
        #expect(try await run.spaceService.readPublishedMembers(space)?.map(\.did) == [did, "did:plc:preview7friend7mira"])
        let kept = await run.world.services.loadSpaceBundle(did: did, space: space)
        #expect(kept.folders.count == 1)
        try await run.spaceService.deleteSpace(space)
        #expect(try await !run.spaceService.ownSpaces(did: did).contains(space))
    }

    /// What a real host refuses, the preview's does: a slip in how a space is
    /// asked for shows in a preview run, not on the first real account.
    @Test func aSpaceIsAskedForAsAHostWould() async throws {
        let run = try PreviewRun(PreviewArguments().with { $0.spaces = .on })
        try await run.open()
        let did = try #require(run.world.did), mira = "did:plc:preview7friend7mira"
        let personal = try #require(run.spaces.personal), group = try #require(run.spaces.groups.first?.uri)
        let agent = run.client.agent, number = TrackerCollection.number.nsid, entry = TrackerCollection.entry.nsid
        func refusal(_ asks: () async throws -> Void) async -> String? {
            do { try await asks() } catch { return (error as? XRPCError)?.code ?? "\(error)" }
            return nil
        }
        func put(_ space: String, _ collection: String, repo: String? = nil) async -> String? {
            await refusal {
                _ = try await agent.procedure("com.atproto.space.putRecord", input: [
                    "space": .string(space), "repo": .string(repo ?? did), "collection": .string(collection), "rkey": "slip", "record": ["name": "A"],
                ])
            }
        }
        func list(_ space: String, repo: String? = nil) async -> String? {
            await refusal {
                _ = try await agent.query("com.atproto.space.listRecords", params: [("space", .string(space)), ("repo", .string(repo ?? did)), ("collection", .string(number))], atprotoProxy: nil)
            }
        }
        func make(_ type: SpaceType, _ skey: String) async -> String? {
            await refusal {
                _ = try await agent.procedure("com.atproto.space.createSpace", input: [
                    "spaceType": .string(type.nsid), "skey": .string(skey), "policy": .object(SpacePolicy.member()),
                ])
            }
        }
        #expect(await [put(personal, number), list(personal)] == [nil, nil])

        // An address of the alpha's, or of nothing.
        for no in ["at://\(did)/space/app.ethogram.personal/self", "at:space/\(did)", ""] {
            #expect(await [put(no, number), list(no)] == ["InvalidRequest", "InvalidRequest"], "\(no)")
        }
        // One nobody made.
        let none = "at:space/\(did)/\(SpaceType.group.nsid)/3kzzzzzzzzz2a"
        #expect(await [put(none, number), list(none)] == ["SpaceNotFound", "SpaceNotFound"])
        // Someone else's repo, which only the backend reads and nobody writes.
        #expect(await [put(group, number, repo: mira), list(group, repo: mira)] == ["NotAuthorized", "NotAuthorized"])
        // A collection its type doesn't declare.
        #expect(await [put(group, TrackerCollection.entryPart.nsid), put(personal, TrackerCollection.like.nsid)] == ["InvalidRequest", "InvalidRequest"])
        // A key its type doesn't take.
        #expect(await [make(.personal, "mine"), make(.group, "lunch-club")] == ["InvalidRequest", "InvalidRequest"])
        // The backend's read, of no space or of no collection.
        for (space, collections) in [("at://\(did)", [entry]), (none, [entry]), (group, []), (group, ["entry"])] {
            #expect(await refusal { _ = try await run.spaceService.readAcrossMembers(space: space, collections: collections) } != nil)
        }
        // Someone else's group you are let into: your first write makes your repo there.
        let theirs = "at:space/\(mira)/\(SpaceType.group.nsid)/3kzzzzzzzzz2b"
        #expect(await [list(theirs), put(theirs, number), list(theirs)] == ["SpaceNotFound", nil, nil])
        #expect(try await run.spaceService.ownSpaces(did: did).contains(theirs))
    }

    /// Its records go with it, everyone's.
    @Test func aDeletedSpaceHoldsNothing() async throws {
        let run = try PreviewRun(PreviewArguments().with { $0.spaces = .on })
        try await run.open()
        let group = try #require(run.spaces.groups.first?.uri), number = TrackerCollection.number.nsid
        #expect(try await !run.spaceService.readAcrossMembers(space: group, collections: [number]).records.isEmpty)
        try await run.spaceService.deleteSpace(group)
        for did in [run.world.did ?? "", "did:plc:preview7friend7mira"] {
            #expect(run.world.services.records(did: did, collection: number, space: group).isEmpty)
        }
        await #expect(throws: (any Error).self) { try await run.spaceService.readAcrossMembers(space: group, collections: [number]) }
        await #expect(throws: (any Error).self) { try await run.spaceService.deleteSpace(group) }
    }

    @Test func aPictureIsKept() async throws {
        let run = try PreviewRun(PreviewArguments(social: true))
        try await run.open()
        let bytes = Data([0xFF, 0xD8, 0xFF, 1, 2, 3])
        let blob = try await run.client.uploadBlob(bytes, encoding: "image/jpeg")
        let cid = try #require(blob.objectValue?["blob"]?.objectValue?["ref"]?.objectValue?["$link"]?.stringValue ?? blob.objectValue?["ref"]?.objectValue?["$link"]?.stringValue)
        let did = try #require(run.world.did)
        let url = try #require(URL(string: "\(PreviewTransport.pds)/xrpc/com.atproto.sync.getBlob?did=\(did)&cid=\(cid)"))
        #expect(try await run.world.transport.send(HTTPRequest(method: .GET, url: url)).body == bytes)
        // One nobody uploaded is a picture all the same.
        let other = try #require(URL(string: "https://cdn.example.com/a/someone.jpg"))
        let picture = try await run.world.transport.send(HTTPRequest(method: .GET, url: other))
        #expect(picture.ok && picture.header("content-type")?.hasPrefix("image/") == true && !picture.body.isEmpty)
    }

    // MARK: What goes wrong

    @Test func aFirstLoadThatFailsFailsOnce() async throws {
        for through in [PreviewRun.Through.preview, .live] {
            let run = try PreviewRun(PreviewArguments(firstLoad: .fail), through: through)
            #expect(run.world.snapshot == nil)
            try await run.start()
            try await run.until("the first load fails") { run.store.status == .error }
            #expect(run.store.error == PreviewHost.firstLoadFailure)
            await run.store.refresh()
            #expect(run.store.status == .ready && run.store.trackers.count == 10)
        }
    }

    @Test func aFirstLoadThatIsHeldNeverLands() async throws {
        let run = try PreviewRun(PreviewArguments(firstLoad: .hold))
        try await run.start()
        try await Task.sleep(for: .milliseconds(200))
        #expect(run.store.status == .loading && run.store.loadedAt == nil && run.store.trackers.isEmpty)
        run.store.reset()
    }

    @Test func bootingNeverAnswers() async throws {
        let run = try PreviewRun(PreviewArguments(booting: true))
        let url = try #require(URL(string: "\(PreviewTransport.backend)/oauth/session"))
        let transport = run.world.transport
        #expect(await PreviewRun.isHeld { _ = try await transport.send(HTTPRequest(method: .GET, url: url, timeout: 0.01)) })
    }

    /// A request that meets no network finds a device that knows it: a deletion
    /// told otherwise says its host is silent.
    @Test func theDeviceIsOfflineAsSoonAsARequestIs() throws {
        let world = try PreviewRun(PreviewArguments()).world
        #expect(world.connectivity.isOnline)
        world.host.goOffline()
        #expect(!world.connectivity.isOnline)
    }

    @Test func offlineTheNetworkGoesOnceItHasLoaded() async throws {
        let run = try PreviewRun(PreviewArguments(offline: true))
        try await run.start()
        await run.world.follow(run.store)
        #expect(run.store.loadedAt != nil && !run.world.connectivity.isOnline && !run.sync.online)
        #expect(run.digests == expected(PreviewWorldTests.checks[0]))

        // What is written now waits.
        run.store.enqueuePut(.like, "3kaaaaaaaaaaa", ["$type": .string(TrackerCollection.like.nsid)])
        await run.store.flush()
        #expect(run.store.outbox.ops(for: run.store.did ?? "").count == 1)
        await #expect(throws: URLError.self) {
            _ = try await run.world.transport.send(HTTPRequest(method: .GET, url: #require(URL(string: PreviewTransport.backend))))
        }
        // Not before a run that waits to be told is.
        let waiting = try PreviewRun(PreviewArguments(offline: true, offlineWhenTold: true))
        try await waiting.start()
        await waiting.world.follow(waiting.store) { #expect(waiting.store.loadedAt != nil && waiting.world.connectivity.isOnline) }
        #expect(!waiting.world.connectivity.isOnline)
        // Every other launch is online throughout.
        let online = try PreviewRun(PreviewArguments())
        await online.world.follow(online.store)
        #expect(online.world.connectivity.isOnline)
    }

    @Test func unitsAreTheAccountsOrTheDevices() async throws {
        func viewer(_ arguments: PreviewArguments) async throws -> (chosen: String?, region: String) {
            let run = try PreviewRun(arguments)
            if !arguments.signedOut { try await run.open() }
            return (run.store.preferences?.value["units"]?.stringValue, run.world.clock.locale.identifier)
        }
        #expect(try await viewer(PreviewArguments()) == (nil, "en_GB"))
        #expect(try await viewer(PreviewArguments(units: .init(.imperial))) == ("imperial", "en_GB"))
        #expect(try await viewer(PreviewArguments(units: .init(.imperial, device: true))) == (nil, "en_US"))
        #expect(try await viewer(PreviewArguments(units: .init(.metric, device: true))) == (nil, "en_GB"))
        // Signed out there is no account to keep it.
        #expect(try await viewer(PreviewArguments("signed-out", units: .init(.imperial))) == (nil, "en_US"))
    }

    // MARK: Signing in

    @Test func signedOutThereIsNobodyUntilYouSignIn() async throws {
        let run = try PreviewRun(PreviewArguments("signed-out"))
        #expect(run.world.did == nil && run.world.snapshot == nil)
        let auth = AuthSession(client: run.client, web: run.world.authenticator, kv: run.world.kv, coordinator: FakeCoordinator(), clock: run.world.clock)
        await auth.start()
        #expect(!auth.isAuthenticated && auth.isReady)

        // A visitor reads everyone's pages.
        let mira = try await run.identity.resolvePdsEndpoint("miraokafor.bsky.social")
        #expect(mira.pdsEndpoint == PreviewTransport.pds)
        #expect(try await run.identity.listRecordsFromPds(pdsEndpoint: mira.pdsEndpoint, did: mira.did, collection: TrackerCollection.number.nsid)["records"]?.arrayValue?.isEmpty == false)

        await auth.login("alexrivera.bsky.social")
        #expect(auth.authError == nil && auth.session?.did == "did:plc:preview7harness7fixturez")
        run.store.initialize(did: try #require(auth.session?.did), handle: auth.session?.handle)
        try await run.until("the account loads") { run.store.loadedAt != nil }
        #expect(run.store.trackers.count == 10)
        #expect(await auth.logout().ok)
        #expect(!auth.isAuthenticated)
    }

    @Test func theBackendKnowsOneSession() async throws {
        let run = try PreviewRun(PreviewArguments())
        let url = try #require(URL(string: "\(PreviewTransport.backend)/oauth/session"))
        #expect(try await run.world.transport.send(HTTPRequest(method: .GET, url: url, headers: ["Authorization": "Bearer other"])).status == 401)
        // The sample account may write anything already.
        _ = await run.client.initialize()
        #expect(try await run.client.requestAccess(collections: ["fm.teal.alpha.feed.play"]) == .already)
    }
}

private extension PreviewArguments {
    func with(_ change: (inout PreviewArguments) -> Void) -> PreviewArguments {
        var out = self
        change(&out)
        return out
    }
}
