import Foundation

// utils/firstRunProfile.js (05 §2.29), the pure half: first run's profile
// step. Who an invite is from, in words; what Finish writes for each way of
// starting a profile; and how the PDS says "no such record". The read
// itself, `probeBskyProfile`, is Services/ProfileProbe.swift (05 §4.2
// step 7) and answers with the `ProfileProbe` declared here.

/// What reading the account's Bluesky profile came to. `absent` (there is
/// none) is told apart from `failed` (Bluesky could not be asked: offline, a
/// 5xx, a timeout): only the first may start the profile fresh.
public struct ProfileProbe: Sendable, Hashable {
    public enum Status: String, Sendable, CaseIterable {
        case found, absent, failed
    }

    public var status: Status
    /// The `app.bsky.actor.profile` record when it was found.
    public var record: JSONObject?

    public init(status: Status, record: JSONObject? = nil) {
        self.status = status
        self.record = record
    }
}

public enum FirstRunProfile {
    /// The three ways first run starts a profile.
    public enum Mode: String, Sendable, CaseIterable {
        /// Use Bluesky: nothing is written, the app reads the Bluesky profile.
        case sync
        /// Import and edit: a copy for this app.
        case `import`
        /// Start fresh, and the editor shown when there is no Bluesky profile.
        case fresh
    }

    /// The name and bio Finish writes. Both are always there; `""` is "not written".
    public struct Fields: Sendable, Hashable {
        public var displayName: String
        public var description: String

        public init(displayName: String = "", description: String = "") {
            self.displayName = displayName
            self.description = description
        }
    }

    /// isRecordNotFound: the PDS's "no such record", from the four keys
    /// the JS reads of an error. The name `RecordNotFound` as the error's
    /// `code` (through the BFF) or its `error` (from a PDS, where it comes
    /// with a 400), a 404, or a message that says "could not locate record"
    /// in any case. `isRecordNotFound(_:)` reads them off 03's error types.
    public static func isRecordNotFound(code: String? = nil, error: String? = nil, status: Int? = nil, message: String? = nil) -> Bool {
        if let code, JSText.utf8Equal(code, "RecordNotFound") { return true }
        if let error, JSText.utf8Equal(error, "RecordNotFound") { return true }
        if status == 404 { return true }
        return containsIgnoringASCIICase(message ?? "", "could not locate record")
    }

    /// isRecordNotFound, of what a read threw. An `XRPCError` (a read
    /// through the backend) is read by its code, status and message, and an
    /// `HTTPStatusError` (a public host) by its status and message, as the
    /// JS reads those keys of whatever it caught. Any other error (no
    /// connection, a timeout) names no record: the read failed.
    public static func isRecordNotFound(_ error: any Error) -> Bool {
        if let error = error as? XRPCError { return isRecordNotFound(code: error.code, status: error.status, message: error.message) }
        if let error = error as? HTTPStatusError { return isRecordNotFound(status: error.status, message: error.message) }
        return false
    }

    /// inviterName: who invited you, in words. Their display name, else
    /// their "@handle" (from their profile, or the invite's own `ref`), or
    /// nil when only a DID is known: then the invite can name no one.
    ///
    /// `ref` is what the invite link carried (`pendingReferrer.ref`), and
    /// `displayName` and `handle` are their profile's, when it resolved.
    public static func inviterName(ref: String?, displayName: String? = nil, handle: String? = nil) -> String? {
        if let displayName, !displayName.isEmpty { return displayName }
        return inviterHandle(ref: ref, handle: handle)
    }

    /// inviterHandle: the inviter's "@handle" when it is known, for under
    /// the name. From the profile, else from a `ref` that is not a DID.
    public static func inviterHandle(ref: String?, handle: String? = nil) -> String? {
        if let handle, !handle.isEmpty { return "@" + droppingAt(handle) }
        let typed = JSText.trim(ref ?? "")
        guard !typed.isEmpty, !typed.utf8.starts(with: "did:".utf8) else { return nil }
        return "@" + droppingAt(typed)
    }

    /// profileWrite: the name and bio Finish writes. Use Bluesky writes
    /// nothing. Import and edit writes the copy in the fields. Start fresh
    /// writes only what the person typed: a field they did not touch keeps
    /// following Bluesky, so a later change of name there still shows here.
    public static func profileWrite(_ mode: Mode, draft: Fields = Fields(), typedName: Bool = false, typedBio: Bool = false) -> Fields {
        switch mode {
        case .sync: Fields()
        case .import: draft
        case .fresh: Fields(displayName: typedName ? draft.displayName : "", description: typedBio ? draft.description : "")
        }
    }

    // MARK: Private

    /// `s.replace(/^@/, '')`, by scalar.
    private static func droppingAt(_ s: String) -> String {
        guard s.unicodeScalars.first == "@" else { return s }
        return String(s.unicodeScalars.dropFirst())
    }

    /// `/needle/i.test(s)` for an ASCII needle in lower case. A JS `i`
    /// without `u` folds ASCII letters only: the Kelvin sign is no "k".
    private static func containsIgnoringASCIICase(_ s: String, _ needle: String) -> Bool {
        let folded = s.utf8.map { byte in byte >= UInt8(ascii: "A") && byte <= UInt8(ascii: "Z") ? byte + 32 : byte }
        return JSText.includes(String(decoding: folded, as: UTF8.self), needle)
    }
}
