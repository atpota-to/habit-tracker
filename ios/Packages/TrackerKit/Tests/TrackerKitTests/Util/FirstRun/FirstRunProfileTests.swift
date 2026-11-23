import Foundation
import Testing
import TrackerKit

/// `FirstRunProfile` against utils/firstRunProfile.js (its pure half): 05
/// §5.13.3's vectors, which are check-welcome's, then every row of
/// `js-leaves-people.json`. The probe itself (`probeBskyProfile`) reads the
/// network and is tested with its service (05 §4.2 step 7).
@Suite struct FirstRunProfileTests {
    // MARK: 05 §5.13.3

    @Test func whoInvitedYou() {
        // Only a DID is known: the invite can name no one.
        #expect(FirstRunProfile.inviterName(ref: "did:plc:x") == nil)
        #expect(FirstRunProfile.inviterName(ref: "mira.bsky.social") == "@mira.bsky.social")
        #expect(FirstRunProfile.inviterName(ref: "did:plc:x", displayName: "Mira Okafor", handle: "mira.bsky.social") == "Mira Okafor")
        #expect(FirstRunProfile.inviterHandle(ref: "did:plc:x", handle: "mira.bsky.social") == "@mira.bsky.social")
        #expect(FirstRunProfile.inviterHandle(ref: "did:plc:x") == nil)
        #expect(FirstRunProfile.inviterHandle(ref: nil) == nil)
    }

    @Test func whatFinishWrites() {
        let draft = FirstRunProfile.Fields(displayName: "Alex Rivera", description: "Runs on Sundays")
        // Use Bluesky writes nothing.
        #expect(FirstRunProfile.profileWrite(.sync, draft: draft, typedName: true, typedBio: true) == FirstRunProfile.Fields())
        #expect(FirstRunProfile.profileWrite(.import, draft: draft) == draft)
        // The prefilled name is not copied.
        #expect(FirstRunProfile.profileWrite(.fresh, draft: draft) == FirstRunProfile.Fields(displayName: "", description: ""))
        #expect(FirstRunProfile.profileWrite(.fresh, draft: draft, typedName: true) == FirstRunProfile.Fields(displayName: "Alex Rivera", description: ""))
        #expect(FirstRunProfile.Mode.allCases.map(\.rawValue) == ["sync", "import", "fresh"])
    }

    @Test func theProbesErrors() {
        // check-welcome's three errors. A 400 named RecordNotFound is the PDS's "no such record": absent.
        #expect(FirstRunProfile.isRecordNotFound(code: "RecordNotFound", status: 400, message: "Could not locate record"))
        #expect(FirstRunProfile.isRecordNotFound(code: "RecordNotFound", status: 400))
        // A 5xx, and a network error, are not: failed, never "no profile".
        #expect(!FirstRunProfile.isRecordNotFound(status: 502, message: "Proxy call failed (502)"))
        #expect(!FirstRunProfile.isRecordNotFound(message: "Failed to fetch"))
        #expect(!FirstRunProfile.isRecordNotFound())
        #expect(FirstRunProfile.isRecordNotFound(status: 404))
        // The same three as the errors 03 throws: what the probe catches.
        #expect(FirstRunProfile.isRecordNotFound(XRPCError(status: 400, code: "RecordNotFound", message: "Could not locate record")))
        #expect(!FirstRunProfile.isRecordNotFound(XRPCError(status: 502, code: nil, message: "Proxy call failed (502)")))
        #expect(!FirstRunProfile.isRecordNotFound(XRPCError(status: nil, code: nil, message: "Failed to fetch")))
        #expect(!FirstRunProfile.isRecordNotFound(XRPCError.notAuthenticated))
        #expect(FirstRunProfile.isRecordNotFound(HTTPStatusError(status: 404, message: "HTTP 404")))
        #expect(FirstRunProfile.isRecordNotFound(HTTPStatusError(status: 400, message: "Could not locate record: at://did:plc:a/app.bsky.actor.profile/self")))
        #expect(!FirstRunProfile.isRecordNotFound(HTTPStatusError(status: 500, message: "HTTP 500")))
        // An error that is neither names no record: a failed read.
        #expect(!FirstRunProfile.isRecordNotFound(CancellationError()))
        #expect(ProfileProbe.Status.allCases.map(\.rawValue) == ["found", "absent", "failed"])
        #expect(ProfileProbe(status: .found, record: ["displayName": "Alex"]).record == ["displayName": "Alex"])
        #expect(ProfileProbe(status: .absent).record == nil)
    }

    // MARK: The fixture, row by row

    @Test func everyRow() throws {
        let fixture: JSPeopleFixture = try JSLeavesFixture.load("js-leaves-people")
        var mismatches = Mismatches()
        for (index, row) in fixture.notFound.enumerated() {
            let got = FirstRunProfile.isRecordNotFound(code: row.e?.code, error: row.e?.error, status: row.e?.status, message: row.e?.message)
            let what = "isRecordNotFound row \(index) (\(row.e?.code ?? "-"), \(row.e?.error ?? "-"), \(row.e?.status.map(String.init) ?? "-"), \(row.e?.message ?? "-"))"
            mismatches.check(got, row.r, what)
            // An error with no `error` key is one 03's `XRPCError` can hold: read off it, and by 03's own rule, the answer is the JS's.
            if row.e?.error == nil {
                let thrown = XRPCError(status: row.e?.status, code: row.e?.code, message: row.e?.message ?? "")
                mismatches.check(FirstRunProfile.isRecordNotFound(thrown), row.r, "\(what), as an XRPCError")
                mismatches.check(thrown.isRecordNotFound, row.r, "\(what), by XRPCError.isRecordNotFound")
            }
        }
        for (index, row) in fixture.inviters.enumerated() {
            let what = "row \(index) (ref \(row.ref?.ref.map { "\"\($0)\"" } ?? "nil"), name \(row.profile?.displayName.map { "\"\($0)\"" } ?? "nil"), handle \(row.profile?.handle.map { "\"\($0)\"" } ?? "nil"))"
            mismatches.checkText(FirstRunProfile.inviterName(ref: row.ref?.ref, displayName: row.profile?.displayName, handle: row.profile?.handle), row.name,
                                 "inviterName \(what)")
            mismatches.checkText(FirstRunProfile.inviterHandle(ref: row.ref?.ref, handle: row.profile?.handle), row.handle, "inviterHandle \(what)")
        }
        for (index, row) in fixture.writes.enumerated() {
            let mode = try #require(FirstRunProfile.Mode(rawValue: row.mode))
            let draft = FirstRunProfile.Fields(displayName: row.draft?.displayName ?? "", description: row.draft?.description ?? "")
            let got = FirstRunProfile.profileWrite(mode, draft: draft, typedName: row.typed?.name ?? false, typedBio: row.typed?.bio ?? false)
            mismatches.checkText(got.displayName, row.r.displayName, "profileWrite row \(index) (\(row.mode)): displayName")
            mismatches.checkText(got.description, row.r.description, "profileWrite row \(index) (\(row.mode)): description")
        }
        mismatches.report("isRecordNotFound, inviterName, inviterHandle, profileWrite")
    }
}
