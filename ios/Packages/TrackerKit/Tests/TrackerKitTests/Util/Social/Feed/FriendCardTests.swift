// 13-screens-social-you.md §2.6 and §2.7: whose a card is, what More offers on
// yours and on theirs, what stands at its foot, and the thread under it. The
// readings were taken by running FriendCard.jsx and FeedThread.jsx on Node.

import Foundation
import Testing
@testable import TrackerKit

private typealias B = FriendsBench

struct FriendCardTests {
    private func card(_ items: [FeedItem], lead: Int = 0, handle: String? = B.mira.handle, name: String? = B.mira.name) -> FeedCardModel {
        FeedCardModel(id: "c", actorDid: items[0].actorDid, actorHandle: handle, actorName: name, items: items, lead: items[lead],
                      newest: 0, oldest: 0, at: 0)
    }

    // MARK: Whose

    @Test(arguments: [("Mira", "m.test", "Mira"), ("", "m.test", "@m.test"), (nil, "", "Someone")] as [(String?, String?, String)])
    func aNameTheirHandleOrSomeone(_ name: String?, _ handle: String?, _ said: String) {
        let card = card(B.miraMorning, handle: handle, name: name)
        #expect(FriendCard.personName(card) == said)
        #expect(FriendCard.person(card).handle == (handle == "" ? nil : handle))
    }

    @Test func aReplyNamesThemByTheirFirstName() {
        let card = card(B.miraMorning)
        #expect(FriendCard.replyTo(card, viewerDid: B.ME) == "Mira" && FriendCard.replyTo(card, viewerDid: B.mira.did) == nil)
    }

    // MARK: More

