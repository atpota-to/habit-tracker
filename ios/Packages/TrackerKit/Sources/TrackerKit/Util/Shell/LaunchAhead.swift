// Whether a launch may open on the saved session while the server is still
// being asked about it (docs/ios/port/03-services.md §2.2, "Opening ahead";
// 00-conventions.md C-332; `src/hooks/useAuth.js#opensAhead`,
// `oauth-client-backend.js#initialize`).
//
// The account, its records and the code are on the phone, and the answer can
// take seconds. The app opens without it only where no answer could have drawn
// another page than the account's own. Whatever carries the session still
// waits for it (`BFFClient.settled`).

import Foundation

/// What this device kept of the last answer that confirmed a session.
public struct SavedSession: Sendable, Hashable {
    /// Whose it is.
    public var did: String?
    /// The server has said since that it is over.
    public var hasEnded: Bool
    /// The newest version of the terms the account had accepted, 0 for none;
    /// nil where the server didn't say.
    public var termsAccepted: Int?

    public init(did: String?, hasEnded: Bool = false, termsAccepted: Int? = nil) {
        self.did = did
        self.hasEnded = hasEnded
        self.termsAccepted = termsAccepted
    }
}

/// `opensAhead`. An address a sign-in comes back to never reaches a launch here:
/// only the sheet that opened it is handed one (§2.5).
public struct LaunchAhead: Sendable, Hashable {
    /// The account whose token this device would open with.
    public var did: String
    /// nil: its session was never confirmed here.
    public var saved: SavedSession?
    /// This device knows of a deletion, whosever: under way, over and not yet
    /// read, or one it couldn't let go of whole.
    public var isDeleting: Bool
    /// What this device's copy of the account's records says; nil with none to
    /// paint.
    public var copy: OnboardingFacts?

    public init(did: String, saved: SavedSession?, isDeleting: Bool, copy: OnboardingFacts?) {
        self.did = did
        self.saved = saved
        self.isDeleting = isDeleting
        self.copy = copy
    }

    public var opens: Bool {
        guard let saved, saved.did == did, !saved.hasEnded else { return false }
        // An answer that isn't known may be that they are due.
        guard let accepted = saved.termsAccepted, !Terms.isDue(accepted) else { return false }
        guard !isDeleting, let copy else { return false }
        return !Onboarding.looksFirstRun(copy)
    }
}
