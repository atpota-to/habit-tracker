// The composer's rules (docs/ios/port/06-utils-social.md §5.17;
// scripts/check-sharing.mjs).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ShareComposeTests {
    typealias C = ShareCompose
    typealias B = SharingBench

    static let mira = ComposeMention(did: B.MIRA, handle: "mira.test")
    static let nobody = "did:plc:nobody7fixturez1"

    static func payload(_ message: String = "", subject: String? = nil, trackerUri: String? = nil, mentions: [Mention]? = nil,
                        link: String = "", kind: ShareKind = .log, omitted: [String]? = nil) -> SharePayload {
        SharePayload(kind: kind, message: message, mentions: mentions, link: link, ogImageUrl: "", subject: subject, trackerUri: trackerUri,
                     omitted: omitted)
    }
    func xs(_ n: Int) -> String { String(repeating: "x", count: n) }

    @Test("the budget counts the mentions that will post") func budget() {
        let b = C.draftBudget("Hello", mentions: [Self.mira])
        #expect(b == DraftBudget(used: 18, left: 282, max: 300, over: 0))
        #expect(C.budgetWords(b, mentions: []) == "282 left")
        #expect(C.budgetWords(b, mentions: [Self.mira]) == "282 left, mentions included")
        #expect(C.budgetWords(b, mentions: [ComposeMention(did: B.MIRA, handle: "")]) == "282 left")
        #expect(C.budgetWords(nil, mentions: []) == nil)
        #expect(C.draftBudget("Hi", mentions: [ComposeMention(did: B.MIRA, handle: "")]).used == 2)
        let over = C.draftBudget(xs(295), mentions: [Self.mira])
        #expect(over.over == 8)
        #expect(C.budgetWords(over, mentions: [Self.mira]) == nil)
        #expect(C.overWords(over, mentions: [Self.mira]) == "Too long by 8. A Bluesky post holds 300 characters, mentions included.")
        #expect(C.overWords(C.draftBudget(xs(305), mentions: []), mentions: []) == "Too long by 5. A Bluesky post holds 300 characters.")
        #expect(C.overWords(b, mentions: []) == nil)
        #expect(C.overWords(nil, mentions: []) == nil)
    }

    @Test("what stops Post, a private space before everything") func blocker() throws {
        let run = try B.account.tracker("Run").uri, ready = Self.payload(subject: run)
        #expect(C.composeBlocker(payload: ready, message: "Hi") == nil)
        let space = ComposeBlocker(kind: .space, text: "This is in a private space, so it can’t go on Bluesky.")
        #expect(C.composeBlocker(payload: Self.payload(subject: B.pulse.uri), message: "Hi", online: false) == space)
        #expect(C.composeBlocker(payload: Self.payload(trackerUri: B.pulse.uri), message: "Hi") == space)
        #expect(C.composeBlocker(payload: Self.payload(subject: B.pulse.uri), message: "", online: false, signedIn: false) == space)
        #expect(C.composeBlocker(payload: ready, message: "Hi", online: false, signedIn: false)
            == ComposeBlocker(kind: .signedOut, text: "Sign in to post to Bluesky."))
        let offline = ComposeBlocker(kind: .offline, text: "You’re offline. Posting needs a connection.")
        #expect(C.composeBlocker(payload: ready, message: "Hi", online: false) == offline)
        let empty = ComposeBlocker(kind: .empty, text: "Write something to post.")
        #expect(C.composeBlocker(payload: ready, message: "  ") == empty)
        #expect(C.composeBlocker(payload: ready, message: nil) == empty)
        #expect(C.composeBlocker(payload: ready, message: "  ", mentions: [Self.mira]) == nil)
        let over = try #require(C.composeBlocker(payload: ready, message: xs(301)))
        #expect(over.kind == .over)
        #expect(over.text == "Too long by 1. A Bluesky post holds 300 characters.")
        #expect(C.blockerAnnouncement(over) == "Too long for a Bluesky post.")
        #expect(C.blockerAnnouncement(offline) == offline.text)
        #expect(C.blockerAnnouncement(empty) == "")
        #expect(C.blockerAnnouncement(nil) == "")
        #expect(ComposeBlockerKind.signedOut.rawValue == "signed-out")
    }

    @Test("a mention's words by where looking it up has got to") func mentions() {
        func said(_ m: ComposeMention?, _ text: String, _ remove: String) { #expect(C.mentionWords(m) == (text, remove)) }
        said(ComposeMention(did: B.MIRA, handle: "mira.test", status: .ok), "@mira.test", "Remove @mira.test")
        said(ComposeMention(did: B.MIRA, handle: "@mira.test"), "@mira.test", "Remove @mira.test")
        said(ComposeMention(did: Self.nobody, status: .missing), "Couldn’t find did:plc:nobody7…, so they aren’t mentioned", "Remove did:plc:nobody7…")
        said(ComposeMention(did: Self.nobody, displayName: "Nobody", status: .missing), "Couldn’t find Nobody, so they aren’t mentioned", "Remove Nobody")
        said(ComposeMention(did: Self.nobody, status: .finding), "Looking up did:plc:nobody7…", "Remove did:plc:nobody7…")
        said(ComposeMention(did: B.MIRA, handle: "mira.test", status: .missing), "Couldn’t find @mira.test, so they aren’t mentioned", "Remove @mira.test")
        said(nil, "Couldn’t find Someone, so they aren’t mentioned", "Remove Someone")
        #expect(C.shortDid("did:web:a.test") == "did:web:a.test")
        #expect(C.shortDid(nil) == "")
        #expect(C.postableMentions([Self.mira, ComposeMention(did: "", handle: "a"), ComposeMention(did: "did:x")]) == [Self.mira])
    }

    @Test("the one privacy sentence, the first that applies") func privacy() throws {
        #expect(C.composerPrivacy(payload: Self.payload(), offProfile: "Mood") == "Mood is off your profile, but this post is public on Bluesky.")
        #expect(C.composerPrivacy(payload: Self.payload(), offProfile: "") == "This tracker is off your profile, but this post is public on Bluesky.")
        #expect(C.composerPrivacy(payload: Self.payload(omitted: ["Mood"]), offProfile: "Mood") == "Bluesky posts are public, so Mood is left out.")
        #expect(C.composerPrivacy(payload: Self.payload()) == "Bluesky posts are public: anyone can see this one.")
        #expect(C.composerPrivacy(payload: nil) == "Bluesky posts are public: anyone can see this one.")
        #expect(C.composerPrivacy(payload: Self.payload(omitted: ["Mood", "Resting pulse"])) == "Bluesky posts are public, so Mood and Resting pulse are left out.")
        #expect(C.composerPrivacy(payload: Self.payload(omitted: ["a", "b", "", "c"])) == "Bluesky posts are public, so a, b and c are left out.")
        #expect(C.composerPrivacy(payload: Self.payload(omitted: ["a", "b", "c", "d"]))
            == "Bluesky posts are public, so 4 trackers that aren’t public are left out.")
        #expect(C.composerPrivacy(payload: Self.payload(), mentions: [Self.mira]) == "Bluesky posts are public, and @mira.test is told.")
        #expect(C.composerPrivacy(payload: Self.payload(), mentions: [Self.mira, ComposeMention(did: "did:x", handle: "x.test")])
            == "Bluesky posts are public, and the people you mention are told.")
        var all = Self.payload(omitted: ["Mood"])
        all.omittedAll = true
        #expect(C.composerPrivacy(payload: all) == "Bluesky posts are public, so your answers are left out.")
        let run = try B.account.tracker("Run")
        #expect(C.composerPrivacy(payload: Self.payload(), offProfile: C.offProfileName(run, visibility: "unlisted"))
            == "Run is off your profile, but this post is public on Bluesky.")
    }

    @Test("a tracker off your profile, saved or only drafted") func offProfile() throws {
        let run = try B.account.tracker("Run")
        func with(_ visibility: JSONValue?, name: JSONValue? = "Run") -> TrackerRef {
            var t = run
            t.value["visibility"] = visibility
            t.value["name"] = name
            return t
        }
        #expect(C.offProfileName(run) == nil)
        #expect(C.offProfileName(with("unlisted")) == "Run")
        #expect(C.offProfileName(run, visibility: "unlisted") == "Run")
        #expect(C.offProfileName(with("unlisted"), visibility: "public") == nil)
        #expect(C.offProfileName(run, visibility: "bogus") == nil)
        #expect(C.offProfileName(with(nil)) == "Run")
        #expect(C.offProfileName(with("unlisted", name: nil)) == "")
        #expect(C.offProfileName(B.pulse, visibility: "unlisted") == nil)
        #expect(C.offProfileName(nil) == nil)
    }

    @Test("auto-share's words") func autoShare() {
        let until = "Until you post the first one, each opens for you to check."
        #expect(C.autoShareWords() == "Public, on your own Bluesky account.")
        #expect(C.autoShareWords(enabled: true) == "Public, on your Bluesky account. \(until)")
        #expect(C.autoShareWords(offProfile: true) == "Public on Bluesky, though this tracker is off your profile.")
        #expect(C.autoShareWords(enabled: true, offProfile: true) == "Public on Bluesky, though this tracker is off your profile. \(until)")
        #expect(C.firstRunLine("Run") == "Post this one, and Run’s later posts go out without asking.")
        #expect(C.firstRunLine("") == "Post this one, and this tracker’s later posts go out without asking.")
        #expect(C.notNowWords("Run") == "Not posted. You’ll see Run’s next post before it goes out.")
        #expect(C.notNowWords(nil) == "Not posted. You’ll see this tracker’s next post before it goes out.")
        #expect([ShareKind.challenge, .invite, .log].map { C.copiedWords(Self.payload(kind: $0)) }
            == ["Challenge link copied", "Invite link copied", "Link copied"])
        #expect(C.copiedWords(nil) == "Link copied")
    }

    @Test("where a post opens on Bluesky") func postUrl() throws {
        let uri = "at://\(B.ME)/app.bsky.feed.post/3kpost"
        #expect(C.bskyPostUrl(uri, handle: "alexrivera.bsky.social") == "https://bsky.app/profile/alexrivera.bsky.social/post/3kpost")
        #expect(C.bskyPostUrl(uri, handle: "@alexrivera.bsky.social") == "https://bsky.app/profile/alexrivera.bsky.social/post/3kpost")
        #expect(C.bskyPostUrl(uri, handle: nil) == "https://bsky.app/profile/did%3Aplc%3Apreview7harness7fixturez/post/3kpost")
        #expect(C.bskyPostUrl(try B.account.tracker("Run").uri, handle: "a.b") == nil)
        #expect(C.bskyPostUrl("\(uri)?x", handle: "a.b") == nil)
        #expect(C.bskyPostUrl("\(uri)/x", handle: "a.b") == nil)
        #expect(C.bskyPostUrl(nil, handle: "a.b") == nil)
    }

    @Test("what can be posted, and whether leaving would lose anything") func draft() {
        let opened = Self.payload("Hi", mentions: [Mention(did: B.MIRA, handle: "mira.test")])
        let ok = ComposeMention(did: B.MIRA, handle: "mira.test", status: .ok)
        #expect(!C.draftChanged(opened, message: "Hi", mentions: [ok]))
        #expect(C.draftChanged(opened, message: "Hi there", mentions: [ok]))
        #expect(C.draftChanged(opened, message: "Hi", mentions: []))
        #expect(!C.draftChanged(nil, message: "x", mentions: []))
        #expect(C.isComposable(Self.payload("x")))
        #expect(C.isComposable(Self.payload(link: "https://a.test/")))
        #expect(C.isComposable(Self.payload(mentions: opened.mentions)))
        #expect(!C.isComposable(Self.payload()))
        #expect(!C.isComposable(nil))
        #expect(!C.isComposable(Self.payload("  ")))
        #expect(C.namesSpace(Self.payload(subject: B.pulse.uri)))
        #expect(!C.namesSpace(Self.payload(subject: "at://did:plc:a/to.atpota.tracker.number/r")))
        #expect(!C.namesSpace(nil))
    }
}