    @Test func theirsIsReportedByEntryAndBlocked() {
        let one = FriendCard.reports(card(B.miraMorning), locale: B.us, viewer: B.metric)
        #expect(one.map(\.label) == ["Report this check-in"])
        #expect(one[0].target == ReportTarget(type: "entry", did: B.mira.did, uri: B.miraMorning[0].uri, collection: "app.ethogram.entry",
                                              handle: B.mira.handle, name: B.mira.name, label: "Stretch"))
        // Several name themselves, the one its likes hang off first.
        let card = card(B.miraEvening, lead: 1)
        #expect(FriendCard.reports(card, locale: B.us, viewer: B.metric).map(\.label)
            == ["Report Water 8 glasses", "Report Run 8.4 km", "Report Meditate", "Report Reading 40m"])
        #expect(FriendCard.theirMenuLabel(card, canReport: true) == "More: report or block Mira Okafor")
        #expect(FriendCard.theirMenuLabel(card, canReport: false) == "More: block Mira Okafor")
        #expect(FriendCard.blockLabel(FriendCard.person(card)) == "Block Mira Okafor")
        // A step and the running clock are no records of their own.
        var running = B.miraEvening
        running[3].live = true
        running[2].type = .milestone
        #expect(FriendCard.reports(self.card(running), locale: B.us, viewer: B.metric).count == 2)
    }

    @Test func yoursIsShownHiddenAndDeletedByEntry() throws {
        let preview = B.preview
        let items = Array(preview.own.filter { ["Run", "Water"].contains($0.name) }.prefix(2))
        #expect(items.count == 2)
        let card = card(items, handle: "alexrivera.bsky.social", name: "Alex Rivera")
        func owns(_ trackers: [TrackerRef], viewer did: String? = B.ME) -> [FriendCard.OwnEntry] {
            FriendCard.ownEntries(card, viewerDid: did, trackers: trackers, entriesByTracker: preview.entries, locale: B.us, viewer: B.metric)
        }
        let yours = owns(preview.trackers)
        #expect(yours.count == 2 && yours.allSatisfy(\.isPublic) && FriendCard.privacy(card, owns: yours) == nil)
        let first = try #require(yours.first)
        #expect(first.visibilityLabel(single: true) == "Take it off your profile")
        #expect(first.visibilityLabel(single: false) == "Take \(first.name.short) off your profile")
        #expect(first.deleteLabel == "Delete \(first.name.long)")
        #expect(FriendCard.ownMenuLabel(yours) == "More: who can see or delete \(yours[0].name.long) and \(yours[1].name.long)")
        #expect(first.visibilityToast(public: false) == "\(first.name.long) is off your profile. It can still be looked up.")
        #expect(first.visibilityToast(public: true) == "\(first.name.long) is public: on your profile and in friends’ feeds.")
        // Someone else's viewer, or no viewer, gets none; nor does a tracker that is gone.
        #expect(owns(preview.trackers, viewer: B.mira.did).isEmpty && owns(preview.trackers, viewer: nil).isEmpty && owns([]).isEmpty)
    }

    @Test func offYourProfileIsWhatTheTrackerThenItsEntrySays() throws {
        var tracker = B.record("number", "run", ["name": "Run", "visibility": "public"])
        func entry(_ visibility: JSONValue?) -> EntryRef {
            B.record("entry", "3k", visibility.map { ["visibility": $0] } ?? [:])
        }
        let item = B.row(1, B.Person(did: B.ME, handle: "", name: ""), "Run", value: 5, at: "2026-10-18T20:05:00", trackerUri: tracker.uri)
        func own(_ entry: EntryRef, item: FeedItem = item) -> FriendCard.OwnEntry? {
            var item = item
            if item.uri != nil { item.uri = entry.uri }
            return FriendCard.ownEntry(item, trackers: [tracker], entriesByTracker: [tracker.uri: [entry]])
        }
        #expect([nil, "", "public", "unlisted"].map { own(entry($0))?.isPublic } == [true, true, true, false])
        #expect(own(entry("unlisted"))?.trackerIsOff == false)
        var step = item
        step.type = .milestone
        var none = item
        none.uri = nil
        #expect(own(entry("public"), item: step) == nil && own(entry("public"), item: none) == nil && own(entry("public"))?.visibilityLabel(single: true) != nil)
        // Its tracker off your profile takes it too, whatever it says itself (D-38).
        tracker.value["visibility"] = "unlisted"
        for visibility in [nil, "", "public", "unlisted"] as [JSONValue?] {
            #expect(own(entry(visibility))?.isPublic == false && own(entry(visibility))?.trackerIsOff == true)
        }
    }

    /// One whose tracker is off your profile has nothing to choose, only Delete.
    @Test func whatATrackerDecidesIsNotOffered() throws {
        let preview = B.preview
        let items = Array(preview.own.filter { ["Run", "Water"].contains($0.name) }.prefix(2))
        let card = card(items, handle: "alexrivera.bsky.social", name: "Alex Rivera")
        func owns(off names: Set<String>) -> [FriendCard.OwnEntry] {
            let trackers = preview.trackers.map { tracker in
                var tracker = tracker
                if let name = tracker.value["name"]?.stringValue, names.contains(name) { tracker.value["visibility"] = "unlisted" }
                return tracker
            }
            return FriendCard.ownEntries(card, viewerDid: B.ME, trackers: trackers, entriesByTracker: preview.entries, locale: B.us, viewer: B.metric)
        }
        #expect(FriendCard.choosable(owns(off: [])).count == 2)
        let one = owns(off: ["Run"])
        #expect(one.count == 2 && FriendCard.choosable(one).map(\.tracker.value["name"]) == ["Water"])
        #expect(FriendCard.ownMenuLabel(one).hasPrefix("More: who can see or delete "))
        #expect(FriendCard.privacy(card, owns: one) != nil, "and the card says which is off your profile")
        let none = owns(off: ["Run", "Water"])
        #expect(none.count == 2 && FriendCard.choosable(none).isEmpty)
        #expect(FriendCard.ownMenuLabel(none) == "More: delete \(none[0].name.long) and \(none[1].name.long)")
    }

    // MARK: The foot

    private let open = CardGate(allowed: true, reason: "", needsEdge: false)
    private let mutuals = CardGate(allowed: false, reason: "Only mutuals can respond here.", needsEdge: true)

    private func foot(_ items: [FeedItem], _ gate: CardGate, _ thread: CardThread, signedOut: Bool = false, word: ThreadWord? = nil,
                      likes: [LikeRef] = [], known: Bool = true) -> FriendCard.Foot {
        FriendCard.foot(card(items), gate: gate, thread: thread, signedOut: signedOut, word: word, likes: likes, known: known, own: .known, unliked: [])
    }

    @Test func aFigureOfNoneIsNoFigure() {
        var liked = B.miraMorning
        #expect(foot(liked, open, .link).likes == .button(count: nil, isPressed: false))
        liked[0].likeCount = 3
        liked[0].commentCount = 2
        #expect(foot(liked, open, .link).likes == .button(count: 3, isPressed: false) && foot(liked, open, .link).replies == .button(count: 2))
        // A visitor reads them, and still opens the thread.
        #expect(foot(liked, open, .link, signedOut: true).likes == .figure(count: 3) && foot(liked, open, .link, signedOut: true).replies == .button(count: 2))
        #expect(foot(liked, open, .open, signedOut: true).replies == .figure(count: 2))
    }

    @Test func whoCantAnswerReadsWhy() {
        let feed = foot(B.miraMorning, mutuals, .toggle(expanded: true))
        #expect(feed.likes == nil && feed.replies == nil && feed.note == "Only mutuals can respond here." && !feed.showsThread)
        // On the entry's own page the thread says it.
        let page = foot(B.miraMorning, mutuals, .open)
        #expect(page.note == nil && page.showsThread && page.likes == nil)
        // Nothing here to answer: neither buttons nor a reason.
        var clock = B.miraMorning
        clock[0].live = true
        #expect(foot(clock, mutuals, .link).note == nil && foot(clock, open, .link).likes == nil)
    }

    /// An open thread that is ready speaks for its card, so the two agree.
    @Test func anOpenThreadsGateIsTheCards() {
        var word = ThreadWord(allowed: true, ready: true, liked: true, likeCount: 4, replies: 2, loaded: true, readOnline: true)
        let agreed = foot(B.miraMorning, mutuals, .toggle(expanded: true), word: word)
        #expect(agreed.likes == .button(count: 4, isPressed: true) && agreed.replies == .button(count: 2) && agreed.showsThread && agreed.isAllowed)
        // Closed, it says nothing; nor does a read that failed or never left the device.
        #expect(foot(B.miraMorning, mutuals, .toggle(expanded: false), word: word).note != nil)
        word.failed = true
        #expect(foot(B.miraMorning, open, .toggle(expanded: true), word: word).likes == .button(count: nil, isPressed: false))
        word = ThreadWord(allowed: false, ready: true, reason: "")
        #expect(foot(B.miraMorning, open, .toggle(expanded: true), word: word).refusal == ThreadGate.limited)
    }
}

