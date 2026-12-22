// RecordUriRule: `RecordUriState`'s pure half
// (docs/ios/port/11-screens-home-checkin.md §2.2; `src/hooks/useRecordUri.js`,
// `useResolvedDid.js`). The JS hooks have no bench; every row is a branch of
// theirs, and the bullets of §2.2.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct RecordUriRuleTests {
    private let number = "to.atpota.tracker.number"

    @Test func theActorAsLookedUp() {
        #expect(RecordUriRule.actor("  @Mira.test ") == "Mira.test")
        #expect(RecordUriRule.actor("@@mira.test") == "@mira.test")
        #expect(RecordUriRule.actor(nil) == "")
        #expect(RecordUriRule.cacheKey("Mira.Test") == "mira.test")
    }

    @Test func beforeALookup() {
        let rows: [(String?, String?, Bool, ActorLookup)] = [
            ("", nil, true, .missing), (nil, nil, false, .missing), ("@", nil, true, .missing),
            ("did:plc:mira", nil, true, .ready(did: "did:plc:mira")), ("did:plc:mira", nil, false, .ready(did: "did:plc:mira")),
            ("mira.test", "did:plc:mira", true, .ready(did: "did:plc:mira")),
            ("mira.test", "did:plc:mira", false, .ready(did: "did:plc:mira")),
            ("mira.test", nil, false, .offline), ("@mira.test", nil, true, .resolving),
        ]
        for (actor, cached, online, want) in rows {
            #expect(RecordUriRule.start(actor: actor, cachedDid: cached, online: online) == want, "\(actor ?? "nil")")
        }
    }

    @Test func afterOne() {
        #expect(RecordUriRule.answered("did:plc:mira") == .ready(did: "did:plc:mira"))
        #expect(RecordUriRule.answered("nonsense") == .missing)
        #expect(RecordUriRule.answered(nil) == .missing)
        #expect(RecordUriRule.threw(.missing, online: true) == .missing)
        #expect(RecordUriRule.threw(.missing, online: false) == .missing)
        #expect(RecordUriRule.threw(.failed, online: true) == .failed)
        #expect(RecordUriRule.threw(.failed, online: false) == .offline)
    }

    @Test func thePagesUri() throws {
        let page = try #require(Permalinks.parseRecordRoute("/profile/mira.test/\(number)/abc/history"))
        #expect(RecordUriRule.facts(page, lookup: .ready(did: "did:plc:mira"))
            == RecordUriFacts(uri: "at://did:plc:mira/\(number)/abc", status: .ready))
        for (lookup, status) in [(ActorLookup.resolving, RecordUriFacts.Status.resolving), (.missing, .missing),
                                 (.offline, .offline), (.failed, .failed)] {
            #expect(RecordUriRule.facts(page, lookup: lookup) == RecordUriFacts(uri: nil, status: status))
        }
        let settings = try #require(Permalinks.parseRecordRoute("/profile/mira.test/\(number)/abc/edit/goal"))
        #expect(RecordUriRule.facts(settings, lookup: .ready(did: "did:plc:mira")).uri == "at://did:plc:mira/\(number)/abc")
        // The actor resolved but there is no URI to build.
        #expect(RecordUriRule.facts(.record(actor: "mira.test", nsid: number, rkey: "", space: nil, suffix: nil),
                                    lookup: .ready(did: "did:plc:mira")) == RecordUriFacts(uri: nil, status: .missing))
        #expect(RecordUriRule.facts(.profile(actor: "mira.test", tab: nil), lookup: .ready(did: "did:plc:mira"))
            == RecordUriFacts(uri: nil, status: .missing))
    }

    /// A space's address names its author's DID: nothing is looked up.
    @Test func inASpace() throws {
        let path = "/space/did:plc:auth/to.atpota.tracker.group/3kx/did:plc:me/\(number)/r2"
        let page = try #require(Permalinks.parseRecordRoute(path))
        for lookup in [ActorLookup.missing, .resolving, .offline] {
            #expect(RecordUriRule.facts(page, lookup: lookup) == RecordUriFacts(
                uri: "at://did:plc:auth/space/to.atpota.tracker.group/3kx/did:plc:me/\(number)/r2", status: .ready))
        }
        let bare = RecordRoute.record(actor: "", nsid: number, rkey: "r2",
                                      space: SpaceAddress(authority: "did:plc:auth", type: "t", skey: "3kx"), suffix: nil)
        #expect(RecordUriRule.facts(bare, lookup: .resolving) == RecordUriFacts(uri: nil, status: .missing))
    }
}
