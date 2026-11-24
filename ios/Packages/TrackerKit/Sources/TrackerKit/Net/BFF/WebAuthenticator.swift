import Foundation

// The system's web sign-in sheet, as TrackerKit sees it (03 §2.5, §3.4;
// 00 C-15).
//
// The web sends the whole page to the backend's `/oauth/login` and comes
// back as a new page. The app asks the backend for the authorization
// address first (`BFFClient.resolveAuthURL`), shows it in a sheet, and the
// sheet hands back the address the sign-in ended on, which the backend
// builds on the app's callback (`to.atpota.tracker://oauth/callback?session=…&did=…`
// or `?error=…`). `AuthSession.login(handle:)` runs those three steps.
//
// The app implements this with `ASWebAuthenticationSession`
// (`Tracker/Platform/Auth/ASWebAuthenticator.swift`), which TrackerKit
// cannot import; the tests hand `AuthSession` a fake. What it throws,
// `WebAuthError`, is declared with the other errors in `Net/XRPCError.swift`
// (00 §3.5).

/// Shows the web sign-in sheet on an authorization address and hands back
/// the address the sign-in ended on.
///
/// The requirement is `@MainActor`: the sheet and the window it is shown
/// over are main-actor objects, and a main-actor app type gets a witness
/// that can touch them only when the protocol says so (00 §6.1).
public protocol WebAuthenticator: Sendable {
    /// Presents the sheet on `url` and returns the first address it was
    /// sent to whose scheme is `callbackScheme` (`AppConfig.callbackScheme`),
    /// as it was received.
    ///
    /// - Throws: `WebAuthError.cancelled` when the person closed the sheet,
    ///   `WebAuthError.failed` with its words when it could not be shown or
    ///   ended any other way.
    @MainActor func authenticate(url: URL, callbackScheme: String) async throws -> URL
}
