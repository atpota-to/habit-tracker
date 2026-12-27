// Whose name, picture and bio to show (docs/ios/port/06-utils-social.md
// §2.13, §3.9; `src/utils/profile.js`): the app's own profile record wins
// field by field, else the Bluesky profile. Its pictures are blob references,
// read as addresses elsewhere (05's `ImageService`).

import Foundation

/// A Bluesky profile: your session's, or someone's.
public struct ProfileSessionLite: Sendable, Hashable {
    public var handle: String?
    public var displayName: String?
    /// The picture's address.
    public var avatar: String?
    public var description: String?

    public init(handle: String? = nil, displayName: String? = nil, avatar: String? = nil, description: String? = nil) {
        self.handle = handle
        self.displayName = displayName
        self.avatar = avatar
        self.description = description
    }
}

public struct EffectiveProfile: Sendable, Hashable {
    /// The lexicon's caps, in graphemes.
    public static let displayNameMax = 64, bioMax = 256

    /// There is a profile record with anything in it.
    public var hasCustom: Bool
    public var handle: String
    /// The name, else the handle, else "".
    public var displayName: String
    public var description: String
    public var avatarBlob: BlobRef?
    public var bannerBlob: BlobRef?
    /// The Bluesky picture, for when `avatarBlob` is nil.
    public var bskyAvatarUrl: String?

    public init(hasCustom: Bool, handle: String, displayName: String, description: String,
                avatarBlob: BlobRef? = nil, bannerBlob: BlobRef? = nil, bskyAvatarUrl: String? = nil) {
        self.hasCustom = hasCustom
        self.handle = handle
        self.displayName = displayName
        self.description = description
        self.avatarBlob = avatarBlob
        self.bannerBlob = bannerBlob
        self.bskyAvatarUrl = bskyAvatarUrl
    }

    /// `custom` is the profile record (nil without one); every field falls
    /// back on its own, an empty one as if it weren't there.
    public static func resolve(_ custom: ProfileValue?, session: ProfileSessionLite?) -> EffectiveProfile {
        func first(_ values: String?...) -> String? { values.lazy.compactMap { $0 }.first { !$0.isEmpty } }
        let handle = session?.handle ?? ""
        return EffectiveProfile(
            hasCustom: custom.map { !$0.raw.isEmpty } ?? false,
            handle: handle,
            displayName: first(custom?.displayName, session?.displayName) ?? handle,
            description: first(custom?.descriptionText, session?.description) ?? "",
            avatarBlob: custom?.avatar,
            bannerBlob: custom?.banner,
            bskyAvatarUrl: first(session?.avatar))
    }
}
