// 13-screens-social-you.md §1.3, §20: what the social screens remember of
// other people for the session. A read that failed is never kept as an answer,
// and nothing read for one account is there for the next (00 C-129 row 8).

import Foundation
import Testing
@testable import TrackerKit

private let me = StoreVectors.me, mira = "did:plc:mira", jonas = "did:plc:jonas"
private let blocks = "trackerapp_block_edges", follows = "trackerapp_follow_edges", supporters = "trackerapp_supporters"

@MainActor struct SocialCachesTests {
    // MARK: Blocks and follows

    @Test func theBlockEdgesAreReadOnceForEachViewer() async throws {
        let social = try await SocialWorld(), cache = social.cx.caches.blockEdges
        social.net.rows(blocks, [["did": .string(me), "subject_did": .string(jonas)], ["did": .string(mira), "subject_did": .string(me)]])
        #expect(cache.edges(of: me) == nil)
        async let first = cache.read(me), second = cache.read(me)
        let both = await (first, second)
        #expect(both.0 == BlockEdges(outgoing: [jonas], incoming: [mira]) && both.1 == both.0)
        #expect(await cache.read(me) == both.0)
        #expect(social.net.asked(blocks).count == 2 && cache.edges(of: me) == both.0, "yours, and who blocked you")
        #expect(cache.edges(of: mira) == nil)

        // Unblock takes your own half away and leaves theirs.
        cache.forgetBlock(of: jonas, by: me)
        cache.forgetBlock(of: mira, by: me)
        #expect(cache.edges(of: me) == BlockEdges(incoming: [mira]))
    }

    @Test func aBlockReadThatFailedIsNeverNobody() async throws {
        let social = try await SocialWorld(), cache = social.cx.caches.blockEdges
        social.net.fail(blocks)
        #expect(await cache.read(me) == nil && cache.edges(of: me) == nil)
        social.net.mend(blocks)
        #expect(await cache.read(me) == BlockEdges() && cache.edges(of: me) == BlockEdges())
    }

    @Test func whoFollowsYouIsKeptOnlyWhenKnown() async throws {
        let social = try await SocialWorld(), cache = social.cx.caches.edges
        social.net.fail(follows)
        #expect(await cache.read(viewer: me, owner: mira) == nil)
        #expect(cache.ownerFollowsViewer(viewer: me, owner: mira) == nil)
        social.net.mend(follows)
        social.net.rows(follows, [["did": .string(mira), "subject_did": .string(me)]])
        #expect(await cache.read(viewer: me, owner: mira) == true)
        #expect(cache.ownerFollowsViewer(viewer: me, owner: mira) == true)
        let asked = social.net.asked(follows).count
        #expect(await cache.read(viewer: me, owner: mira) == true && social.net.asked(follows).count == asked)
        #expect(cache.ownerFollowsViewer(viewer: jonas, owner: mira) == nil)
    }

    // MARK: Badges and levels

    @Test func supportersAreAskedTogetherAndForFiveMinutes() async throws {
        let social = try await SocialWorld(), cache = social.cx.caches.supporters
        social.net.rows(supporters, [["did": .string(mira), "status": "active"], ["did": .string(jonas), "status": "canceled"]])
        cache.request([mira, jonas, mira, "", "not-a-did"])
        cache.request([mira])
        await social.settle()
        #expect(social.net.asked(supporters).count == 1)
        #expect(cache.isSupporter(mira) && !cache.isSupporter(jonas) && !cache.isSupporter(nil))
        #expect(cache.among([jonas, mira]) == [mira])

        social.world.clock.advance(seconds: 299)
        cache.request([mira, jonas])
        await social.settle()
        #expect(social.net.asked(supporters).count == 1)
        // Past it the last answer still shows while the next is read.
        social.world.clock.advance(seconds: 1)
        social.net.rows(supporters, [["did": .string(jonas), "status": "active"]])
        let gate = social.net.hold(supporters)
        cache.request([mira, jonas])
        await social.settle()
        #expect(cache.among([jonas, mira]) == [mira])
        gate.open()
        await social.until { cache.among([jonas, mira]) == [jonas] }
    }

