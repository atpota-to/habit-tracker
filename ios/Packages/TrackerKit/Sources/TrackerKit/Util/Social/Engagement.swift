// utils/engagement.js (06 §2.10, §3.9): who may like and reply to a tracker
// and its entries, and a like count with your own fresh tap folded in.
//
// A tracker carries its mode in its own `engagement` field, because other
// people's apps cannot read the owner's preferences: a viewer applies the
// tracker's field, and a tracker without one is open to everyone. The
// account default is what a new tracker is stamped with; it never reaches a
// viewer by itself (docs/MODERATION.md §2).
//
// Advisory, like `visibility`: the app hides the like and reply a viewer may
// not use, and the AppView applies the same rule at its read surfaces. It is
// not access control: every PDS record is world-readable on the firehose.
//
// The JS compares strings by code unit (`includes`, `===`, `Set#has`), so
// every comparison here is on bytes: Swift's `==` and `Set` call canonically
// equivalent spellings one string.

/// A like count with your own fresh tap folded in (likeCountWithLocal):
/// whether you like it, and how many do.
public struct LikeCount: Sendable, Hashable {
    public var liked: Bool
    public var count: Int

    public init(liked: Bool, count: Int) {
        self.liked = liked
        self.count = count
    }
}

public extension Engagement {
    /// DEFAULT_ENGAGEMENT: a tracker with no mode is open to everyone.
    static let `default`: Engagement = .everyone

    /// ENGAGEMENT_OPTIONS: the picker's five, permissive to restrictive. A
    /// gate applies from the moment it is set, so no line promises that
    /// likes and replies already given go.
    static let options: [(value: Engagement, label: String, help: String)] = [
        (.everyone, "Everyone", "Anyone can like or reply."),
        (.followers, "Followers", "Only accounts that follow you."),
        (.following, "People you follow", "Only accounts you follow."),
        (.mutuals, "Mutuals", "Only people you follow who follow you back."),
        (.nobody, "No one", "No new likes or replies. Ones already given stay."),
    ]

    /// engagementLabel of a known mode.
    var label: String {
        Self.options.first { $0.value == self }?.label ?? "Everyone"
    }

    /// engagementLabel: the mode's label, and Everyone's for anything that
    /// names no mode.
    static func label(_ raw: String?) -> String {
        (normalized(raw) ?? .everyone).label
    }

    /// `norm`: the mode `raw` spells exactly, or nil.
    static func normalized(_ raw: String?) -> Engagement? {
        guard let raw else { return nil }
        return allCases.first { JSText.utf8Equal($0.rawValue, raw) }
    }

    /// effectiveEngagement: the gate every viewer applies, the tracker's own
    /// mode or everyone. Pass `value.engagement ?? item.engagement` (a
    /// store record or a feed item), as the JS reads it: an empty or unknown
    /// mode is everyone, and does not fall through to the item's.
    static func effective(raw: String?) -> Engagement {
        normalized(raw) ?? .default
    }

    /// engagementToSave: what a tracker's settings stamp for a choice, the
    /// mode itself (an unknown or empty choice is everyone, as viewers read
    /// it), never "inherit".
    static func toSave(_ raw: String?) -> Engagement {
        normalized(raw) ?? .default
    }

    /// engagementOptions: the five as a picker's options, the account's
    /// default marked ("Followers · your default"; an unknown default is
    /// everyone).
    static func pickerOptions(default raw: String?) -> [(value: Engagement, label: String)] {
        let mine = normalized(raw) ?? .default
        return options.map { option in
            (option.value, option.value == mine ? "\(option.label) · your default" : option.label)
        }
    }

    /// canEngage: may `viewerDid` like or reply to a tracker `ownerDid`
    /// owns, under `raw`?
    ///
    /// Signed out (no viewer, or an empty one) nobody can, whatever the mode
    /// and the edges: a like or a reply is a record in your own repo. The
    /// owner always can. Following and mutuals need the owner's follow of the
    /// viewer, which only the AppView knows: nil (unknown) denies, so the gate
    /// fails safe. An unknown or missing mode is everyone.
    static func canEngage(ownerDid: String?, viewerDid: String?, mode raw: String?, rel: Relationship? = nil) -> Bool {
        let mode = normalized(raw) ?? .default
        guard let viewerDid, !viewerDid.isEmpty else { return false }
        if let ownerDid, !ownerDid.isEmpty, JSText.utf8Equal(viewerDid, ownerDid) { return true }
        let viewerFollowsOwner = rel?.viewerFollowsOwner == true
        let ownerFollowsViewer = rel?.ownerFollowsViewer == true
        switch mode {
        case .everyone: return true
        case .nobody: return false
        case .followers: return viewerFollowsOwner
        case .following: return ownerFollowsViewer
        case .mutuals: return viewerFollowsOwner && ownerFollowsViewer
        }
    }