struct ThreadRowsTests {
    private let jonas = "did:plc:jonas"
    private func comment(_ did: String, handle: String? = nil, uri: String? = nil, _ text: String = "Dry at last") -> ThreadComment {
        ThreadComment(uri: uri ?? "at://\(did)/app.ethogram.comment/c1", did: did, handle: handle, text: text, createdAt: "2026-10-18T19:20:00.000Z")
    }
    private func rows(_ comments: [ThreadComment], viewer: String? = B.ME, _ profiles: [BskyProfile] = []) -> [ThreadRows.Row] {
        ThreadRows.rows(comments, me: (viewer, "Alex Rivera")) { did in profiles.first { $0.did == did } }
    }

    @Test func eachIsNamedAsWellAsItCanBe() {
        let known = BskyProfile(did: jonas, handle: "j.test", displayName: "Jonas Berg")
        #expect(rows([comment(jonas)], [known])[0].name == "Jonas Berg")
        #expect(rows([comment(jonas, handle: "old.test")], [BskyProfile(did: jonas, handle: "j.test")])[0].name == "@j.test")
        #expect(rows([comment(jonas, handle: "old.test")])[0].name == "@old.test" && rows([comment(jonas)])[0].name == "Someone")
        #expect(rows([comment(B.ME)])[0].name == "Alex Rivera" && rows([comment(B.ME, uri: "")])[0].id == "\(B.ME)-2026-10-18T19:20:00.000Z")
        #expect(rows([comment("", uri: "")])[0].id == "me-2026-10-18T19:20:00.000Z")
    }

