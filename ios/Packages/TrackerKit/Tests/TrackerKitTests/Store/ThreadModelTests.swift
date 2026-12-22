// 13-screens-social-you.md §2.7, §7.12, §20: an entry's likes and replies and
// a challenge's notes: what is read, what is yours before the AppView has it,
// and what a block, a failure or another account leaves.

import Foundation
import Testing
@testable import TrackerKit

private let me = StoreVectors.me, mira = "did:plc:mira", jonas = "did:plc:jonas"
private let likes = "trackerapp_like_records", comments = "trackerapp_comment_records", blocks = "trackerapp_block_records"
private let follows = "trackerapp_follow_records"
private let run = "at://did:plc:mira/to.atpota.tracker.entry/3krun"

private func like(_ did: String, on uri: String = run) -> JSONValue { ["did": .string(did), "subject": .string(uri)] }
private func comment(_ rkey: String, by did: String, _ text: String, on uri: String = run, at time: String = "2026-10-18T10:00:00.000Z") -> JSONValue {
    ["uri": .string("at://\(did)/\(TrackerCollection.comment.nsid)/\(rkey)"), "did": .string(did), "handle": .string("\(did.suffix(4)).test"),
     "text": .string(text), "created_at": .string(time), "indexed_at": .string(time), "visibility": "public", "subject": .string(uri)]
}

@MainActor struct ThreadModelTests {
    private func item(_ did: String = mira, engagement: String? = nil, uri: String = run, live: Bool = false) -> FeedItem {
        var item = FeedItem(id: uri, type: .entry, actorDid: did)
        item.uri = uri
        item.engagement = engagement
        item.live = live
        return item
    }

    // MARK: What it reads

    @Test func likesAndReplies() async throws {
        let social = try await SocialWorld()
        social.net.rows(likes, [like(jonas), like(me), like("did:plc:c")])
        social.net.rows(comments, [comment("b", by: jonas, "Nice", at: "2026-10-18T11:00:00.000Z"), comment("a", by: "did:plc:c", "Go"),
                                   comment("x", by: "did:plc:d", "Elsewhere", on: "at://other")])
        social.net.rows(blocks, [["did": "did:plc:c", "subject_did": .string(me)]])
        await social.world.signIn()
        let thread = ThreadModel(social.cx, uri: run, item: item())
        #expect(!thread.isLoaded && thread.likeCount == 0 && thread.replies.isEmpty)
        thread.start()
        await social.until { thread.isLoaded }
        // Whoever blocked you is left out of both.
        #expect(thread.replies.map(\.text) == ["Nice"] && thread.hasFound && thread.wasReadOnline && social.appView.live)
        // The like is the AppView's alone: yours, taken back on another device.
        #expect(thread.likeCount == 1 && !thread.isLiked)
        // Someone you block from here goes at once.
        social.store.blockUser(jonas)
        #expect(thread.replies.isEmpty)
        thread.stop()
    }

    /// Nobody answering proves nothing; a failure says so and keeps what it
    /// had, and is read again when the connection is back.
    @Test func aFailureIsNotNobody() async throws {
        let social = try await SocialWorld()
        await social.world.signIn()
        let thread = ThreadModel(social.cx, uri: run, item: item())
        thread.start()
        await social.until { thread.isLoaded }
        #expect(!thread.hasFound && !thread.hasFailed && !social.appView.live)
        social.net.rows(likes, [like(jonas)])
        thread.retry()
        await social.until { thread.likeCount == 1 }
        social.net.fail(blocks)
        thread.retry()
        await social.until { thread.hasFailed }
        #expect(thread.likeCount == 1 && !thread.hasFound && !thread.isRetrying)
        social.net.mend(blocks)
        await social.set(online: false)
        await social.set(online: true)
        await social.until { !thread.hasFailed }
        #expect(thread.hasFound)
        thread.stop()
    }

    @Test(arguments: [("a clock still running", true, run), ("in a space", false, StoreVectors.uri(in: StoreVectors.group, "entry", "3k"))])
    func whatTakesNoAnswers(_ why: String, _ live: Bool, _ uri: String) async throws {
        let social = try await SocialWorld()
        await social.world.signIn()
        let thread = ThreadModel(social.cx, uri: uri, item: item(uri: uri, live: live))
        thread.start()
        await social.settle()
        #expect(social.net.asked(likes).isEmpty && !thread.gate.allowed)
        #expect(!thread.reply("Hi"))
        #expect(social.world.messages == [live ? ThreadGate.running : ThreadGate.inSpace])
        thread.stop()
    }

    // MARK: What you add

    @Test func yourLikeCountsOnceWhoeverHasIt() async throws {
        let social = try await SocialWorld()
        social.net.rows(likes, [like(jonas)])
        await social.world.signIn()
        let thread = ThreadModel(social.cx, uri: run, item: item())
        thread.start()
        await social.until { thread.isLoaded }
        thread.toggleLike()
        #expect(thread.isLiked && thread.likeCount == 2 && social.store.likes.count == 1)
        // Indexed: still one of yours.
        social.net.rows(likes, [like(jonas), like(me)])
        thread.retry()
        await social.settle()
        #expect(thread.isLiked && thread.likeCount == 2)
        // Taken back before the AppView has let go of it.
        thread.toggleLike()
        #expect(!thread.isLiked && thread.likeCount == 1 && social.store.likes.isEmpty)
        thread.stop()
    }

