// "You follow them on Bluesky" (docs/ios/port/06-utils-social.md §5.12;
// scripts/check-friends.mjs).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct FriendsBlueskyTests {
    @Test func midSentence() {
        let rows = [("Sleep", "sleep"), ("Guitar practice", "guitar practice"), ("BJJ rolls", "BJJ rolls"),
                    ("MyFitnessPal steps", "MyFitnessPal steps"), ("  ", ""), ("A", "a"), ("Ab cD", "ab cD"),
                    ("iPhone time", "iPhone time"), ("Éclair", "éclair")]
        for (name, words) in rows { #expect(FriendsBluesky.midSentence(name) == words, "\(name)") }
        #expect(FriendsBluesky.midSentence(nil) == "")
        // A space ends the first word though a mark leans on it (Node).
        #expect(FriendsBluesky.midSentence("Run \u{301}Up") == "run \u{301}Up")
        #expect(FriendsBluesky.midSentence("B\u{A0}\u{301}B") == "b\u{A0}\u{301}B")
    }

    @Test func tracksLine() {
        #expect(FriendsBluesky.tracksLine(["Climbing", "Sleep", "8 glasses, 30 days"]) == "Tracks climbing, sleep")
        #expect(FriendsBluesky.tracksLine(["Sleep", "sleep"]) == "Tracks sleep")
        #expect(FriendsBluesky.tracksLine([]) == "" && FriendsBluesky.tracksLine(["  "]) == "")
    }

    /// App users you don't follow here yet, the most tracked first.
    @Test func suggestions() {
        let follows = [("did:ben", "ben.bsky.social", "Ben Ortiz"), ("did:priya", "priya.bsky.social", "Priya Nair"),
                       ("did:mira", "mira.bsky.social", "Mira Okafor"), ("did:nobody", "nobody.bsky.social", ""),
                       ("did:blocked", "blocked.bsky.social", ""), ("did:me", "", "")]
            .map { ActorSummary(did: $0.0, handle: $0.1, displayName: $0.2, avatar: "") }
        let trackers = ["did:ben": ["Guitar practice"], "did:priya": ["Climbing", "Sleep", "8 glasses, 30 days"],
                        "did:mira": ["Run"], "did:blocked": ["Cold plunges"], "did:me": ["Run"]]
        let list = FriendsBluesky.blueskySuggestions(follows: follows, trackersByDid: trackers, viewerDid: "did:me",
                                                     following: ["did:mira"], blocked: ["did:blocked"])
        #expect(list.map(\.displayName) == ["Priya Nair", "Ben Ortiz"])
        #expect(list.map(\.line) == ["Tracks climbing, sleep", "Tracks guitar practice"])
        #expect(FriendsBluesky.blueskySuggestions(follows: follows, trackersByDid: [:], viewerDid: "did:me").isEmpty)
    }
}
