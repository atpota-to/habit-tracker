// utils/groupsNotes.js (06 §2.9, §3.7): notes on a challenge. Merging what
// was read with what this device posted, and the words around them. The
// store's notes hook reads and writes; the challenge page draws.
//
// A note is a `comment` record whose subject is the challenge. One note can
// be read several ways (the AppView, your repo, a space read, the post's own
// answer), and every way names it by its author and record key, so that is
// how two copies are known to be one.
//
// The JS keys a `Map` by string and compares by code unit, so the keys here
// do too (`JSStringMap`, `JSText.utf8Equal`).

/// A note as one of the readers hands it on: any field may be missing
/// (00 §5 renames 06's `NoteInput`, which is 10's view, to this).
/// `Codable` as the web keeps your posted notes on the device
/// (hooks/useChallengeNotes.js#writeKept: `{ uri, did, text, createdAt }`,
/// 13's `SocialCaches.challengeNotesKept`); a field left out is nil.
public struct ChallengeNoteInput: Sendable, Hashable, Codable {
    public var uri: String?
    public var did: String?
    public var text: String?
    public var createdAt: String?

    public init(uri: String? = nil, did: String? = nil, text: String? = nil, createdAt: String? = nil) {
        self.uri = uri
        self.did = did
        self.text = text
        self.createdAt = createdAt
    }
}

/// One note as the page draws it (mergeNotes' rows). `id` is the key the
/// copies were merged on; `text` is trimmed; `createdAt` is `""` for a note
/// that did not say.
public struct ChallengeNote: Sendable, Hashable, Identifiable {
    public var id: String
    public var uri: String?
    public var did: String?
    public var text: String
    public var createdAt: String
    public var mine: Bool

    public init(id: String, uri: String?, did: String?, text: String, createdAt: String, mine: Bool) {
        self.id = id
        self.uri = uri
        self.did = did
        self.text = text
        self.createdAt = createdAt
        self.mine = mine
    }
}

public enum GroupsNotes {
    /// NOTE_MAX: the lexicon's limit on a comment, in graphemes.
    public static let noteMax = 1500

    /// mergeNotes: the notes read and the ones this device kept, each once
    /// (the first copy wins, read before kept), oldest first. A note with no
    /// words is left out. `mine` is whether `myDid` wrote it.
    ///
    /// Ordered as the JS orders them: `createdAt` by `localeCompare`, then
    /// the key by `localeCompare`, a stable sort.
    public static func mergeNotes(read: [ChallengeNoteInput], kept: [ChallengeNoteInput], myDid: String?) -> [ChallengeNote] {
        var byKey = JSStringMap<ChallengeNoteInput>()
        for note in read + kept {
            guard !JSText.trim(note.text ?? "").isEmpty else { continue }
            let key = keyOf(note)
            if byKey[key] == nil { byKey.set(key, note) }
        }
        let notes = zip(byKey.keys, byKey.values).map { id, n in
            ChallengeNote(
                id: id,
                uri: truthy(n.uri),
                did: truthy(n.did),
                text: JSText.trim(n.text ?? ""),
                createdAt: n.createdAt ?? "",
                mine: truthy(myDid) != nil && n.did.map { did in JSText.utf8Equal(did, myDid ?? "") } == true)
        }
        return notes.stableSorted { a, b in
            let byTime = jsLocaleCompare(a.createdAt, b.createdAt)
            return (byTime != 0 ? byTime : jsLocaleCompare(a.id, b.id)) < 0
        }
    }

    /// noteAuthor: who a note is by, in words. "You", their name, their
    /// handle with one "@", or "A member" (a group's note) or "Someone" (a
    /// public challenge's) when nothing is known.
    public static func noteAuthor(_ note: ChallengeNote?, displayName: String?, handle: String?, space: Bool = false) -> String {
        if note?.mine == true { return "You" }
        if let displayName, !displayName.isEmpty { return displayName }
        if let handle, !handle.isEmpty {
            // `.replace(/^@/, '')`: one leading "@" goes.
            return "@" + (handle.utf8.first == UInt8(ascii: "@") ? String(handle.unicodeScalars.dropFirst()) : handle)
        }
        return space ? "A member" : "Someone"
    }

    /// notesPrivacy: the one privacy sentence under the notes field, or `""`
    /// in a space, whose page says it under its standings.
    public static func notesPrivacy(visibility: String?, space: Bool = false) -> String {
        if space { return "" }
        return visibility.map { JSText.utf8Equal($0, "unlisted") } == true
            ? "Notes show to anyone who opens the challenge."
            : "Notes are public, like the challenge."
    }

    /// keyOf: a record by its author and rkey, which every reader names it
    /// by; else its URI; else what it says and when.
    private static func keyOf(_ n: ChallengeNoteInput) -> String {
        let rkey = truthy(n.uri).flatMap(SpaceURI.rkeyOf).flatMap(truthy)
        if let rkey, let did = truthy(n.did) { return "\(did)|\(rkey)" }
        if let uri = truthy(n.uri) { return uri }
        return "\(n.did ?? "")|\(n.createdAt ?? "")|\(n.text ?? "")"
    }

    /// JS `x || null` of a string.
    private static func truthy(_ s: String?) -> String? {
        guard let s, !s.isEmpty else { return nil }
        return s
    }
}
