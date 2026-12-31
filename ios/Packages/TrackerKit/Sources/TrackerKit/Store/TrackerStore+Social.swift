// What you say to and about other people (docs/ios/port/02-store.md §1.12,
// §2.17, §3.4; `src/state/trackerStore.js#postComment`, `#followUser`,
// `#likeSubject`, `#blockUser` and their neighbours, `#setDefaultEngagement`
// and the two beside it): replies, follows, likes and blocks, each a public
// record of your own that names its subject, and what your new trackers and
// your profile start from.
//
// You follow, like or block a subject once: the record's key is worked out from
// yours and theirs, so doing it again writes the same one, and undoing it finds
// it even when this device never read it.

import Foundation

// MARK: - Replies

public extension TrackerStore {
    /// `postComment`: a reply on an entry, a tracker or a challenge. The store
    /// keeps none: whose page it is on reads them back.
    ///
    /// A reply to something in a group's space is written there; the personal
    /// space takes none, and a public reply would publish what it names.
    ///
    /// - Returns: nil with no account, or where it can't go (said).
    @discardableResult
    func postComment(subjectUri: String, subjectDid: String?, subjectCollection: String?, text: String,
                     visibility: String = "public") -> RepoRecord? {
        guard !noAccount else { return nil }
        let collection = TrackerCollection.comment
        let space = SpaceURI.spaceOf(subjectUri)
        if let space, !spaceAcceptsCollection(SpaceURI.parse(space)?.type, collection.nsid) {
            toasts.push(LeakRefusal.comment.message, .error)
            return nil
        }
        let rkey = ids.tid()
        var value: JSONObject = [
            "$type": .string(collection.nsid),
            "subject": .string(subjectUri),
            "text": .string(JSText.trim(text)),
            "visibility": .string(space == nil ? visibility : TrackerVisibility.unlisted.rawValue),
            "createdAt": .string(nowIso),
        ]
        value.name(subjectDid: subjectDid, subjectCollection)
        enqueuePut(collection, rkey, value, space: space)
        return record(collection, rkey, value, space: space)
    }
}

// MARK: - Follows, likes, blocks

public extension TrackerStore {
    /// Follows someone. Not yourself, and not someone you blocked: that has to
    /// go first.
    func followUser(_ subject: String) {
        guard let did, !subject.isEmpty, subject != did, !isFollowing(subject), !isBlocked(subject) else { return }
        // Followed on Bluesky and unfollowed here before: taking that back is all it needs.
        if saveException(.follow, subject, undo: false), isFollowing(subject) { return }
        follows = [put(.follow, followRkey(myDid: did, subjectDid: subject), about: subject)] + follows.without(about: subject)
        persist()
        enqueuePut(.follow, follows[0].rkey, follows[0].value)
    }

    /// Someone you follow on Bluesky, too, stops being followed here alone:
    /// `blueskyHas` says so before it goes, for the words.
    func unfollowUser(_ subject: String) {
        guard let did else { return }
        let excepted = saveException(.follow, subject, undo: true)
        guard !excepted || follows.names(subject) else { return }
        let rkey = follows.rkey(about: subject) ?? followRkey(myDid: did, subjectDid: subject)
        follows = follows.without(about: subject)
        persist()
        enqueueDelete(.follow, rkey)
    }

    /// Likes an entry, a tracker or a challenge. Nothing in a space takes a
    /// like: the record is public, and would publish what it names.
    @discardableResult
    func likeSubject(subjectUri: String, subjectDid: String? = nil, subjectCollection: String? = nil) -> LikeResult {
        guard let did, !subjectUri.isEmpty else { return LikeResult(ok: false) }
        if SpaceURI.isSpace(subjectUri) {
            toasts.push(LeakRefusal.like.message, .error)
            return LikeResult(ok: false, reason: "space")
        }
        if isLiked(subjectUri) { return LikeResult(ok: true) }
        haptic(.light)
        var like = put(.like, likeRkey(myDid: did, subjectUri: subjectUri), about: subjectUri)
        like.value.name(subjectDid: subjectDid, subjectCollection)
        likes = [like] + likes.without(about: subjectUri)
        persist()
        enqueuePut(.like, like.rkey, like.value)
        return LikeResult(ok: true)
    }