    /// needsOwnerEdge: whether deciding the gate needs the owner's follow of
    /// the viewer (the AppView's), so the relationship must be fetched first.
    /// On the mode as written: an unknown one needs nothing.
    static func needsOwnerEdge(_ raw: String?) -> Bool {
        raw.map { JSText.utf8Equal($0, "following") || JSText.utf8Equal($0, "mutuals") } ?? false
    }

    /// needsViewerEdge: whether deciding the gate needs your follow of the
    /// owner, which only the store's own follows hold (so it can be unknown
    /// after a failed first load). On the mode as written.
    static func needsViewerEdge(_ raw: String?) -> Bool {
        raw.map { JSText.utf8Equal($0, "followers") || JSText.utf8Equal($0, "mutuals") } ?? false
    }

    /// FOLLOWS_UNKNOWN: the line under a card or a thread whose gate waits for
    /// your follows. Entries for `.failed` and `.offline` only: a load still
    /// on its way says nothing (`[own] ?? ""` reads the JS `[own] || ''`).
    static let followsUnknown: [OwnRecordsState: String] = [
        .failed: "Likes and replies wait for who you follow, which couldn’t be loaded.",
        .offline: "Likes and replies wait for who you follow, which loads when you’re back online.",
    ]

    /// FOLLOW_WAITS: Follow's toast while your follows are unknown, and the
    /// profile's Follow button (13). `.failed` and `.offline` only.
    static let followWaits: [OwnRecordsState: String] = [
        .failed: "Who you follow couldn’t be loaded.",
        .offline: "Who you follow loads when you’re back online.",
    ]

    /// engagementBlockedReason: the short note where a gate is shut, or `""`
    /// for everyone and anything unknown.
    static func blockedReason(_ raw: String?) -> String {
        switch normalized(raw) {
        case .followers?: "Only followers can respond here."
        case .following?: "Only people the owner follows can respond here."
        case .mutuals?: "Only mutuals can respond here."
        case .nobody?: "Responses are turned off here."
        case .everyone?, nil: ""
        }
    }

    /// likeCountWithLocal: an item's like count with your own fresh tap
    /// folded in before the AppView has indexed it, so a like or an unlike
    /// shows at once and never counts twice.
    ///
    /// `likeCount` and `likedByMe` are the AppView's (a feed item, or
    /// `loadEngagement`'s answer); `uri` is the subject (the JS defaults it
    /// to the item's own). `liked` is whether your local likes hold one for
    /// `uri`. With `known` false (the store has not read your likes this
    /// session: a failed first load holds none) the AppView's `likedByMe`
    /// counts as yours, rather than a missing local like reading as an
    /// unlike, unless `unliked` (what you took back this session) holds
    /// `uri`. With `known` true, `unliked` is not read.
    static func likeCountWithLocal(likeCount: Int?, likedByMe: Bool?, uri: String?, likes: [LikeRef],
                                   known: Bool = true, unliked: Set<String>? = nil) -> LikeCount {
        let byMe = likedByMe == true
        let tookBack = uri.map { subject in unliked?.contains { JSText.utf8Equal($0, subject) } ?? false } ?? false
        let theirs = !known && byMe && !tookBack
        var liked = false
        if let uri, !uri.isEmpty {
            liked = theirs || likes.contains { like in
                guard let subject = like.value["subject"]?.stringValue else { return false }
                return JSText.utf8Equal(subject, uri)
            }
        }
        let delta = (liked ? 1 : 0) - (byMe ? 1 : 0)
        // Number(likeCount) || 0, then at least 0. The sum is held to what an
        // Int holds at its two ends.
        let (sum, overflow) = (likeCount ?? 0).addingReportingOverflow(delta)
        return LikeCount(liked: liked, count: overflow ? (delta > 0 ? .max : 0) : max(0, sum))
    }
}
