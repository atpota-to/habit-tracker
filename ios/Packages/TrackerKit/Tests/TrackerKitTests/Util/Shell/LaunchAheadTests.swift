// When a launch may open on the saved session (docs/ios/port/03-services.md
// §2.2, "Opening ahead"; C-327). The rule is the web's: `opensAhead` and
// `initialize` at c8fe5884 in `src/hooks/useAuth.js` and
// `oauth-client-backend.js`, one case for each thing either asks.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct LaunchAheadTests {
    private static let did = "did:plc:x"

    private static func copy(onboardedAt: String? = "2026-10-01T10:00:00.000Z", trackers: Bool = true, folders: Bool = true) -> OnboardingFacts {
        OnboardingFacts(load: LoadFacts(status: .ready, loadedAt: nil, settledAt: nil), onboardedAt: onboardedAt, hasTrackers: trackers, hasFolders: folders)
    }

    private static func opens(saved: SavedSession? = SavedSession(did: did, termsAccepted: Terms.version), isDeleting: Bool = false,
                              copy: OnboardingFacts? = copy()) -> Bool {
        LaunchAhead(did: did, saved: saved, isDeleting: isDeleting, copy: copy).opens
    }

    @Test func opensOnAnAccountThisDeviceKnowsWhole() {
        #expect(Self.opens())
    }

    /// Another page than the account's own could be what the answer draws.
    @Test func waitsForAnythingLess() {
        // Never confirmed here, somebody else's, or refused last time.
        #expect(!Self.opens(saved: nil))
        #expect(!Self.opens(saved: SavedSession(did: "did:plc:y", termsAccepted: Terms.version)))
        #expect(!Self.opens(saved: SavedSession(did: nil, termsAccepted: Terms.version)))
        #expect(!Self.opens(saved: SavedSession(did: Self.did, hasEnded: true, termsAccepted: Terms.version)))
        // A deletion is known of here.
        #expect(!Self.opens(isDeleting: true))
        // Nothing to paint.
        #expect(!Self.opens(copy: nil))
    }

    /// Only terms known to be accepted, in this version or one after it: an
    /// app older than the server asks nobody again.
    @Test(arguments: [(nil, false), (0, false), (Terms.version, true), (Terms.version + 1, true)] as [(Int?, Bool)])
    func asksWhatTheAccountAccepted(_ accepted: Int?, _ opens: Bool) {
        #expect(Self.opens(saved: SavedSession(did: Self.did, termsAccepted: accepted)) == opens)
    }

    /// `looksFirstRun`, over each of the three things it reads.
    @Test(arguments: [
        ("2026-10-01T10:00:00.000Z", false, false, true), (nil, true, false, true), (nil, false, true, true),
        (nil, false, false, false), ("", false, false, false),
    ] as [(String?, Bool, Bool, Bool)])
    func waitsWhereFirstRunMayBeNext(_ onboardedAt: String?, _ trackers: Bool, _ folders: Bool, _ opens: Bool) {
        #expect(Self.opens(copy: Self.copy(onboardedAt: onboardedAt, trackers: trackers, folders: folders)) == opens)
    }
}
