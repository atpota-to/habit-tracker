// Someone's public face as the public AppView gives it (docs/ios/port/
// 03-services.md §2.2a, §3.8; `src/services/identityService.js`).

import Foundation

/// The public fields an account list keeps, one account of
/// `loadAccountProfiles`' answer. nil or `""` leaves what was saved.
public struct AccountProfile: Sendable, Hashable {
    public var handle: String?
    public var displayName: String?
    public var avatar: String?

    public init(handle: String? = nil, displayName: String? = nil, avatar: String? = nil) {
        self.handle = handle
        self.displayName = displayName
        self.avatar = avatar
    }
}
