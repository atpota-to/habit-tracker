// The system's web sign-in sheet (docs/ios/port/03-services.md §2.5, §3.4;
// 00-conventions.md C-15, C-135): the account's own host signs the person in,
// and the sheet closes on the address only this app is told of. Safari's
// cookies are kept, so a host already signed in to doesn't ask again.

import AuthenticationServices
import TrackerKit
import UIKit

@MainActor final class ASWebAuthenticator: WebAuthenticator {
    private let isPrivate: Bool
    /// The sheet that is up. The system lets go of a session nothing holds.
    private var trip: Trip?

    /// - Parameter isPrivate: Leaves Safari's cookies out of it, and with them
    ///   the system's question of whether to go on. A test's: nobody is there
    ///   to answer.
    init(isPrivate: Bool = false) {
        self.isPrivate = isPrivate
    }

    func authenticate(url: URL, callback: NativeCallback) async throws -> URL {
        guard let window = Self.window() else { throw WebAuthError.failed("The sign-in sheet has no window to open over.") }
        // One sheet at a time: a trip begun over another ends it.
        trip?.end(.failure(.cancelled))
        let trip = Trip(over: window)
        self.trip = trip
        defer { if self.trip === trip { self.trip = nil } }
        return try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                trip.start(url: url, callback: callback.system, isPrivate: isPrivate, continuation)
            }
        } onCancel: {
            Task { @MainActor in trip.end(.failure(.cancelled)) }
        }
    }

    /// The window in use: the button that began this is in it.
    private static func window() -> UIWindow? {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let inFront = scenes.filter { $0.activationState == .foregroundActive }
        return (inFront + scenes).lazy.compactMap(\.keyWindow).first
    }

    /// What the system said, as the one asking hears it. The address is the
    /// answer; closing the sheet is no failure to speak of.
    nonisolated static func result(_ address: URL?, _ error: (any Error)?) -> Result<URL, WebAuthError> {
        if let address { return .success(address) }
        if let error = error as? ASWebAuthenticationSessionError, error.code == .canceledLogin { return .failure(.cancelled) }
        return .failure(.failed(error?.localizedDescription ?? "The sign-in came back with nothing."))
    }
}

/// One sheet, which ends once: the host answers, the person closes it, or
/// whoever asked stops waiting.
private final class Trip: NSObject, ASWebAuthenticationPresentationContextProviding {
    private let window: UIWindow
    private var session: ASWebAuthenticationSession?
    private var waiting: CheckedContinuation<URL, any Error>?

    init(over window: UIWindow) {
        self.window = window
    }

    func start(
        url: URL, callback: ASWebAuthenticationSession.Callback, isPrivate: Bool,
        _ continuation: CheckedContinuation<URL, any Error>
    ) {
        waiting = continuation
        // Called on whichever queue the system likes, with an error that can't
        // leave it: read there, then taken home.
        let session = ASWebAuthenticationSession(url: url, callback: callback) { @Sendable [weak self] address, error in
            let result = ASWebAuthenticator.result(address, error)
            Task { @MainActor in self?.end(result) }
        }
        session.presentationContextProvider = self
        session.prefersEphemeralWebBrowserSession = isPrivate
        self.session = session
        if Task.isCancelled {
            end(.failure(.cancelled))
        } else if !session.start() {
            end(.failure(.failed("The sign-in sheet didn’t open.")))
        }
    }

    func end(_ result: Result<URL, WebAuthError>) {
        guard let waiting else { return }
        self.waiting = nil
        // Takes the sheet down if it is still up.
        session?.cancel()
        session = nil
        waiting.resume(with: result.mapError { $0 as any Error })
    }

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor { window }
}

extension NativeCallback {
    fileprivate var system: ASWebAuthenticationSession.Callback {
        switch self {
        case .https(let host, let path): .https(host: host, path: path)
        case .customScheme(let scheme): .customScheme(scheme)
        }
    }
}
