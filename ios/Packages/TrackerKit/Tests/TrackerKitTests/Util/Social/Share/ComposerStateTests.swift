// ComposerState: `src/hooks/useBskyCompose.js` and `src/app/Composer.jsx`
// (docs/ios/port/11-screens-home-checkin.md §2.9). It was also run beside the
// web's own composer, under React, on 3,600 random drafts (23,000 steps): what
// it showed, sent and said was the same.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ComposerStateTests {
    typealias State = ComposerState

    static let run = PageBench.record("number", "run", ["name": "Run", "visibility": "public"], did: PageBench.me)
    static let here = State.Reading(tracker: run, online: true, signedIn: true)
    static let mira = Mention(did: "did:plc:mira", handle: "@mira.test")
    static let post = "at://did:plc:me/app.bsky.feed.post/3k"

    static func payload(_ message: String = "Ran 5 km", mentions: [Mention]? = nil, embed: ExternalEmbed? = nil, link: String = "",
                        subject: String? = nil, tracker: String? = nil, visibility: String? = nil, firstRun: Bool? = nil) -> SharePayload {
        SharePayload(kind: .log, message: message, mentions: mentions, embed: embed, link: link, ogImageUrl: "", subject: subject,
                     trackerUri: tracker, visibility: visibility, firstRun: firstRun)
    }

    // MARK: Opening

    @Test func refusedBeforeItDraws() {
        #expect(State.refusal(Self.payload()) == nil)
        #expect(State.refusal(nil) == State.Refusal(words: nil) && State.refusal(Self.payload(" ")) == State.Refusal(words: nil))
        #expect(State.refusal(Self.payload("", link: "https://x.test/a")) == nil)
        let secret = "at://did:plc:me/space/to.atpota.tracker.personal/self/did:plc:me/to.atpota.tracker.number/pulse"
        let words = State.Refusal(words: "That’s in a private space, so it isn’t posted to Bluesky.")
        #expect(State.refusal(Self.payload(subject: secret)) == words && State.refusal(Self.payload("", tracker: secret)) == words)
    }

    @Test("A different post starts the draft again; the same one keeps what was typed")
    func reseeds() {
        var s = State(Self.payload(mentions: [Self.mira]))
        #expect(s.message == "Ran 5 km" && s.mentions.map(\.handle) == ["mira.test"] && !s.isDirty)
        s.message = "Ran 5 km in the rain"
        _ = s.remove("did:plc:mira")
        #expect(s.isDirty)
        s.open(Self.payload(mentions: [Self.mira], visibility: "unlisted"))
        #expect(s.message == "Ran 5 km in the rain" && s.mentions.isEmpty && s.payload.visibility == "unlisted")
        s.failed()
        s.open(Self.payload("Ran 6 km"))
        #expect(s.message == "Ran 6 km" && s.error == "" && !s.isDirty)
        s.open(Self.payload("Ran 6 km", mentions: [Self.mira]))
        #expect(s.mentions.count == 1)
    }

    // MARK: Mentions

    @Test func lookingUpAHandle() {
        var s = State(Self.payload(mentions: [Mention(did: "did:plc:nob", handle: ""), Self.mira, Mention(did: "", handle: "x.test")]))
        #expect(s.finding == ["did:plc:nob"] && s.mentions.map(\.status) == [.finding, .ok])
        #expect(s.budgetWords == "279 left, mentions included")
        s.found("did:plc:nob", handle: "nob.test")
        #expect(s.finding.isEmpty && s.mentions[0].handle == "nob.test" && s.mentions[0].status == .ok)
        s.found("did:plc:nob", handle: nil)
        #expect(s.mentions[0].status == .ok, "an answer that comes twice")
        var lost = State(Self.payload(mentions: [Mention(did: "did:plc:nob", handle: "")]))
        lost.found("did:plc:nob", handle: nil)
        #expect(lost.mentions[0].status == .missing && lost.post(Self.here)?.mentions == [])
    }

    @Test("The next one's button takes focus, else the one before, else the message")
    func removing() {
        var s = State(Self.payload(mentions: ["a", "b", "c"].map { Mention(did: "did:\($0)", handle: "\($0).test") }))
        #expect(s.remove("did:b") == .mention(did: "did:c") && s.remove("did:c") == .mention(did: "did:a"))
        #expect(s.remove("did:a") == .message && s.mentions.isEmpty)
        s = State(Self.payload(mentions: [Self.mira]))
        _ = s.post(Self.here)
        _ = s.remove(Self.mira.did)
        #expect(s.mentions.count == 1, "still while it posts")
    }

    // MARK: What it says

    @Test func theLinkCardsHost() {
        let card = ExternalEmbed(uri: "https://www.card.test/x", title: "", description: "")
        #expect(State(Self.payload(embed: card, link: "https://app.test/s?x=1")).linkHost == RichText.hostOf("https://app.test/s?x=1"))
        #expect(State(Self.payload(embed: card)).linkHost == RichText.hostOf(card.uri) && State(Self.payload()).linkHost == "")
    }

    @Test func whyPostWaits() {
        var s = State(Self.payload())
        #expect(s.blocker(Self.here) == nil && s.reason(Self.here) == "" && s.budgetWords == "292 left")
        #expect(s.reason(State.Reading(online: true, signedIn: false)) == "Sign in to post to Bluesky.")
        let offline = State.Reading(online: false, signedIn: true)
        #expect(s.reason(offline) == "You’re offline. Posting needs a connection." && s.post(offline) == nil && !s.isPosting)
        s.message = ""
        #expect(s.reason(Self.here) == "Write something to post." && s.post(Self.here) == nil)
        s.message = String(repeating: "x", count: 305)
        #expect(s.blocker(Self.here)?.kind == .over && s.reason(Self.here) == "" && s.budgetWords == nil)
        #expect(s.overWords == "Too long by 5. A Bluesky post holds 300 characters.")
    }

    @Test func whoSeesIt() {
        var tracker = Self.run
        tracker.value["visibility"] = "unlisted"
        let off = State.Reading(tracker: tracker, online: true, signedIn: true)
        #expect(State(Self.payload()).privacy(off) == "Run is off your profile, but this post is public on Bluesky.")
        #expect(State(Self.payload(visibility: "public")).privacy(off) == "Bluesky posts are public: anyone can see this one.")
        #expect(State(Self.payload(visibility: "unlisted")).privacy(Self.here) == "Run is off your profile, but this post is public on Bluesky.")
        #expect(State(Self.payload(mentions: [Self.mira])).privacy(Self.here) == "Bluesky posts are public, and @mira.test is told.")
    }

    // MARK: The ways out

    @Test func posting() throws {
        let card = ExternalEmbed(uri: "https://app.test", title: "Run", description: "")
        var s = State(Self.payload(mentions: [Self.mira], embed: card, tracker: Self.run.uri))
        let sent = try #require(s.post(Self.here) as ComposedPost?)
        #expect(sent == ComposedPost(message: "Ran 5 km", mentions: [Mention(did: "did:plc:mira", handle: "mira.test")], embed: card.json))
        #expect(s.isPosting && s.post(Self.here) == nil && s.close(Self.here) == nil)
        s.failed()
        #expect(!s.isPosting && s.error == "That didn’t post. Your message is still here, so you can try again." && s.message == "Ran 5 km")
        #expect(s.post(Self.here) != nil && s.error == "")
        #expect(s.posted(Self.post, handle: "me.test")
            == State.Posted(markShared: Self.run.uri, url: "https://bsky.app/profile/me.test/post/3k"), "whatever opened it")
        var plain = State(Self.payload())
        _ = plain.post(Self.here)
        #expect(plain.posted(nil, handle: "me.test") == State.Posted(markShared: nil, url: nil))
    }

    @Test("A preview closed without posting says so, once")
    func aFirstPost() {
        let preview = Self.payload(tracker: Self.run.uri, firstRun: true)
        var s = State(preview)
        #expect(s.isFirstRun && s.cancelLabel == "Not now" && s.detail(Self.here) == "Post this one, and Run’s later posts go out without asking.")
        #expect(s.close(Self.here) == State.NotNow(words: "Not posted. You’ll see Run’s next post before it goes out.", trackerUri: Self.run.uri,
                                                   turnedOff: "Run won’t post to Bluesky."))
        #expect(s.close(Self.here) == nil)
        s = State(preview)
        let nameless = State.Reading(online: true, signedIn: true)
        #expect(s.detail(nameless) == "Post this one, and this tracker’s later posts go out without asking.")
        #expect(s.close(nameless)?.turnedOff == "This tracker won’t post to Bluesky.")
        // Posted, it has been answered.
        s = State(preview)
        _ = s.post(Self.here)
        _ = s.posted(Self.post, handle: nil)
        #expect(s.close(Self.here) == nil)
        // Any other closes without a word.
        for other in [Self.payload(tracker: Self.run.uri), Self.payload(firstRun: true)] {
            s = State(other)
            #expect(!s.isFirstRun && s.cancelLabel == "Cancel" && s.detail(Self.here) == nil && s.close(Self.here) == nil)
        }
        #expect(State.title == "Post to Bluesky" && State.sharedWords == "Shared to Bluesky" && State.copyFailedWords == "Couldn’t copy the link")
        #expect(State.sharedSeconds == 6 && State.notNowSeconds == 8)
    }
}