    @Test func someoneElsesCanBeReportedOrBlocked() {
        let row = rows([comment(jonas, handle: "j.test")], [BskyProfile(did: jonas, displayName: "Jonas Berg")])[0]
        #expect(row.menuLabel == "More: Jonas Berg’s reply")
        #expect(row.report == ReportTarget(type: "comment", did: jonas, uri: "at://did:plc:jonas/app.ethogram.comment/c1",
                                           collection: "app.ethogram.comment", handle: "j.test", name: "Jonas Berg", label: "Dry at last"))
        // A handle standing for a name is no name.
        #expect(rows([comment(jonas, handle: "j.test")])[0].person == PersonRef(did: jonas, handle: "j.test"))
        #expect(rows([comment(B.ME)])[0].person == nil && rows([comment(jonas)], viewer: nil)[0].person == nil && rows([comment("")])[0].person == nil)
    }

    @Test func myName() {
        #expect(ThreadRows.myName(nil) == "You" && ThreadRows.myName(ProfileSessionLite(handle: "me.test")) == "@me.test")
        #expect(ThreadRows.myName(ProfileSessionLite(handle: "me.test", displayName: "Alex")) == "Alex")
    }

    private func view(_ comments: [ThreadComment] = [], isRecord: Bool = true, allowed: Bool = true, reason: String = "", loaded: Bool = true,
                      failed: Bool = false, online: Bool = true, live: Bool = true, signedOut: Bool = false, privacy: String? = nil) -> ThreadRows.View {
        ThreadRows.view(comments: comments, me: (signedOut ? nil : B.ME, "Alex"), profile: { _ in nil }, isRecord: isRecord, allowed: allowed,
                        reason: reason, loaded: loaded, failed: failed, online: online, live: live, signedOut: signedOut, privacy: privacy)
    }

    @Test func theFieldSaysWhoReadsAReply() {
        #expect(view().fieldNote == "Replies are public, like the check-in." && view().line == nil && view().reading == nil)
        #expect(view(online: false).fieldNote == "Replies are public, like the check-in. Yours goes when you’re back online.")
        #expect(view(online: false, privacy: "It is off your profile.").fieldNote == "It is off your profile. Yours goes when you’re back online.")
        #expect(view(loaded: false).reading == .loading && view(failed: true).reading == .failed && view(loaded: false).fieldNote != nil)
        // The running clock and a space are never read.
        #expect(view(isRecord: false, loaded: false).reading == nil)
        let refused = view([comment(jonas)], allowed: false, reason: "Only mutuals can respond here.")
        #expect(refused.fieldNote == nil && refused.line == "Only mutuals can respond here." && refused.rows.count == 1)
        #expect(view(allowed: false).isEmpty)
    }

    /// An empty answer from an AppView not seen answering proves nothing.
    @Test func aVisitorReadsNoneOnlyOnceItIsSo() {
        #expect(view(allowed: false, signedOut: true).line == "No replies yet.")
        #expect(view(allowed: false, live: false, signedOut: true).isEmpty)
        #expect(view(allowed: false, failed: true, signedOut: true).line == nil && view(allowed: false, failed: true, signedOut: true).reading == .failed)
        #expect(view([comment(jonas)], allowed: false, signedOut: true).line == nil)
    }

    @Test func whatIsSaidOnceSent() {
        #expect(ThreadRows.sent(online: true) == "Reply sent." && ThreadRows.sent(online: false) == "Reply saved. It goes when you’re back online.")
    }
}