    func unlikeSubject(_ subjectUri: String) {
        guard let did else { return }
        let rkey = likes.rkey(about: subjectUri) ?? likeRkey(myDid: did, subjectUri: subjectUri)
        likes = likes.without(about: subjectUri)
        persist()
        enqueueDelete(.like, rkey)
    }

    /// Blocks someone, and stops following them. The record is public, as a
    /// follow is; the app then hides each of you from the other.
    func blockUser(_ subject: String) {
        guard let did, !subject.isEmpty, subject != did, !isBlocked(subject) else { return }
        // Asked before the block: once it counts, nobody blocked reads as followed.
        let wasFollowing = isFollowing(subject)
        if saveException(.block, subject, undo: false), isBlocked(subject) {
            if wasFollowing { unfollowUser(subject) }
            return
        }
        blocks = [put(.block, blockRkey(myDid: did, subjectDid: subject), about: subject)] + blocks.without(about: subject)
        persist()
        enqueuePut(.block, blocks[0].rkey, blocks[0].value)
        if wasFollowing { unfollowUser(subject) }
    }

    func unblockUser(_ subject: String) {
        guard let did else { return }
        let excepted = saveException(.block, subject, undo: true)
        guard !excepted || blocks.names(subject) else { return }
        let rkey = blocks.rkey(about: subject) ?? blockRkey(myDid: did, subjectDid: subject)
        blocks = blocks.without(about: subject)
        persist()
        enqueueDelete(.block, rkey)
    }

    /// Your record naming `subject`, made now.
    private func put(_ collection: TrackerCollection, _ rkey: String, about subject: String) -> RepoRecord {
        record(collection, rkey, ["$type": .string(collection.nsid), "subject": .string(subject), "createdAt": .string(nowIso)])
    }
}

private extension JSONObject {
    /// Whose the subject is and what it is, where the caller knows: who reads
    /// the record then needn't look it up.
    mutating func name(subjectDid: String?, _ collection: String?) {
        if let subjectDid, !subjectDid.isEmpty { self["subjectDid"] = .string(subjectDid) }
        if let collection, !collection.isEmpty { self["subjectCollection"] = .string(collection) }
    }
}

private extension [RepoRecord] {
    func without(about subject: String) -> [RepoRecord] {
        filter { $0.value["subject"] != .string(subject) }
    }

    func names(_ subject: String) -> Bool { contains { $0.value["subject"] == .string(subject) } }

    /// The record's own key, which another client may have chosen.
    func rkey(about subject: String) -> String? {
        first { $0.value["subject"] == .string(subject) }.flatMap { $0.rkey.isEmpty ? nil : $0.rkey }
    }
}

// MARK: - What yours start from

public extension TrackerStore {
    /// Who may like and reply on a new tracker of yours: written on each as it
    /// is made, since nobody else reads your preferences. The ones you have
    /// change through `setTrackerEngagement` and `applyEngagementToAll`.
    func setDefaultEngagement(_ mode: String?) async {
        await savePreferences(["defaultEngagement": .set(.string(mode.flatMap { $0.isEmpty ? nil : $0 } ?? "everyone"))])
    }

    /// Who sees a new tracker, or a copy, that doesn't say (D-6, D-20).
    func setDefaultVisibility(_ visibility: String) async {
        let visibility: TrackerVisibility = visibility == "public" ? .public : .unlisted
        await savePreferences(["defaultVisibility": .set(.string(visibility.rawValue))])
    }

    /// Whether your profile shows your streak (D-10, D-16): on the public
    /// record, for every client to go by.
    func setShowStreak(_ on: Bool) async {
        await savePreferences(["showStreak": .set(.bool(on))])
    }
}
