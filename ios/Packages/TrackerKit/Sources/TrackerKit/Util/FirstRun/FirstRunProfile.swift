// First run's profile step, the parts that touch no network
// (docs/ios/port/05-utils-trackers.md §2.29; `src/utils/firstRunProfile.js`;
// vectors §5.13.3). The probe itself, `probeBskyProfile`, is
// `Services/ProfileProbe.swift`'s, over the repo client; its answer's type is
// here.
//
// The inviter's profile comes as the two fields read, not 03's `BskyProfile`,
// so this file waits for nothing.

import Foundation

/// `probeBskyProfile`'s answer. "There is no Bluesky profile" and "Bluesky
/// couldn't be asked" are told apart: only the first starts a profile fresh.
public struct ProfileProbe: Sendable, Hashable {
    public enum Status: String, Sendable, CaseIterable {
        case found, absent, failed
    }

    public var status: Status
    /// The `app.bsky.actor.profile` record; nil unless found.
    public var record: JSONObject?

    public init(status: Status, record: JSONObject? = nil) {
        self.status = status
        self.record = record
    }

    public static func found(_ record: JSONObject) -> ProfileProbe { ProfileProbe(status: .found, record: record) }
    public static let absent = ProfileProbe(status: .absent)
    public static let failed = ProfileProbe(status: .failed)
}

/// How the profile step fills the custom profile (`profileWrite`'s `mode`).
public enum ProfileStart: String, Sendable, CaseIterable {
    /// Use Bluesky: the custom profile stays empty and Bluesky's shows.
    case sync
    /// Import and edit: a copy.
    case `import`
    /// Start fresh, and the editor when there is no Bluesky profile.
    case fresh
}

/// A name and a bio, as Finish writes them: `""` writes nothing.
public struct ProfileWords: Sendable, Hashable {
    public var displayName: String
    public var description: String

    public init(displayName: String = "", description: String = "") {
        self.displayName = displayName
        self.description = description
    }
}

/// Which of the two fields the person typed in.
public struct ProfileTyped: Sendable, Hashable {
    public var name: Bool
    public var bio: Bool

    public init(name: Bool = false, bio: Bool = false) {
        self.name = name
        self.bio = bio
    }
}

public enum FirstRunProfile {
    /// `isRecordNotFound(e)`: the host said there is no such record
    /// (`RecordNotFound`, or "could not locate record"), never a bare 404.
    public static func isRecordNotFound(_ error: any Error) -> Bool {
        TrackerKit.isRecordNotFound(error)
    }

    /// `inviterName(ref, profile)`: who invited you, in words: their display
    /// name, else their "@handle", from the profile or the link itself. nil
    /// when only a DID is known, so the invite can name nobody.
    public static func inviterName(_ ref: PendingReferrer?, displayName: String?, handle: String?) -> String? {
        if let displayName, !displayName.isEmpty { return displayName }
        return inviterHandle(ref, handle: handle)
    }

    /// `inviterHandle(ref, profile)`: their "@handle", when it is known.
    public static func inviterHandle(_ ref: PendingReferrer?, handle: String?) -> String? {
        if let handle, !handle.isEmpty { return "@" + bare(handle) }
        let r = JSText.trim(ref?.ref ?? "")
        return r.isEmpty || Units.hasPrefix(r, "did:") ? nil : "@" + bare(r)
    }

    /// Without one leading `@`.
    private static func bare(_ handle: String) -> String {
        handle.unicodeScalars.first == "@" ? String(handle.unicodeScalars.dropFirst()) : handle
    }

    /// `profileWrite(mode, draft, typed)`: what Finish writes. Starting
    /// fresh writes only what was typed: an untouched field keeps following
    /// Bluesky, so a later change of name there still shows here.
    public static func profileWrite(_ start: ProfileStart, draft: ProfileWords = .init(), typed: ProfileTyped = .init()) -> ProfileWords {
        switch start {
        case .sync: ProfileWords()
        case .import: draft
        case .fresh: ProfileWords(displayName: typed.name ? draft.displayName : "", description: typed.bio ? draft.description : "")
        }
    }
}