    @Test func aSupporterReadThatFailedIsAskedAgain() async throws {
        let social = try await SocialWorld(), cache = social.cx.caches.supporters
        cache.prime([(did: mira, supports: true), (did: "", supports: true)])
        #expect(cache.isSupporter(mira) && !cache.isSupporter(""))
        social.net.fail(supporters)
        cache.request([mira, jonas])
        await social.settle()
        #expect(social.net.asked(supporters).count == 1 && social.net.asked(supporters)[0].contains(jonas))
        #expect(!social.net.asked(supporters)[0].contains(mira))
        social.net.mend(supporters)
        social.net.rows(supporters, [["did": .string(jonas), "status": "active"]])
        cache.request([jonas])
        await social.until { cache.isSupporter(jonas) }

        let dark = try await SocialWorld(dark: true)
        dark.cx.caches.supporters.request([mira])
        await dark.settle()
        #expect(dark.net.count == 0)
    }

    @Test func aLevelIsReadOnceAndNoneIsAnAnswer() async throws {
        let social = try await SocialWorld(), cache = social.cx.caches.userLevels, levels = "trackerapp_levels"
        social.net.fail(levels)
        #expect(await !cache.read(mira) && cache.level(of: mira) == nil)
        social.net.mend(levels)
        social.net.rows(levels, [["did": .string(mira), "xp": 340, "equipped_badge": "starter"]])
        #expect(await cache.read(mira))
        #expect(cache.level(of: mira) == .some(UserLevel(did: mira, xp: 340, equippedBadge: "starter")))
        social.net.rows(levels, [])
        #expect(await cache.read(jonas) && cache.level(of: jonas) == .some(nil))
        let asked = social.net.asked(levels).count
        #expect(await cache.read(jonas))
        #expect(await cache.read(mira))
        #expect(social.net.asked(levels).count == asked)
    }

    /// The feed reads its people's levels with every page.
    @Test func aLevelIsAsNewAsTheLastPageThatHadIt() async throws {
        let social = try await SocialWorld(), levels = "trackerapp_levels"
        func page(_ xp: Int) async -> FeedItem? {
            social.net.rows(levels, [["did": .string(mira), "xp": .int(xp)]])
            let entry: JSONObject = ["uri": .string("at://\(mira)/\(TrackerCollection.entry.nsid)/3kc1"), "did": .string(mira)]
            return await social.services.feed.enrichEntries([entry], viewerDid: me, exclude: []).first
        }
        var cache = social.cx.caches.userLevels
        social.net.rows(levels, [["did": .string(mira), "xp": 340]])
        #expect(await cache.read(mira) && cache.level(of: mira) == .some(UserLevel(did: mira, xp: 340)))
        #expect(await page(980) != nil)
        #expect(cache.level(of: mira) == .some(UserLevel(did: mira, xp: 980)), "a chip beside the card says what the card does")
        // The next account's copy is told in its place.
        social.cx.accountLeft()
        cache = social.cx.caches.userLevels
        #expect(cache.level(of: mira) == nil)
        #expect(await page(1200) != nil)
        #expect(cache.level(of: mira) == .some(UserLevel(did: mira, xp: 1200)))
    }

    // MARK: Handles and streaks

    @Test func aHandleLookedUpIsKeptAndAMissIsNot() async throws {
        let social = try await SocialWorld(), cache = social.cx.caches.handleToDid, method = "com.atproto.identity.resolveHandle"
        social.net.fail(method)
        await #expect(throws: (any Error).self) { try await cache.look(up: "mira.test") }
        #expect(cache.did(of: "mira.test") == nil)
        social.net.mend(method)
        social.net.answer(method) { _ in ["did": .string(mira)] }
        async let first = cache.look(up: "mira.test"), second = cache.look(up: "Mira.test")
        let found = try await [first, second]
        #expect(found == [mira, mira] && social.net.asked(method).count == 2)
        #expect(cache.did(of: "MIRA.test") == mira)
        social.net.answer(method) { _ in ["did": "nobody"] }
        #expect(try await cache.look(up: "who.test") == "nobody" && cache.did(of: "who.test") == nil)
    }