    @Test func aReplyShowsAtOnceAndOnlyOnce() async throws {
        let social = try await SocialWorld()
        social.net.rows(comments, [comment("a", by: jonas, "Go")])
        await social.world.signIn()
        let thread = ThreadModel(social.cx, uri: run, item: item())
        thread.start()
        await social.until { thread.isLoaded }
        #expect(!thread.reply("  \n"))
        #expect(thread.reply(" Nice one "))
        let mine = try #require(thread.replies.last)
        #expect(thread.replies.map(\.text) == ["Go", "Nice one"] && mine.did == me && mine.handle == "me.test")
        // Another page of the same entry has it too.
        #expect(ThreadModel(social.cx, uri: run, item: item()).replies.map(\.text) == ["Nice one"])
        let rkey = try #require(SpaceURI.rkeyOf(mine.uri))
        social.net.rows(comments, [comment("a", by: jonas, "Go"), comment(rkey, by: me, "Nice one")])
        thread.retry()
        await social.settle()
        #expect(thread.replies.map(\.text) == ["Go", "Nice one"])
        thread.stop()
    }

    // MARK: Who may

    @Test func theGateAsksWhetherTheyFollowYou() async throws {
        let social = try await SocialWorld()
        social.net.fail(follows)
        await social.world.signIn()
        let thread = ThreadModel(social.cx, uri: run, item: item(engagement: "following"))
        thread.start()
        await social.until { thread.isLoaded }
        await social.settle()
        // One that couldn't be read refuses, and is never kept as their word.
        #expect(!thread.gate.allowed)
        thread.toggleLike()
        #expect(social.store.likes.isEmpty && social.world.messages.count == 1)
        thread.stop()
        social.net.mend(follows)
        social.net.rows(follows, [["did": .string(mira), "subject_did": .string(me)]])
        thread.start()
        await social.until { thread.gate.allowed }
        // Their follow of A is nothing about the next account.
        await social.change(to: "did:plc:two")
        #expect(!thread.gate.allowed)
        thread.stop()
    }

    @Test func aBlockedOwnerTakesNoAnswer() async throws {
        let social = try await SocialWorld()
        await social.world.signIn()
        social.store.blockUser(mira)
        let thread = ThreadModel(social.cx, uri: run, item: item())
        thread.toggleLike()
        #expect(social.store.likes.isEmpty && social.world.messages == [ThreadGate.blocked])
    }

    @Test func signedOutItIsReadOnly() async throws {
        let social = try await SocialWorld()
        social.net.rows(likes, [like(jonas)])
        let thread = ThreadModel(social.cx, uri: run, item: item())
        thread.start()
        await social.until { thread.likeCount == 1 }
        thread.toggleLike()
        #expect(!thread.reply("Hi") && social.world.messages.isEmpty && thread.likeCount == 1)
        thread.stop()
    }

    // MARK: Another account

    @Test func anotherAccountSeesNothingOfTheLast() async throws {
        let social = try await SocialWorld()
        social.net.rows(likes, [like(me)])
        social.net.rows(comments, [comment("a", by: jonas, "Go")])
        await social.world.signIn()
        let thread = ThreadModel(social.cx, uri: run, item: item())
        thread.start()
        await social.until { thread.isLoaded }
        thread.reply("Mine")
        thread.toggleLike()
        // Whoever comes next is blocked by Jonas.
        social.net.rows(blocks, [["did": .string(jonas), "subject_did": "did:plc:two"]])
        let gate = social.net.hold(comments)
        await social.change(to: "did:plc:two")
        #expect(!thread.isLoaded && thread.replies.isEmpty && !thread.isLiked && thread.likeCount == 0)
        gate.open()
        await social.until { thread.isLoaded }
        #expect(thread.replies.isEmpty && !thread.isLiked && thread.likeCount == 1)
        thread.stop()
    }

    /// The read was A's when the account changed: it lands nowhere.
    @Test func anAnswerForTheAccountLeftIsDropped() async throws {
        let social = try await SocialWorld()
        social.net.rows(comments, [comment("a", by: jonas, "Go")])
        await social.world.signIn()
        let thread = ThreadModel(social.cx, uri: run, item: item())
        let gate = social.net.hold(comments)
        thread.start()
        await social.until { gate.waiting == 1 }
        social.net.release(comments)
        social.net.rows(comments, [])
        await social.change(to: nil)
        await social.until { thread.isLoaded }
        social.net.rows(comments, [comment("a", by: jonas, "Go")])
        gate.open()
        await social.settle()
        #expect(thread.replies.isEmpty)
        thread.stop()
    }

    // MARK: Counts for entries that came without

