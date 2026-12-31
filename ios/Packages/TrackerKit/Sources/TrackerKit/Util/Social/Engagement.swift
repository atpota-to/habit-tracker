// Who may like and reply (docs/ios/port/06-utils-social.md §2.10, §3.9;
// `src/utils/engagement.js`). A tracker carries its own mode, since a viewer
// can't read the owner's preferences: one without it is open to everyone, and
// the account's default is only what a new tracker is stamped with. The gate
// is like `visibility`, not access control: the records are public, and this
// app leaves out the controls a viewer may not use.

import Foundation

/// Whether you like something, and how many do.
public struct LikeCount: Sendable, Hashable {
    public var liked: Bool
    public var count: Int

    public init(liked: Bool, count: Int) {
        self.liked = liked
        self.count = count
    }
}

public extension Engagement {
    /// `DEFAULT_ENGAGEMENT`.
    static let `default`: Engagement = .everyone

    /// The picker's options, permissive to restrictive. A gate applies from the
    /// moment it is set: likes and replies already given are records in other
    /// people's repos, so no line promises they go.
    static let options: [(value: Engagement, label: String, help: String)] = [
        (.everyone, "Everyone", "Anyone can like or reply."),
        (.followers, "Followers", "Only accounts that follow you."),
        (.following, "People you follow", "Only accounts you follow."),
        (.mutuals, "Mutuals", "Only people you follow who follow you back."),
        (.nobody, "No one", "No new likes or replies. Ones already given stay."),
    ]

    var label: String {
        Self.options.first { $0.value == self }?.label ?? ""
    }

    /// A stored mode's label; an unknown or missing one reads as Everyone.
    static func label(_ raw: String?) -> String {
        effective(raw: raw).label
    }

    /// A mode this app knows, else nil.
    static func normalized(_ raw: String?) -> Engagement? {
        raw.flatMap(Engagement.init(rawValue:))
    }

    /// The gate every viewer applies: the tracker's own `engagement`, else
    /// everyone. An owner reads the same answer, so their settings never show a
    /// mode their viewers don't apply.
    static func effective(raw: String?) -> Engagement {
        normalized(raw) ?? .default
    }

    /// What a tracker's settings save for a choice: the mode itself, never
    /// "inherit".
    static func toSave(_ raw: String?) -> Engagement {
        effective(raw: raw)
    }

    /// The five modes as a picker shows them, the account's default marked
    /// ("Followers · your default").
    static func pickerOptions(default raw: String?) -> [(value: Engagement, label: String)] {
        let own = effective(raw: raw)
        return options.map { ($0.value, $0.value == own ? "\($0.label) · your default" : $0.label) }
    }

    /// Whether `viewerDid` may like and reply to something of `ownerDid`'s
    /// under a stored mode. The owner always may. Signed out nobody may: a like
    /// or a reply is a record in the viewer's own repo. An unknown edge
    /// (`rel` nil, or either of its two) refuses.
    static func canEngage(ownerDid: String?, viewerDid: String?, mode raw: String?, rel: Relationship? = nil) -> Bool {
        guard let viewerDid, !viewerDid.isEmpty else { return false }
        if let ownerDid, JSText.utf8Equal(ownerDid, viewerDid) { return true }
        let viewerFollowsOwner = rel?.viewerFollowsOwner == true
        let ownerFollowsViewer = rel?.ownerFollowsViewer == true
        return switch effective(raw: raw) {
        case .everyone: true
        case .followers: viewerFollowsOwner
        case .following: ownerFollowsViewer
        case .mutuals: viewerFollowsOwner && ownerFollowsViewer
        case .nobody: false
        }
    }

    /// Whether the gate needs to know that the owner follows the viewer, which
    /// only the AppView can say.
    static func needsOwnerEdge(_ raw: String?) -> Bool {
        [.following, .mutuals].contains(normalized(raw))
    }

    /// Whether the gate needs your follow of the owner, which your own records
    /// say.
    static func needsViewerEdge(_ raw: String?) -> Bool {
        [.followers, .mutuals].contains(normalized(raw))
    }

    /// The line under a card or a thread whose gate needs your follow while your
    /// follows aren't read: not following someone proves nothing yet. While they
    /// load (`.wait`) nothing is said.
    static let followsUnknown: [OwnRecordsState: String] = [
        .failed: "Likes and replies wait for who you follow, which couldn’t be loaded.",
        .offline: "Likes and replies wait for who you follow, which loads when you’re back online.",
    ]

    /// Why Follow waits, for its toast.
    static let followWaits: [OwnRecordsState: String] = [
        .failed: "Who you follow couldn’t be loaded.",
        .offline: "Who you follow loads when you’re back online.",
    ]

    /// Why a gate is closed to this viewer; "" for one open to everyone.
    static func blockedReason(_ raw: String?) -> String {
        switch effective(raw: raw) {
        case .everyone: ""
        case .followers: "Only followers can respond here."
        case .following: "Only people the owner follows can respond here."
        case .mutuals: "Only mutuals can respond here."
        case .nobody: "Responses are turned off here."
        }
    }

    /// The AppView's count with your own fresh tap folded in, so a like or an
    /// unlike shows at once and never counts twice. `likes` are your like
    /// records. `known` false: they aren't read yet, so the AppView's
    /// `likedByMe` stands for yours unless you took it back this session
    /// (`unliked`).
    static func likeCountWithLocal(likeCount: Int?, likedByMe: Bool?, uri: String?, likes: [LikeRef],
                                   known: Bool = true, unliked: Set<String>? = nil) -> LikeCount {
        likeCountWithLocal(likeCount: likeCount, likedByMe: likedByMe, uri: uri,
                           liked: { uri in likes.contains { $0.like.subject.map { JSText.utf8Equal($0, uri) } ?? false } },
                           known: known, unliked: unliked)
    }

    /// The same, `liked` saying whether one of your like records names the
    /// entry: a card asks for many entries over the same likes.
    internal static func likeCountWithLocal(likeCount: Int?, likedByMe: Bool?, uri: String?, liked mine: (String) -> Bool,
                                            known: Bool, unliked: Set<String>?) -> LikeCount {
        let theirs = likedByMe == true
        var liked = false
        if let uri, !uri.isEmpty { liked = mine(uri) || !known && theirs && unliked?.contains(uri) != true }
        return LikeCount(liked: liked, count: max(0, (likeCount ?? 0) + (liked ? 1 : 0) - (theirs ? 1 : 0)))
    }
}