    /// D-10: only when they chose to show it.
    @Test func aStreakShowsOnlyWhenTheyShowIt() async throws {
        let social = try await SocialWorld()
        let morning: JSONObject = ["checkins": [["id": "am", "name": "Morning", "trackers": [], "schedule": ["kind": "anytime"]]]]
        func occurrences(_ did: String) {
            social.net.put(did, .checkins, "self", morning)
            for day in ["2026-10-16", "2026-10-17", "2026-10-18"] {
                social.net.put(did, .checkin, "am-\(day)-1", ["checkin": "am", "date": .string(day), "answered": 1, "skipped": 0,
                                                             "finishedAt": .string("\(day)T08:00:00.000Z")])
            }
        }
        occurrences(mira)
        occurrences(jonas)
        social.net.put(mira, .preferences, "self", ["showStreak": true])
        social.net.put(jonas, .preferences, "self", ["showStreak": false])
        let cache = social.cx.caches.peopleStreaks
        await cache.read(mira)
        await cache.read(jonas)
        #expect(cache.streak(of: mira) == .init(length: 3, unit: .day) && cache.streak(of: jonas) == nil)
        // Known not to show one: asked no more.
        let asked = social.net.count
        await cache.read(jonas)
        #expect(social.net.count == asked)
    }

    @Test func aStreakThatCouldNotBeReadIsAskedAgain() async throws {
        let social = try await SocialWorld(), cache = social.cx.caches.peopleStreaks
        social.net.fail("com.atproto.repo.getRecord")
        await cache.read(mira)
        let asked = social.net.count
        await cache.read(mira)
        #expect(cache.streak(of: mira) == nil && social.net.count > asked)
    }

    // MARK: Challenges

    private func challenge(_ name: String) -> JSONObject { ["name": .string(name), "substrate": "number"] }

