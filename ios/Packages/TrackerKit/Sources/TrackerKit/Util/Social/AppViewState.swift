// What this session has seen of the AppView (docs/ios/port/06-utils-social.md
// §3.9, 00 C-70; `src/hooks/useFriendsAppView.js`): how far a screen may trust
// an empty answer from it.

/// The AppView as this session has found it.
public enum AppViewState: String, Sendable, CaseIterable {
    /// No AppView is configured: what reads it is "coming online".
    case dark
    /// Configured, but not yet seen answering, so an empty answer proves
    /// nothing and a count of 0 is hedged.
    case unknown
    /// It has answered with something real, so an empty answer is true.
    case live
    /// The device is offline, which only a profile's page says
    /// (`ProfilePage.trust`): `AppViewTrust` never does, and elsewhere offline
    /// comes by its own argument.
    case offline
}
