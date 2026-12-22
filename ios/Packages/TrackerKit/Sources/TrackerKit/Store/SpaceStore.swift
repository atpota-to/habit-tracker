// What this device knows of the account's spaces (docs/ios/port/02-store.md
// §1.17, §2.23, §3.8; `src/state/spaceStore.js`): whether they work here, the
// personal space and the groups. `TrackerStore` reads it and hears of every
// change; it knows nothing of `TrackerStore`.
//
// This is the state and the words to `TrackerStore` only. Nothing probes yet,
// so it stays `idle` ("not known yet"), and a load keeps whatever space
// records a snapshot painted. The probe, the listing and the groups' actions
// are 02 §4 step 11's.

import Foundation
import Observation

@MainActor @Observable public final class SpaceStore {
    /// `idle` before the first probe, `checking` while one is out.
    public enum Status: String, Sendable { case idle, checking, ready, unsupported }
    /// Who doesn't serve spaces: the app's own server, or the account's host.
    public enum Reason: String, Sendable { case backend, pds }

    public struct Group: Codable, Sendable, Hashable {
        /// The space's bare URI.
        public var uri: String
        public var authority: String
        public var skey: String
        /// The account made it.
        public var mine: Bool

        public init(uri: String, authority: String, skey: String, mine: Bool) {
            self.uri = uri
            self.authority = authority
            self.skey = skey
            self.mine = mine
        }
    }

    public internal(set) var status: Status = .idle
    public internal(set) var supported = false
    /// nil with `unsupported` when the probe got no answer: that is not a no.
    public internal(set) var reason: Reason?
    /// The account's own space; nil until it is made.
    public internal(set) var personal: String?
    public internal(set) var groups: [Group] = []
    public internal(set) var error: String?
    public internal(set) var errorStatus: Int?

    @ObservationIgnored private var listeners: [@MainActor () -> Void] = []

    public init() {}

    /// `allSpaceUris()`: the personal space, then the groups.
    public var allSpaceUris: [String] {
        [personal].compactMap(\.self) + groups.map(\.uri)
    }

    /// `subscribeSpaces`: `fn` runs after each change, before anything else
    /// does. There is no way to stop: the one listener lives as long.
    public func onChange(_ fn: @escaping @MainActor () -> Void) {
        listeners.append(fn)
    }

    /// `set(patch)`: the one way its state changes, so that no change goes
    /// unsaid.
    func update(_ change: (SpaceStore) -> Void) {
        change(self)
        for listener in listeners { listener() }
    }
}
