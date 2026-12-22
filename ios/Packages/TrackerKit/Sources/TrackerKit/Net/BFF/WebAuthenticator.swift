// Net/BFF/WebAuthenticator.swift (owner 03; docs/ios/port/03-services.md §3.4,
// §2.5; C-15, C-135): the system's web sign-in sheet, which TrackerKit can't
// name. The app's is `ASWebAuthenticator`; tests script one.

import Foundation

public protocol WebAuthenticator: Sendable {
    /// Opens `url` in the sheet and answers the address the trip came back
    /// to, which only `callback` recognises (`AppConfig.nativeCallback`).
    /// Throws `WebAuthError.cancelled` when the person closed the sheet.
    @MainActor func authenticate(url: URL, callback: NativeCallback) async throws -> URL
}
