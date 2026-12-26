// 05-utils-trackers.md §2.29's probe: a Bluesky profile that isn't there, and
// one that couldn't be asked for. Expected values: Node 22 over
// `src/utils/firstRunProfile.js#probeBskyProfile`.

import Foundation
import Testing
@testable import TrackerKit

struct ProfileProbeTests {
    private static let me = "did:plc:x"
    private static let nsid = "com.atproto.repo.getRecord"

    @Test func theProfileFound() async {
        let repo = FakeRepoAgent(did: Self.me)
        repo.put("app.bsky.actor.profile", "self", ["displayName": "Mira"])
        #expect(await FirstRunProfile.probeBskyProfile(repo, did: Self.me) == .found(["displayName": "Mira"]))
        #expect(repo.calls.map(\.input) == [["repo": .string(Self.me), "collection": "app.bsky.actor.profile", "rkey": "self"]])
        // An empty record is still a profile.
        repo.put("app.bsky.actor.profile", "self", [:])
        #expect(await FirstRunProfile.probeBskyProfile(repo, did: Self.me) == .found([:]))
    }

    @Test(arguments: [
        XRPCError(status: 400, code: "RecordNotFound", message: "Could not locate record: at://did:plc:x/app.bsky.actor.profile/self"),
        XRPCError(status: 404, code: "RecordNotFound", message: "Record not found"),
        XRPCError(status: 400, code: nil, message: "could not locate record"),
    ])
    func noProfile(_ error: XRPCError) async {
        let repo = FakeRepoAgent(did: Self.me)
        repo.fail(Self.nsid, with: error)
        #expect(await FirstRunProfile.probeBskyProfile(repo, did: Self.me) == .absent)
    }

    /// Never read as "no profile": it may be there.
    @Test func aProfileThatCouldntBeAskedFor() async {
        let errors: [any Error] = [
            XRPCError(status: 502, code: nil, message: "down"), XRPCError(status: 401, code: "ExpiredToken", message: "expired"),
            XRPCError(status: nil, code: nil, message: "offline"), URLError(.timedOut), CancellationError(),
        ]
        for error in errors {
            let repo = FakeRepoAgent(did: Self.me)
            repo.fail(Self.nsid, with: error)
            #expect(await FirstRunProfile.probeBskyProfile(repo, did: Self.me) == .failed, "\(error)")
            #expect(repo.calls.count == 1)
        }
    }

    /// A 404 in words of the host's own: its list settles it.
    @Test func aHostWithItsOwnWordsForIt() async {
        let front = XRPCError(status: 404, code: nil, message: "Not Found")
        let repo = FakeRepoAgent(did: Self.me)
        repo.fail(Self.nsid, with: front, front, front)
        #expect(await FirstRunProfile.probeBskyProfile(repo, did: Self.me) == .absent)
        #expect(repo.calls.map(\.nsid) == [Self.nsid, "com.atproto.repo.listRecords"])
        repo.fail("com.atproto.repo.listRecords", with: front)
        #expect(await FirstRunProfile.probeBskyProfile(repo, did: Self.me) == .failed)
        repo.put("app.bsky.actor.profile", "self", ["displayName": "Mira"])
        #expect(await FirstRunProfile.probeBskyProfile(repo, did: Self.me) == .failed)
    }

    @Test func nobodyToAsk() async {
        let repo = FakeRepoAgent(did: Self.me)
        #expect(await FirstRunProfile.probeBskyProfile(nil, did: Self.me) == .failed)
        #expect(await FirstRunProfile.probeBskyProfile(repo, did: nil) == .failed)
        #expect(await FirstRunProfile.probeBskyProfile(repo, did: "") == .failed)
        #expect(repo.calls.isEmpty)
        // An answer with no record in it wasn't read (`getRecord` throws; the JS says `absent`).
        #expect(await FirstRunProfile.probeBskyProfile(ScriptedRepoAgent { _ in ["uri": "at://x"] }, did: Self.me) == .failed)
    }
}
