// Notes on a challenge (docs/ios/port/06-utils-social.md §2.9, §3.7; vectors
// §5.13; `src/utils/groupsNotes.js`): merging what was read with what this
// device posted, and the words around them. A note is a `…comment` whose
// subject is the challenge.

import Foundation

/// A note as any reader names it: the AppView, your repo, a space read, or the
/// post's own answer.
public struct ChallengeNoteInput: Sendable, Hashable {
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

/// One note, as the challenge's page draws it.
public struct ChallengeNote: Sendable, Hashable, Identifiable {
    public var id: String
    public var uri: String?
    public var did: String?
    public var text: String
    public var createdAt: String
    public var mine: Bool

    public init(id: String, uri: String? = nil, did: String? = nil, text: String, createdAt: String, mine: Bool) {
        self.id = id
        self.uri = uri
        self.did = did
        self.text = text
        self.createdAt = createdAt
        self.mine = mine
    }
}

public enum GroupsNotes {
    /// The lexicon's limit on a comment, in graphemes.
    public static let noteMax = 1500

    /// One record, whichever way it was read: every reader names it by its
    /// author and rkey. A note with no URI yet is named by what it says.
    private static func key(_ n: ChallengeNoteInput) -> String {
        if let uri = n.uri, !uri.isEmpty {
            if let rkey = SpaceURI.rkeyOf(uri), !rkey.isEmpty, let did = n.did, !did.isEmpty { return "\(did)|\(rkey)" }
            return uri
        }
        return "\(n.did ?? "")|\(n.createdAt ?? "")|\(n.text ?? "")"
    }

    /// Read notes plus your own kept ones, each once (the read one wins),
    /// oldest first. Notes with no words are left out.
    public static func mergeNotes(read: [ChallengeNoteInput], kept: [ChallengeNoteInput], myDid: String?) -> [ChallengeNote] {
        var seen: Set<[UInt8]> = []
        var out: [ChallengeNote] = []
        func add(_ n: ChallengeNoteInput) {
            let text = JSText.trim(n.text ?? "")
            guard !text.isEmpty else { return }
            let id = key(n)
            guard seen.insert(Array(id.utf8)).inserted else { return }
            out.append(ChallengeNote(id: id, uri: n.uri.flatMap { $0.isEmpty ? nil : $0 },
                                     did: n.did.flatMap { $0.isEmpty ? nil : $0 }, text: text, createdAt: n.createdAt ?? "",
                                     mine: myDid.map { !$0.isEmpty && $0 == n.did } ?? false))
        }
        for n in read { add(n) }
        for n in kept { add(n) }
        return out.stableSorted { a, b in
            let byTime = jsLocaleCompare(a.createdAt, b.createdAt)
            return (byTime == 0 ? jsLocaleCompare(a.id, b.id) : byTime) < 0
        }
    }

    /// Who a note is by: "You", their name, their handle, or "A member" (a
    /// group's) / "Someone" (a public challenge's) when nothing is known.
    public static func noteAuthor(_ note: ChallengeNote?, displayName: String?, handle: String?, space: Bool = false) -> String {
        if note?.mine == true { return "You" }
        if let displayName, !displayName.isEmpty { return displayName }
        if let handle, !handle.isEmpty { return "@" + (handle.hasPrefix("@") ? String(handle.dropFirst()) : handle) }
        return space ? "A member" : "Someone"
    }

    /// The one privacy sentence under the notes field, or '' where the page
    /// already says it (a space).
    public static func notesPrivacy(visibility: String?, space: Bool = false) -> String {
        if space { return "" }
        return visibility == "unlisted" ? "Notes show to anyone who opens the challenge." : "Notes are public, like the challenge."
    }
}
