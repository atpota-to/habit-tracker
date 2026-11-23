// utils/profile.js (06 §2.13, §3.9): the profile the app shows for an
// account. Its own profile record (`to.atpota.tracker.profile`) wins over
// the Bluesky profile field by field, so an account with no Bluesky
// profile still has a name, and one that imported and edited theirs sees
// their own values. Pure: the blob refs are turned into addresses
// elsewhere (05's ImageService).

/// The Bluesky side of a profile, as the session or `getProfiles` gives it:
/// the fallback for each field the app's own record leaves out.
public struct ProfileSessionLite: Sendable, Hashable {
    public var handle: String?
    public var displayName: String?
    /// The avatar's address.
    public var avatar: String?
    public var description: String?

    public init(handle: String? = nil, displayName: String? = nil, avatar: String? = nil, description: String? = nil) {
        self.handle = handle
        self.displayName = displayName
        self.avatar = avatar
        self.description = description
    }
}

/// The fields a profile is drawn from, each already fallen back.
public struct EffectiveProfile: Sendable, Hashable {
    /// DISPLAY_NAME_MAX and BIO_MAX: the editor's caps, as in the lexicon
    /// (and `app.bsky.actor.profile`).
    public static let displayNameMax = 64
    public static let bioMax = 256

    /// Whether the account has a profile record of its own with anything in
    /// it. Any key counts, `$type` and `createdAt` included.
    public var hasCustom: Bool
    /// The session's handle, or "".
    public var handle: String
    /// The record's name, else the Bluesky name, else the handle, else "".
    public var displayName: String
    /// The record's bio, else the Bluesky one, else "".
    public var description: String
    /// The record's own avatar and banner, to resolve into addresses.
    public var avatarBlob: BlobRef?
    public var bannerBlob: BlobRef?
    /// The Bluesky avatar's address: the avatar when the record has none.
    public var bskyAvatarUrl: String?

    public init(hasCustom: Bool, handle: String, displayName: String, description: String, avatarBlob: BlobRef? = nil,
                bannerBlob: BlobRef? = nil, bskyAvatarUrl: String? = nil) {
        self.hasCustom = hasCustom
        self.handle = handle
        self.displayName = displayName
        self.description = description
        self.avatarBlob = avatarBlob
        self.bannerBlob = bannerBlob
        self.bskyAvatarUrl = bskyAvatarUrl
    }

    /// effectiveProfile(profileValue, session). A field that is missing or
    /// empty falls back on its own; nothing is trimmed.
    ///
    /// The record is read through its lens, so a field of the wrong kind
    /// reads as missing (01 §4.3): a name or a bio that is not a string
    /// falls back to Bluesky's, and an avatar or a banner that is not an
    /// object is none. The JS would hand such a value on as it is, to code
    /// that cannot draw it; an empty object is still a blob, as there.
    public static func resolve(_ custom: ProfileValue?, session: ProfileSessionLite?) -> EffectiveProfile {
        let handle = nonEmpty(session?.handle) ?? ""
        return EffectiveProfile(
            hasCustom: !(custom?.raw.isEmpty ?? true),
            handle: handle,
            displayName: nonEmpty(custom?.displayName) ?? nonEmpty(session?.displayName) ?? handle,
            description: nonEmpty(custom?.descriptionText) ?? nonEmpty(session?.description) ?? "",
            avatarBlob: custom?.avatar,
            bannerBlob: custom?.banner,
            bskyAvatarUrl: nonEmpty(session?.avatar))
    }

    private static func nonEmpty(_ s: String?) -> String? {
        s.flatMap { $0.isEmpty ? nil : $0 }
    }
}
