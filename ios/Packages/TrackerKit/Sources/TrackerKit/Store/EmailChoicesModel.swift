// The address the account's host shares and the two choices over it, for
// Settings' two email rows (D-41; docs/ios/port/13-screens-social-you.md §11.2;
// `src/hooks/useEmailChoices.js`).
//
// The address is asked for only where it is shown. It lives in this model's
// memory, which goes with the page, and nowhere else on the device. Nothing is
// read or saved for an account on its way out, asked again after each wait.

import Foundation
import Observation

@MainActor @Observable public final class EmailChoicesModel {
    /// nil until the first read lands; with no `email` in it, none is kept and
    /// Settings has no rows for it.
    public private(set) var choices: EmailChoices?
    @ObservationIgnored private let auth: AuthSession
    @ObservationIgnored private var did: String?
    /// Counts what was asked: an answer a later one overtook says nothing.
    @ObservationIgnored private var asks = 0

    public init(auth: AuthSession) { self.auth = auth }

    private func mayAsk(_ did: String) -> Bool { auth.isAuthenticated && auth.session?.did == did && !auth.marks.isFlagged(did) }

    /// Reads them for the account you're in. A read that fails keeps what was
    /// known of it.
    public func read() async {
        guard let now = auth.session?.did, mayAsk(now) else {
            (did, choices) = (nil, nil)
            return
        }
        if now != did { (did, choices) = (now, nil) }
        asks += 1
        let ask = asks
        guard let read = try? await auth.client.emailChoices(as: now), ask == asks, mayAsk(now) else { return }
        choices = read
    }

    /// Turns one on or off: shown at once, and put back when it isn't kept.
    ///
    /// - Returns: whether nothing needs saying. False asks for
    ///   `YouSettings.emailChoiceFailed`.
    public func set(_ key: EmailChoices.Key, _ on: Bool) async -> Bool {
        guard let did, let before = choices, before[key] != on, mayAsk(did) else { return true }
        choices?[key] = on
        asks += 1
        let ask = asks
        let saved = try? await auth.client.setEmailChoice(key, on, as: did)
        guard self.did == did, mayAsk(did) else { return true }
        if let saved {
            if ask == asks { choices = saved }
            return true
        }
        choices?[key] = before[key]
        return false
    }
}