    @Test func aChallengeIsGoneOnlyWhenItsHostSaysSo() async throws {
        let social = try await SocialWorld(), cache = social.cx.caches.remoteChallenges
        let uri = "at://\(mira)/\(TrackerCollection.challenge.nsid)/3kc1", method = "com.atproto.repo.getRecord"
        #expect(cache.readState(uri, did: me) == .unread)
        social.net.fail(method)
        #expect(await cache.readChallenge(uri, did: me) == nil && cache.readState(uri, did: me) == .unreachable)
        social.net.mend(method)
        // The account itself couldn't be found, which may pass.
        social.net.answer(mira) { _ in throw HTTPStatusError(status: 404, message: "no such account") }
        #expect(await cache.readChallenge(uri, did: me) == nil && cache.readState(uri, did: me) == .unreachable)

        let other = try await SocialWorld(), theirs = other.cx.caches.remoteChallenges
        #expect(await theirs.readChallenge(uri, did: me) == nil && theirs.readState(uri, did: me) == .gone)
        other.net.put(mira, .challenge, "3kc1", challenge("October"))
        // Gone is an answer: only a Try again asks once more.
        #expect(await theirs.readChallenge(uri, did: me) == nil)
        let found = await theirs.readChallenge(uri, did: me, force: true)
        #expect(found?.value["name"] == "October" && found?.rkey == "3kc1" && theirs.readState(uri, did: me) == .ready)
        #expect(theirs.readThisSession(uri, did: me) == found)
        for bad in ["", "at://x"] { #expect(await theirs.readChallenge(bad, did: me) == nil) }
    }

    /// A public one opens offline on the next visit, for the account that read it.
    @Test func aPublicChallengeIsKeptOnTheDevice() async throws {
        let social = try await SocialWorld(), uri = "at://\(mira)/\(TrackerCollection.challenge.nsid)/3kc1"
        social.net.put(mira, .challenge, "3kc1", challenge("October"))
        await social.cx.caches.remoteChallenges.readChallenge(uri, did: me)
        social.cx.caches.clear()
        let next = social.cx.caches.remoteChallenges
        #expect(next.readState(uri, did: me) == .unread && next.cachedChallenge(uri, did: me)?.value["name"] == "October")
        #expect(next.readThisSession(uri, did: me) == nil)
        #expect(next.cachedChallenge(uri, did: jonas) == nil && next.cachedChallenge(uri, did: nil) == nil)
        // Then its host says it is gone.
        social.net.put(mira, .challenge, "3kc1", nil)
        await next.readChallenge(uri, did: me)
        #expect(next.cachedChallenge(uri, did: me) == nil)
        social.cx.caches.clear()
        #expect(social.cx.caches.remoteChallenges.cachedChallenge(uri, did: me) == nil)
    }

    private static let group = "at://\(mira)/space/\(StoreVectors.ns).group/3kg"

    private func october(_ rkey: String = "3kc1") -> JSONValue {
        SocialWorld.Net.row(Self.group, jonas, .challenge, rkey, challenge("October"))
    }

    @Test func aGroupsChallengesAreReadAcrossItsMembers() async throws {
        let social = try await SocialWorld(), cache = social.cx.caches.groupChallenges, group = Self.group
        social.net.space([october()])
        async let first = cache.load(group, did: me), second = cache.load(group, did: me)
        let both = await [first, second]
        #expect(both[0] == both[1] && both[0].status == .ready && both[0].challenges.map(\.rkey) == ["3kc1"] && !both[0].partial)
        #expect(social.net.asked("read").count == 1 && cache.version == 1 && !cache.isReading(group, did: me))
        let uri = both[0].challenges[0].uri
        #expect(cache.byUri(uri, did: me)?.value["name"] == "October" && cache.byUri(uri, did: jonas) == nil)
        #expect(cache.of(group, did: jonas) == nil)

        // A challenge in a group opens through the group's read.
        #expect(await social.cx.caches.remoteChallenges.readChallenge(uri, did: me)?.uri == uri)
        #expect(social.net.asked("read").count == 1)

        // A failed read keeps what was read, and is asked again.
        social.net.fail("read")
        let failed = await cache.load(group, did: me, force: true)
        #expect(failed.status == .error && failed.challenges.count == 1 && failed.partial)
        cache.forget(uri)
        #expect(cache.of(group, did: me)?.challenges.isEmpty == true)
        social.net.mend("read")
        #expect(await cache.load(group, did: me).challenges.count == 1)
        #expect(cache.isFirstAsk(group, did: me) && !cache.isFirstAsk(group, did: me) && cache.isFirstAsk(group, did: jonas))
    }

    /// Only a whole read of the group may say one is gone.
    @Test func aChallengeMissingFromAPartialGroupReadIsNotGone() async throws {
        let social = try await SocialWorld(), cache = social.cx.caches.remoteChallenges
        let uri = "\(Self.group)/\(jonas)/\(TrackerCollection.challenge.nsid)/3kc9"
        social.net.space([], partial: true)
        #expect(await cache.readChallenge(uri, did: me) == nil && cache.readState(uri, did: me) == .unreachable)
        social.net.space([])
        #expect(await cache.readChallenge(uri, did: me, force: true) == nil && cache.readState(uri, did: me) == .gone)
    }

    /// A member's host that doesn't answer when the group is read again says
    /// nothing of the challenge it had before.
    @Test func aPartialReadAgainKeepsWhatItCouldNotRead() async throws {
        let social = try await SocialWorld(), cache = social.cx.caches.remoteChallenges, groups = social.cx.caches.groupChallenges
        let jonass = "\(Self.group)/\(jonas)/\(TrackerCollection.challenge.nsid)/3kc1", miras = "\(Self.group)/\(mira)/\(TrackerCollection.challenge.nsid)/3kc2"
        func ofMira(_ name: String) -> JSONValue { SocialWorld.Net.row(Self.group, mira, .challenge, "3kc2", challenge(name)) }
        social.net.space([october(), ofMira("Swim")])
        await groups.load(Self.group, did: me)
        social.net.space([ofMira("Long swim")], partial: true)
        let read = await groups.load(Self.group, did: me, force: true)
        #expect(read.status == .ready && read.partial && read.challenges.map(\.uri) == [miras, jonass])
        #expect(cache.readState(jonass, did: me) == .ready && cache.cachedChallenge(jonass, did: me)?.value["name"] == "October")
        #expect(cache.cachedChallenge(miras, did: me)?.value["name"] == "Long swim")
        // One deleted here doesn't come back with it, and a whole read ends the other.
        groups.forget(jonass)
        #expect(await groups.load(Self.group, did: me, force: true).challenges.map(\.uri) == [miras])
        social.net.space([])
        #expect(await groups.load(Self.group, did: me, force: true).challenges.isEmpty && cache.readState(miras, did: me) == .gone)
    }

    /// The group's page reads the group again, and the lists of challenges say
    /// what it found: a new name, or that one is gone.
    @Test func aGroupReadAgainIsWhatItsChallengesSay() async throws {
        let social = try await SocialWorld(), cache = social.cx.caches.remoteChallenges, groups = social.cx.caches.groupChallenges
        let uri = "\(Self.group)/\(jonas)/\(TrackerCollection.challenge.nsid)/3kc1"
        social.net.space([october()])
        #expect(cache.readState(uri, did: me) == .unread)
        #expect(await cache.readChallenge(uri, did: me)?.value["name"] == "October")
        social.net.space([SocialWorld.Net.row(Self.group, jonas, .challenge, "3kc1", challenge("Autumn"))])
        await groups.load(Self.group, did: me, force: true)
        #expect(cache.cachedChallenge(uri, did: me)?.value["name"] == "Autumn")
        #expect(await cache.readChallenge(uri, did: me)?.value["name"] == "Autumn" && cache.readState(uri, did: me) == .ready)
        social.net.space([])
        await groups.load(Self.group, did: me, force: true)
        #expect(cache.cachedChallenge(uri, did: me) == nil && cache.readState(uri, did: me) == .gone)
        #expect(social.net.asked("read").count == 3)
    }

    /// Two boards opening together share a read of the field; one opened later
    /// asks again, and so does another account's.
    @Test func aGroupsFieldIsSharedForFourHundredMilliseconds() async throws {
        let social = try await SocialWorld(), share = social.cx.caches.spaceFieldShare, group = Self.group
        social.net.space([])
        let gate = social.net.hold("read")
        async let first = share.load(space: group, substrate: "number", did: me)
        await social.until { gate.waiting == 1 }
        social.world.timers.advance(ms: 399)
        async let second = share.load(space: group, substrate: "number", did: me), other = share.load(space: group, substrate: "time", did: me)
        async let theirs = share.load(space: group, substrate: "number", did: "did:plc:two")
        await social.until { gate.waiting == 3 }
        social.world.timers.advance(ms: 1)
        async let third = share.load(space: group, substrate: "number", did: me)
        await social.until { gate.waiting == 4 }
        gate.open()
        _ = try await (first, second, other, theirs, third)
        #expect(social.net.asked("read").count == 4)
        // One that has landed is nobody's to share.
        _ = try await share.load(space: group, substrate: "number", did: me)
        #expect(social.net.asked("read").count == 5)
    }

    /// A group's things are asked for as the one in it, whoever the app is in
    /// by the time the request leaves (00 C-128).
    @Test func aGroupIsReadAsTheAccountInIt() async throws {
        let social = try await SocialWorld(), two = "did:plc:two", challenge = "\(Self.group)/\(jonas)/\(TrackerCollection.challenge.nsid)/3kc1"
        social.net.space([])
        await social.change(to: two)
        await social.cx.caches.groupChallenges.load(Self.group, did: two)
        _ = try await social.cx.caches.spaceFieldShare.load(space: Self.group, substrate: "number", did: two)
        social.world.openSpaces()
        let tracker = "\(Self.group)/\(jonas)/\(TrackerCollection.number.nsid)/3kt1", record = RemoteRecordModel(social.cx, uri: tracker)
        let entries = RemoteEntriesReader(social.cx, uri: tracker, did: jonas, space: Self.group) { true }
        let notes = ChallengeNotesModel(social.cx, uri: challenge)
        record.start()
        entries.start()
        notes.start()
        await social.until { social.net.asked("read").count == 5 }
        #expect(social.net.sessions("read") == Array(repeating: "def", count: 5))
        record.stop()
        entries.stop()
        notes.stop()
    }

    // MARK: Yours, until the AppView has it

    @Test func yourNotesAreKeptForEachAccountAndChallenge() async throws {
        let social = try await SocialWorld(), kept = social.cx.caches.challengeNotesKept
        let note = KeptNote(uri: "at://n1", did: me, text: "Nice", createdAt: "2026-10-18T10:00:00.000Z")
        kept.set([note], did: me, uri: "c1")
        #expect(kept.notes(did: me, uri: "c1") == [note] && kept.notes(did: me, uri: "c2").isEmpty)
        #expect(kept.notes(did: jonas, uri: "c1").isEmpty && kept.notes(did: nil, uri: "c1").isEmpty)
        social.cx.caches.clear()
        #expect(social.cx.caches.challengeNotesKept.notes(did: me, uri: "c1") == [note])
        social.cx.caches.challengeNotesKept.set((0 ..< 40).map { KeptNote(did: me, text: "\($0)", createdAt: "") }, did: me, uri: "c1")
        #expect(social.cx.caches.challengeNotesKept.notes(did: me, uri: "c1").map(\.text) == (10 ..< 40).map(String.init))
        social.cx.caches.challengeNotesKept.set([], did: me, uri: "c1")
        #expect(social.cx.caches.challengeNotesKept.notes(did: me, uri: "c1").isEmpty)
    }

    /// Signed out of here: neither the notes nor the challenges read stay, and a
    /// read still on its way puts nothing back. Another account's stay.
    @Test func nothingIsKeptOfAnAccountSignedOutOf() async throws {
        let social = try await SocialWorld(), cx = social.cx, kv = social.world.device.kv
        let note = KeptNote(uri: "at://n1", did: me, text: "Nice", createdAt: "")
        for did in [me, jonas] { cx.caches.challengeNotesKept.set([note], did: did, uri: "c1") }
        let uris = ["3kc1", "3kc2"].map { "at://\(mira)/\(TrackerCollection.challenge.nsid)/\($0)" }
        social.net.put(mira, .challenge, "3kc1", challenge("October"))
        social.net.put(mira, .challenge, "3kc2", challenge("November"))
        let reads = cx.caches.remoteChallenges
        await reads.readChallenge(uris[0], did: me)
        let kept = [RemoteChallenges.keyPrefix + me, KeptNotes.keyPrefix + me]
        #expect(kept.allSatisfy { kv.string(forKey: $0) != nil })
        let gate = social.net.hold("com.atproto.repo.getRecord")
        async let late = reads.readChallenge(uris[1], did: me)
        await social.until { gate.waiting == 1 }

        cx.accountLeft()
        cx.forget(me)
        gate.open()
        #expect(await late != nil)
        #expect(kept.allSatisfy { kv.string(forKey: $0) == nil })
        #expect(cx.caches.challengeNotesKept.notes(did: me, uri: "c1").isEmpty && cx.caches.remoteChallenges.cachedChallenge(uris[0], did: me) == nil)
        #expect(cx.caches.challengeNotesKept.notes(did: jonas, uri: "c1") == [note])
    }

    // MARK: Another account

    /// Everything read for one account, then the account changes: nothing of it
    /// is there, and an answer still on its way lands nowhere.
    @Test func nothingIsLeftForTheNextAccount() async throws {
        let social = try await SocialWorld(), caches = social.cx.caches
        social.net.rows(blocks, [["did": .string(mira), "subject_did": .string(me)]])
        social.net.rows(supporters, [["did": .string(mira), "status": "active"], ["did": .string(jonas), "status": "canceled"]])
        social.net.rows("trackerapp_levels", [["did": .string(mira), "xp": 340]])
        social.net.answer("com.atproto.identity.resolveHandle") { _ in ["did": .string(mira)] }
        social.net.space([october()])
        _ = await caches.blockEdges.read(me)
        await caches.edges.read(viewer: me, owner: mira)
        caches.supporters.prime([(did: mira, supports: true)])
        await caches.userLevels.read(mira)
        _ = try await caches.handleToDid.look(up: "mira.test")
        await caches.groupChallenges.load(Self.group, did: me)
        caches.repliesKept.keep(ThreadComment(uri: "at://r", did: me), did: me, on: "at://e")
        #expect(caches.repliesKept.replies(did: me, to: "at://e").count == 1 && caches.repliesKept.replies(did: jonas, to: "at://e").isEmpty)
        let generation = caches.generation, old = caches.blockEdges
        let gate = social.net.hold(blocks)
        async let late = old.read(jonas)
        await social.until { gate.waiting == 2 }

        social.cx.accountLeft()
        #expect(caches.generation == generation + 1)
        gate.open()
        #expect(await late != nil && old.edges(of: jonas) != nil)
        #expect(caches.blockEdges.edges(of: jonas) == nil && caches.blockEdges.edges(of: me) == nil)
        #expect(caches.edges.ownerFollowsViewer(viewer: me, owner: mira) == nil)
        #expect(!caches.supporters.isSupporter(mira) && caches.userLevels.level(of: mira) == nil)
        #expect(caches.handleToDid.did(of: "mira.test") == nil && caches.groupChallenges.of(Self.group, did: me) == nil)
        #expect(caches.repliesKept.replies(did: me, to: "at://e").isEmpty && caches.unliked.uris.isEmpty)
        // The feed's own copy of the levels went with them.
        await social.settle()
        #expect(await social.services.levelCache.cached(mira) == nil)
    }
}