    @Test func countsForACheckInsOtherEntries() async throws {
        let social = try await SocialWorld()
        social.net.rows(likes, [like(jonas), like(me)])
        social.net.rows(comments, [comment("a", by: jonas, "Go")])
        await social.world.signIn()
        let counts = FriendsCountsModel(social.cx, items: [item(me), item(me, uri: StoreVectors.uri(in: StoreVectors.group, "entry", "3k"))])
        #expect(!counts.isReady)
        counts.start()
        await social.until { counts.isReady }
        #expect(counts.counts == [run: ItemCounts(likeCount: 2, likedByMe: true, commentCount: 1)])
        // A 0 would be a figure nobody knows.
        social.net.fail(likes)
        counts.items = [item(me, uri: "at://did:plc:me/to.atpota.tracker.entry/3kb")]
        await social.settle()
        #expect(!counts.isReady && counts.counts.isEmpty)
        counts.items = []
        #expect(counts.isReady && counts.counts.isEmpty)
        counts.stop()
    }

    // MARK: A challenge's notes

    private let october = "at://did:plc:mira/to.atpota.tracker.challenge/3kc1"

    @Test func aPublicChallengesNotes() async throws {
        let social = try await SocialWorld()
        social.net.rows(comments, [comment("a", by: jonas, "Go", on: october, at: "2026-10-18T09:00:00.000Z"),
                                   comment("b", by: "did:plc:c", "Hm", on: october)])
        social.net.rows(blocks, [["did": "did:plc:c", "subject_did": .string(me)]])
        social.repo.put(TrackerCollection.comment.nsid, "own",
                        ["subject": .string(october), "text": "Mine from the web", "createdAt": "2026-10-18T08:00:00.000Z"])
        social.repo.put(TrackerCollection.comment.nsid, "else", ["subject": "at://other", "text": "Elsewhere"])
        await social.world.signIn()
        let notes = ChallengeNotesModel(social.cx, uri: october)
        #expect(notes.isLoading && notes.notes.isEmpty)
        notes.start()
        await social.until { !notes.isLoading }
        #expect(notes.notes.map(\.text) == ["Mine from the web", "Go"] && !notes.hasFailed && !notes.isPartial)
        #expect(!notes.post("  "))
        #expect(notes.post(" On my way ") && notes.notes.map(\.text) == ["Mine from the web", "Go", "On my way"])
        // Kept until a read has it.
        let kept = social.cx.caches.challengeNotesKept
        #expect(kept.notes(did: me, uri: october).count == 1)
        let posted = try #require(kept.notes(did: me, uri: october).first?.uri.flatMap(SpaceURI.rkeyOf))
        social.net.rows(comments, [comment(posted, by: me, "On my way", on: october, at: "2026-10-18T19:20:00.000Z")])
        notes.retry()
        await social.until { kept.notes(did: me, uri: october).isEmpty }
        #expect(notes.notes.map(\.text) == ["Mine from the web", "On my way"])
        notes.stop()
    }

    @Test func aLongNoteIsClipped() async throws {
        let social = try await SocialWorld()
        await social.world.signIn()
        let notes = ChallengeNotesModel(social.cx, uri: october)
        notes.post(String(repeating: "é", count: GroupsNotes.noteMax + 5))
        #expect(notes.notes.first?.text.count == GroupsNotes.noteMax)
    }

    @Test func notesThatCouldNotBeRead() async throws {
        let social = try await SocialWorld()
        social.net.fail(comments)
        await social.world.signIn()
        let notes = ChallengeNotesModel(social.cx, uri: october)
        notes.post("Mine")
        notes.start()
        await social.until { notes.hasFailed }
        #expect(notes.notes.map(\.text) == ["Mine"] && !notes.isLoading)
        social.net.mend(comments)
        social.net.rows(comments, [comment("a", by: jonas, "Go", on: october)])
        await social.set(online: false)
        await social.set(online: true)
        await social.until { !notes.hasFailed }
        #expect(notes.notes.map(\.text) == ["Go", "Mine"])
        // Signed in as someone else: theirs alone, and never what A kept.
        await social.change(to: "did:plc:two")
        await social.until { !notes.isLoading }
        #expect(notes.notes.map(\.text) == ["Go"])
        notes.stop()
    }

    @Test func aGroupsNotes() async throws {
        let social = try await SocialWorld(), group = StoreVectors.group
        let uri = StoreVectors.uri(in: group, "challenge", "crew")
        social.net.space([
            SocialWorld.Net.row(group, mira, .comment, "a", ["subject": .string(uri), "text": "Go", "createdAt": "2026-10-18T08:00:00.000Z"]),
            SocialWorld.Net.row(group, jonas, .comment, "b", ["subject": "at://other", "text": "Elsewhere"]),
        ], partial: true)
        let notes = ChallengeNotesModel(social.cx, uri: uri)
        notes.start()
        await social.until { !notes.isLoading }
        #expect(notes.notes.isEmpty && social.net.count == 0)
        await social.world.signIn()
        social.world.openSpaces()
        await social.until { notes.notes.count == 1 }
        #expect(notes.notes[0].text == "Go" && notes.isPartial && social.net.asked(comments).isEmpty)
        social.net.fail("read")
        notes.retry()
        await social.until { notes.hasFailed }
        #expect(notes.notes.count == 1)
        notes.stop()
    }
}
