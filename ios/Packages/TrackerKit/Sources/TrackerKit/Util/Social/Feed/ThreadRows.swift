// The replies under a check-in, in words (docs/ios/port/
// 13-screens-social-you.md §2.7; `src/screens/friends/FeedThread.jsx`): who
// each is from, what its More menu offers, and what the thread says while it is
// read, when it isn't, and once you have answered. `ThreadModel` reads it.

import Foundation

public enum ThreadRows {
    public struct Row: Sendable, Hashable, Identifiable {
        public var id: String
        /// nil for one with no author named.
        public var did: String?
        public var name: String
        public var text: String
        /// Whom its menu is about; nil on your own, with nobody signed in, and
        /// for one nobody signed.
        public var person: PersonRef?
        /// What Report sends.
        public var report: ReportTarget?

        /// "More: Sam Lee’s reply".
        public var menuLabel: String { "More: \(Moderation.personWords(person))’s reply" }
    }

    public static let reportLabel = "Report this reply"

    /// `replyRows` and `replyMenu`.
    ///
    /// - Parameters:
    ///   - me: your DID and the name your replies carry (`myName`).
    ///   - profile: what Bluesky knows of an account; nil for nothing.
    public static func rows(_ comments: [ThreadComment], me: (did: String?, name: String), profile: (String) -> BskyProfile?) -> [Row] {
        comments.enumerated().map { at, comment in
            let known = comment.did.isEmpty ? nil : profile(comment.did)
            let viewer = me.did ?? ""
            let isMine = !comment.did.isEmpty && comment.did == viewer
            let handle = present(known?.handle) ?? present(comment.handle)
            let name = isMine ? present(me.name) ?? you : present(known?.displayName) ?? handle.map { "@\($0)" } ?? someone
            let id = present(comment.uri) ?? "\(present(comment.did) ?? "me")-\(present(comment.createdAt) ?? String(at))"
            var row = Row(id: id, did: present(comment.did), name: name, text: comment.text ?? "")
            guard !viewer.isEmpty, !comment.did.isEmpty, !isMine else { return row }
            let named = !name.hasPrefix("@") && name != someone ? name : nil
            row.person = PersonRef(did: comment.did, handle: handle, name: named)
            row.report = ReportTarget(type: ReportType.comment.rawValue, did: comment.did, uri: comment.uri,
                                      collection: TrackerCollection.comment.nsid, handle: handle, name: named, label: comment.text)
            return row
        }
    }

    private static let you = "You", someone = "Someone"

    /// The name your own replies carry.
    public static func myName(_ session: ProfileSessionLite?) -> String {
        present(session?.displayName) ?? present(session?.handle).map { "@\($0)" } ?? you
    }

    // MARK: What the thread shows

    public struct View: Sendable, Hashable {
        public enum Reading: Sendable, Hashable { case loading, failed }

        /// Over the replies, while they are read or when they weren't.
        public var reading: Reading?
        public var rows: [Row]
        /// The note under the field; nil draws no field.
        public var fieldNote: String?
        /// Under the replies with no field: who may answer, or that nobody has.
        public var line: String?

        /// Nothing to draw, so the card draws no rule over it.
        public var isEmpty: Bool { reading == nil && rows.isEmpty && fieldNote == nil && line == nil }
    }

    /// - Parameters:
    ///   - isRecord: the entry can be answered: not the running clock, nor one
    ///     in a space, whose thread is never read.
    ///   - live: the AppView has answered this session. Until it has, an empty
    ///     answer proves nothing.
    ///   - privacy: `FriendCard.privacy`.
    public static func view(comments: [ThreadComment], me: (did: String?, name: String), profile: (String) -> BskyProfile?, isRecord: Bool,
                            allowed: Bool, reason: String, loaded: Bool, failed: Bool, online: Bool, live: Bool, signedOut: Bool,
                            privacy: String?) -> View {
        var view = View(reading: !isRecord ? nil : !loaded ? .loading : failed ? .failed : nil, rows: rows(comments, me: me, profile: profile))
        if signedOut {
            if view.reading == nil, view.rows.isEmpty, loaded, !failed, live { view.line = none }
        } else if allowed {
            view.fieldNote = note(privacy: privacy, online: online)
        } else {
            view.line = present(reason)
        }
        return view
    }

    public static let loading = "Loading the replies"
    public static let failed = "Couldn’t load the replies."
    public static let offline = "The replies load when you’re back online."
    /// To a visitor, once the AppView has shown it answers.
    public static let none = "No replies yet."

    /// Under the field: `privacy` on your own entry kept off your profile.
    public static func note(privacy: String? = nil, online: Bool) -> String {
        let base = present(privacy) ?? DesignStrings.repliesArePublic
        return online ? base : "\(base) Yours goes when you’re back online."
    }

    /// Said once a reply is posted.
    public static func sent(online: Bool) -> String {
        online ? "Reply sent." : "Reply saved. It goes when you’re back online."
    }

    private static func present(_ s: String?) -> String? { s?.isEmpty == false ? s : nil }
}
