// A report being written (docs/ios/port/13-screens-social-you.md §3.2, §3.4,
// §20.2): what is asked of the server and when, what each failure leaves, and
// the draft kept across a sign-in. Nothing here ever writes a record.

import Foundation
import Testing
@testable import TrackerKit

@MainActor struct ReportFormModelTests {
    private static let mira = ReportTarget(type: "account", did: "did:plc:mira", handle: "mira.test", name: "Mira Okafor")
    private static let run = ReportTarget(type: "entry", did: "did:plc:mira", uri: "at://did:plc:mira/to.atpota.tracker.entry/r1",
                                          collection: "to.atpota.tracker.entry", handle: "mira.test", label: "Run 8.4 km")
    private static let key = "report-draft:account:did:plc:mira"

    private let net = MockTransport()
    private let kv = MemoryKeyValueStore()
    private let sync = SyncStatus()

    private func form(_ target: ReportTarget = mira, backend: Bool = true, token: String? = "tok") -> ReportFormModel {
        let config = backend ? ServiceRig.backend : AppViewClientTests.config(nil)
        return ReportFormModel(target, service: ReportService(config: config, transport: net), drafts: ReportDrafts(kv: kv), sync: sync,
                               token: { token })
    }

    @Test func aReportSent() async {
        net.enqueue(.json(["success": true, "report": ["id": 7]]))
        let form = form(Self.run)
        #expect(form.phase == .form && form.problem == nil && !form.isHolding)
        form.reason = "spam"
        form.details = "  Same ad, twice.\n"
        #expect(form.isHolding)
        await form.send()
        #expect(form.phase == .sent && !form.isHolding && !form.isSending && kv.string(forKey: Self.key) == nil)
        #expect(net.requests.map(\.url.absoluteString) == ["https://bff.example/moderation/report"])
        #expect(ServiceRig.body(net.requests.last) == #"{"subjectType":"entry","reason":"spam","subjectUri":"at://did:plc:mira/to.atpota.tracker.entry/r1","subjectDid":"did:plc:mira","subjectCollection":"to.atpota.tracker.entry","details":"Same ad, twice."}"#)
        // It has gone: a second press sends nothing.
        await form.send()
        #expect(net.requests.count == 1)
    }

    /// A reason is asked for, and asking stops once one is chosen.
    @Test func aReasonIsNeeded() async {
        let form = form()
        form.details = "Something"
        await form.send()
        #expect(form.asksReason && form.phase == .form && form.problem == nil && net.requests.isEmpty)
        form.reason = "other"
        #expect(!form.asksReason)
    }

    /// Offline everything can be chosen and nothing is sent; it outranks what
    /// the last send ran into, which is there again once online.
    @Test func offline() async {
        net.enqueue(.json(["error": "rate_limited"], status: 429))
        let form = form()
        form.reason = "spam"
        await form.send()
        #expect(form.problem == .rateLimited)
        sync.set(online: false)
        #expect(form.problem == .offline && form.isHolding && form.phase == .form)
        await form.send()
        #expect(net.requests.count == 1)
        sync.set(online: true)
        #expect(form.problem == .rateLimited)
    }

    @Test(arguments: [
        (MockTransport.Answer.json(["error": "rate_limited"], status: 429), ReportFailure.rateLimited),
        (.json(["error": "expired"], status: 401), .signedOut),
        (.json(["error": "boom"], status: 500), .error),
        (.offline, .error),
    ])
    func whatFailedLeavesTheForm(_ answer: MockTransport.Answer, _ failure: ReportFailure) async {
        net.enqueue(answer, .json(["success": true]))
        let form = form()
        form.reason = "harassment"
        form.details = "Again"
        await form.send()
        #expect(form.phase == .form && form.problem == failure && form.needsSignIn == (failure == .signedOut) && !form.isSending)
        #expect(form.reason == "harassment" && form.details == "Again" && form.isHolding)
        // The same press tries again.
        await form.send()
        #expect(form.phase == .sent)
    }

    @Test func nowhereToSendOne() async {
        let none = form(backend: false)
        #expect(none.phase == .unavailable)
        // Set up, and with nowhere to keep reports: known only from its answer.
        net.enqueue(.json(["error": "not_configured"], status: 503))
        let told = form()
        told.reason = "spam"
        #expect(told.isHolding)
        await told.send()
        #expect(told.phase == .unavailable && !told.isHolding)
        await told.send()
        #expect(net.requests.count == 1)
    }

    /// No session at all reads as a lapsed one, and nothing is asked.
    @Test func withoutASession() async {
        let form = form(token: nil)
        form.reason = "spam"
        await form.send()
        #expect(form.needsSignIn && net.requests.isEmpty)
    }

    /// What was chosen waits for the sign-in, for this report and no other.
    @Test func theDraftAcrossASignIn() async {
        net.enqueue(.json(["error": "expired"], status: 401))
        let form = form()
        form.reason = "misleading"
        form.details = "Not her"
        await form.send()
        form.keep()
        #expect(kv.string(forKey: Self.key) == #"{"reason":"misleading","details":"Not her"}"#)
        form.signedInAgain()
        #expect(form.problem == nil)

        let back = self.form()
        #expect(back.reason == "misleading" && back.details == "Not her" && back.isHolding)
        #expect(self.form(Self.run).reason.isEmpty)
        back.discard()
        #expect(self.form().reason.isEmpty && kv.string(forKey: Self.key) == nil)
    }

    /// Only a lapsed session is forgiven by signing in.
    @Test func signingInForgivesNothingElse() async {
        net.enqueue(.json(["error": "rate_limited"], status: 429))
        let form = form()
        form.reason = "spam"
        await form.send()
        form.signedInAgain()
        #expect(form.problem == .rateLimited)
    }

    /// A draft anything else wrote: a reason the app doesn't offer, a note past
    /// its length, no JSON at all.
    @Test func aDraftThatIsNotOne() {
        let long = String(repeating: "a", count: 1200)
        for (kept, reason, details) in [
            (#"{"reason":"rude","details":"Hm"}"#, "", "Hm"), (#"{"reason":"spam","details":4}"#, "spam", ""),
            (#"{"reason":"spam","details":"\#(long)"}"#, "spam", String(repeating: "a", count: 1000)), ("null", "", ""), ("{", "", ""), ("[]", "", ""),
        ] {
            kv.setString(kept, forKey: Self.key)
            let form = form()
            #expect(form.reason == reason && form.details == details, "\(kept.prefix(40))")
        }
    }

    /// Another account never opens the last one's.
    @Test func draftsGoWithTheAccount() async throws {
        let social = try await SocialWorld()
        await social.world.signIn()
        let drafts = social.cx.caches.reportDrafts
        drafts[Self.key] = .init(reason: "spam", details: "x")
        drafts["report-draft:entry:at://x"] = .init(reason: "other", details: "")
        await social.change(to: "did:plc:other")
        #expect(drafts[Self.key] == nil && drafts["report-draft:entry:at://x"] == nil)
    }
}
