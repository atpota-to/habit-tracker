// First run's profile step: `src/utils/firstRunProfile.js`, its half that
// asks nothing of the network (docs/ios/port/05-utils-trackers.md §5.13.3;
// check-welcome.mjs). `probeBskyProfile`'s own rows are ProfileProbe's test's.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct FirstRunProfileTests {
    struct Offline: Error {}

    @Test func whatMeansThereIsNone() {
        #expect(FirstRunProfile.isRecordNotFound(XRPCError(status: 400, code: "RecordNotFound", message: "")))
        #expect(!FirstRunProfile.isRecordNotFound(XRPCError(status: 404, code: nil, message: "")))
        #expect(FirstRunProfile.isRecordNotFound(XRPCError(status: 400, code: "InvalidRequest", message: "Could not locate record: at://x")))
        #expect(!FirstRunProfile.isRecordNotFound(XRPCError(status: 502, code: nil, message: "Bad gateway")))
        #expect(!FirstRunProfile.isRecordNotFound(Offline()))
    }

    @Test func whoInvitedYou() {
        let link = PendingReferrer(did: "did:plc:x", ref: "mira.bsky.social")
        let bare = PendingReferrer(did: "did:plc:x", ref: "did:plc:x")
        func name(_ r: PendingReferrer?, _ n: String? = nil, _ h: String? = nil) -> String? {
            FirstRunProfile.inviterName(r, displayName: n, handle: h)
        }
        #expect(name(bare) == nil)
        #expect(name(link) == "@mira.bsky.social")
        #expect(name(link, "Mira Okafor", "mira.bsky.social") == "Mira Okafor")
        #expect(name(bare, "", "@mira.bsky.social") == "@mira.bsky.social")
        #expect(name(PendingReferrer(did: "did:plc:x", ref: " @mira.bsky.social ")) == "@mira.bsky.social")
        #expect(name(nil) == nil)
    }

    @Test func theInvitersHandle() {
        let bare = PendingReferrer(did: "did:plc:x", ref: "did:plc:x")
        #expect(FirstRunProfile.inviterHandle(bare, handle: "mira.bsky.social") == "@mira.bsky.social")
        #expect(FirstRunProfile.inviterHandle(bare, handle: nil) == nil)
        #expect(FirstRunProfile.inviterHandle(PendingReferrer(did: "did:plc:x", ref: "@mira.bsky.social"), handle: "") == "@mira.bsky.social")
        #expect(FirstRunProfile.inviterHandle(PendingReferrer(did: "did:plc:x", ref: "  "), handle: nil) == nil)
    }

    @Test func whatFinishWrites() {
        let draft = ProfileWords(displayName: "Alex Rivera", description: "Runs on Sundays")
        let none = ProfileWords(displayName: "", description: "")
        #expect(FirstRunProfile.profileWrite(.sync, draft: draft, typed: ProfileTyped(name: true, bio: true)) == none)
        #expect(FirstRunProfile.profileWrite(.import, draft: draft) == draft)
        #expect(FirstRunProfile.profileWrite(.fresh, draft: draft) == none)
        #expect(FirstRunProfile.profileWrite(.fresh, draft: draft, typed: ProfileTyped(name: true))
            == ProfileWords(displayName: "Alex Rivera", description: ""))
        #expect(FirstRunProfile.profileWrite(.fresh, draft: draft, typed: ProfileTyped(bio: true))
            == ProfileWords(displayName: "", description: "Runs on Sundays"))
        #expect(ProfileStart.allCases.map(\.rawValue) == ["sync", "import", "fresh"])
    }

    @Test func theProbesAnswers() {
        #expect(ProfileProbe.Status.allCases.map(\.rawValue) == ["found", "absent", "failed"])
        #expect(ProfileProbe.found(["displayName": "Alex"]) == ProfileProbe(status: .found, record: ["displayName": "Alex"]))
        #expect(ProfileProbe.absent.record == nil && ProfileProbe.failed.record == nil)
        #expect(ProfileProbe.absent != ProfileProbe.failed)
    }
}
