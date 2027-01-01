// A challenge's board, pure (docs/ios/port/13-screens-social-you.md §7.3, §20;
// `src/hooks/useChallengeBoard.js`, `useChallengeStandings.js`,
// `useChallengePeople.js`, `useChallengeDiscovery.js`,
// `useSpaceLeaderboard.js`, `useGroups.js`): what each reading holds, whether
// it reads at all, and how a board is put together. The reads themselves are
// the store's social models'.
//
// WHOSE FIGURES. Your own row is this device's word wherever it has one: on a
// public board your figure replaces the AppView's, and in a group your place
// comes from the store once it has loaded, so a join, a leave or a log shows at
// once. Everyone else's is what was read.
//
// AN EMPTY BOARD PROVES NOTHING. A configured AppView answers with empty tables
// until its consumer runs, so `answered` counts only once something this
// session has come back with rows (`AppViewTrust`, `marksLive` here).

import Foundation

/// A challenge's board as its screens draw it.
public struct ChallengeBoard: Sendable, Hashable {
    /// `own`: no board, so your own figure stands (the web's `none`).
    public enum Kind: String, Sendable { case group, `public`, own }

    public var kind: Kind
    /// Ranked by the challenge's rule, you marked.
    public var ranked: [RankedRow]
    public var loading: Bool
    /// A member's host didn't answer, so the board may be short of someone.
    public var partial: Bool
    /// The read didn't come back.
    public var failed: Bool
    /// What a public board counts; nil when nothing public measures it.
    public var measure: Groups.BoardMeasure?
    /// Your own progress.
    public var status: GoalStatus?
    /// The AppView answered this read.
    public var answered: Bool

    public init(kind: Kind, ranked: [RankedRow] = [], loading: Bool = false, partial: Bool = false, failed: Bool = false,
                measure: Groups.BoardMeasure? = nil, status: GoalStatus? = nil, answered: Bool = false) {
        self.kind = kind
        self.ranked = ranked
        self.loading = loading
        self.partial = partial
        self.failed = failed
        self.measure = measure
        self.status = status
        self.answered = answered
    }

    /// Has anyone's standing come back? Until it has, a board without you on it
    /// says nothing.
    var isHeard: Bool { answered || !ranked.isEmpty }

    /// Your row, when the board has it.
    public var you: RankedRow? { ranked.first(where: \.you) }

    /// A private group's board.
    public static func group(_ reading: GroupBoard.Reading, ranked: [RankedRow], status: GoalStatus?) -> ChallengeBoard {
        ChallengeBoard(kind: .group, ranked: ranked, loading: reading.loading, partial: reading.partial,
                       failed: reading.failed, status: status)
    }

    /// A public challenge's board: everyone the AppView has, your own row fresh
    /// from this device (added when the view hasn't caught up with your
    /// joining, never where only the invited count and you aren't one). With
    /// nobody on it there is no board, and your own figure stands.
    ///
    /// `entries` are the tracker's you count it with, nil with no tracker.
    public static func open(_ v: ChallengeValue?, _ reading: ChallengeStandings.Reading, measure: Groups.BoardMeasure?,
                            blocked: Set<String> = [], myDid: String?, joined: Bool, counted: Bool, status: GoalStatus?,
                            entries: [EntryRef]?, now: Date, cal: JSCalendar) -> ChallengeBoard {
        let me = myDid.flatMap { $0.isEmpty ? nil : $0 }
        let mine = joined ? Groups.boardSelfValue(v, status: status, entries: entries, now: now, cal: cal) : nil
        let people = reading.rows.filter { !blocked.contains($0.did) }
        var ranked: [RankedRow] = []
        if !people.isEmpty {
            var rows = people.map { r in
                RankedRow(id: r.did, did: r.did, name: r.name, current: r.did == me ? mine ?? r.current : r.current,
                          you: r.did == me)
            }
            if joined, counted, let me, let mine, !rows.contains(where: \.you) {
                rows.append(RankedRow(id: me, did: me, name: "You", current: mine, you: true))
            }
            // The people left out stand among the ones read, so before anyone past them.
            let hidden = reading.rows.count - people.count
            ranked = Groups.rankPage(rows, v, of: reading.of - hidden, place: reading.place.map { $0 - hidden })
        }
        if ranked.isEmpty {
            return ChallengeBoard(kind: .own, loading: reading.loading, failed: reading.failed, measure: measure,
                                  status: status, answered: reading.answered)
        }
        return ChallengeBoard(kind: .public, ranked: ranked, measure: measure, status: status, answered: true)
    }
}

// MARK: Everyone's standings (public)

/// A public challenge's standings, from the AppView's leaderboard.
public enum ChallengeStandings {
    /// Someone on the board.
    public struct Person: Sendable, Hashable, Identifiable {
        public var did: String
        public var handle: String
        public var name: String
        /// A real number: a measured challenge's in its base unit, converted
        /// only where it prints (`Groups.fmtFor`).
        public var current: Double?
        public var id: String { did }

        public init(did: String, handle: String, name: String, current: Double?) {
            self.did = did
            self.handle = handle
            self.name = name
            self.current = current
        }
    }

    /// What a read has said so far.
    public struct Reading: Sendable, Hashable {
        public private(set) var rows: [Person] = []
        /// How many the board ranks, which a long one reads only the top of.
        public private(set) var of = 0
        /// Where you stand, past the ones read; nil otherwise.
        public private(set) var place: Int?
        public private(set) var loading = false
        public private(set) var answered = false
        /// It is set up, and the read didn't come back.
        public private(set) var failed = false

        /// Nothing is read: it isn't on.
        public init() {}

        /// A read starts; what the last one said stays until it lands.
        public mutating func begin() { loading = true }

        /// It came back: everyone, or nobody, or an error.
        public mutating func land(_ rows: [Person], of: Int = 0, place: Int? = nil, answered: Bool, failed: Bool) {
            self = Reading()
            self.rows = rows
            self.of = of
            self.place = place
            self.answered = answered
            self.failed = failed
        }

        /// Rows prove the AppView is up (`AppViewTrust.markLive`).
        public var marksLive: Bool { !rows.isEmpty }

        /// Back online after a read that failed: read it again.
        public func readsAgain(online: Bool) -> Bool { online && failed }
    }

    /// What the board would count, and so whether to read it: nil when it isn't
    /// on, there is no AppView, the challenge is in a space (never indexed), or
    /// the view measures something this app doesn't score you by.
    public static func reads(_ challenge: ChallengeRef?, enabled: Bool = true, configured: Bool) -> Groups.BoardMeasure? {
        guard enabled, configured, let challenge, !challenge.uri.isEmpty, !SpaceURI.isSpace(challenge.uri) else { return nil }
        return Groups.boardMeasure(challenge.challenge)
    }

    /// One leaderboard row as a figure, by the board's measure: the days logged,
    /// or the window's total read from its scaled whole number.
    public static func standingValue(_ row: StandingRow?, _ v: ChallengeValue?) -> Double? {
        guard let row else { return nil }
        if Groups.boardMeasure(v) == .days { return Double(row.daysLogged) }
        let total = row.total ?? 0
        guard Units.isString(v?.raw["substrate"], "number") else { return total }
        return fromStored(total, scale: Figures.recordScale(FigureHolder(uri: nil, value: v?.raw["template"]?.objectValue ?? [:])))
    }

    /// The people behind the rows, named by Bluesky, else by the handle the
    /// view kept.
    public static func people(_ rows: [StandingRow], profiles: OrderedProfiles, _ v: ChallengeValue?) -> [Person] {
        rows.map { row in
            let profile = profiles[row.participantDid]
            let handle = nonEmpty(profile?.handle) ?? nonEmpty(row.participantHandle) ?? ""
            return Person(did: row.participantDid, handle: handle,
                          name: nonEmpty(profile?.displayName) ?? nonEmpty(handle) ?? "Someone",
                          current: standingValue(row, v))
        }
    }
}

// MARK: How many are in it

/// How many people are in a public challenge, before anyone has logged for it.
public enum ChallengePeople {
    /// The last answer, and whose it is: one for another challenge says nothing.
    public struct Reading: Sendable, Hashable {
        public private(set) var uri: String?
        private var held = Count()

        public struct Count: Sendable, Hashable {
            /// nil until the AppView answered.
            public var count: Int?
            /// A 0 means nobody only once the AppView is proven live.
            public var answered = false
            public var failed = false

            public init(count: Int? = nil, answered: Bool = false, failed: Bool = false) {
                self.count = count
                self.answered = answered
                self.failed = failed
            }
        }

        public init() {}

        public mutating func land(_ uri: String, count: Int?, answered: Bool, failed: Bool) {
            self.uri = uri
            held = Count(count: count, answered: answered, failed: failed)
        }

        /// What is known of this challenge.
        public func of(_ uri: String?, on: Bool) -> Count { on && uri != nil && self.uri == uri ? held : Count() }
    }

    /// Whether to ask at all.
    public static func reads(_ challenge: ChallengeRef?, enabled: Bool = true, configured: Bool) -> Bool {
        guard let challenge, !challenge.uri.isEmpty else { return false }
        return enabled && configured && !SpaceURI.isSpace(challenge.uri)
    }

    /// Someone in it proves the AppView is up.
    public static func marksLive(_ count: Int?) -> Bool { (count ?? 0) > 0 }
}

// MARK: Public challenges you could join

public enum ChallengeDiscovery {
    /// How many a list asks for.
    public static let limit = 6

    /// What was asked: a change of any of it reads again.
    public struct Ask: Sendable, Hashable {
        /// Yours and the ones you're in, in order, each once.
        public var exclude: [String]
        /// Accounts blocked either way.
        public var blocked: [String]
        public var viewerDid: String?
        public var limit: Int

        public init(exclude: [String?] = [], blocked: Set<String> = [], viewerDid: String? = nil, limit: Int = ChallengeDiscovery.limit) {
            self.exclude = Set(exclude.compactMap(nonEmpty)).sorted(by: Analytics.precedes)
            self.blocked = blocked.sorted(by: Analytics.precedes)
            self.viewerDid = viewerDid
            self.limit = limit
        }
    }

    public struct Reading: Sendable, Equatable {
        public private(set) var items: [OpenChallenge] = []
        public private(set) var loading: Bool
        public private(set) var answered = false
        public private(set) var failed = false

        /// `on`: the first read is on its way. A later one keeps what is shown.
        public init(on: Bool) { loading = on }

        public mutating func land(_ items: [OpenChallenge], answered: Bool, failed: Bool) {
            self.items = items
            loading = false
            self.answered = answered
            self.failed = failed
        }
    }

    /// `enabled` false while your own list isn't known: `exclude` would leave
    /// yours in.
    public static func reads(enabled: Bool, configured: Bool) -> Bool { enabled && configured }
}

// MARK: A private group's board

/// A group challenge's board, put together from its members' repos: nothing in
/// a space reaches the AppView, so this one works today.
public enum GroupBoard {
    /// How long the outbox stays drained before the field is read again, so a
    /// write still being queued (joining, logging) is up first.
    public static let settle = Duration.milliseconds(700)

    /// Your place in it as this device has it.
    public struct Mine: Sendable, Hashable {
        public var did: String
        public var participation: ParticipantRef
        public var tracker: TrackerRef?
        public var entries: [EntryRef]

        public init(did: String, participation: ParticipantRef, tracker: TrackerRef?, entries: [EntryRef]) {
            self.did = did
            self.participation = participation
            self.tracker = tracker
            self.entries = entries
        }
    }

    /// Whose word your own place is.
    public enum Place: Sendable, Hashable {
        /// The store hasn't loaded (or nobody is signed in): the field's.
        case field
        /// This device's, and you aren't in it.
        case out(did: String)
        case `in`(Mine)

        /// `''` while the store hasn't loaded, `out`, or your place and its
        /// latest entry: a change asks for the field again.
        public var signature: String {
            switch self {
            case .field: return ""
            case .out: return "out"
            case .in(let mine):
                var last = ""
                for entry in mine.entries {
                    let stamp = Analytics.truthyString(entry.value["updatedAt"]) ?? Analytics.truthyString(entry.value["createdAt"]) ?? ""
                    if Analytics.precedes(last, stamp) { last = stamp }
                }
                let tracker = Analytics.truthyString(mine.participation.value["tracker"]) ?? ""
                return "\(mine.participation.uri) \(tracker) \(mine.entries.count) \(last)"
            }
        }
    }

    public struct Reading: Sendable, Hashable {
        public private(set) var field: SpaceChallengeField?
        public private(set) var loading = false
        public private(set) var partial = false
        public private(set) var failed = false
        /// The signature the last read was asked with.
        public private(set) var readWith: String?

        public init() {}

        /// A read starts, with your place as it is now. The last field stays.
        public mutating func begin(_ place: Place) {
            readWith = place.signature
            loading = true
            failed = false
        }

        public mutating func land(_ field: SpaceChallengeField) {
            self.field = field
            loading = false
            partial = field.partial
            failed = false
        }

        /// It didn't come back: what was read before stays, and says so.
        public mutating func fail() {
            loading = false
            failed = true
        }

        /// Whether something of yours changed since the field was read, so it
        /// is read again once your writes are up and have stayed up for
        /// `settle`. A field read before the store had loaded was read with
        /// nothing of yours: the store's arrival is no change.
        public mutating func wantsAgain(_ place: Place, online: Bool, pending: Int, syncing: Bool) -> Bool {
            let now = place.signature
            guard !now.isEmpty, let readWith, readWith != now else { return false }
            if readWith.isEmpty {
                self.readWith = now
                return false
            }
            return online && pending <= 0 && !syncing
        }
    }

    /// Everyone in it, scored by the engine that scores your own trackers and
    /// ranked by the challenge's rule, you marked.
    public static func ranked(_ field: SpaceChallengeField?, _ challenge: ChallengeRef, place: Place, myDid: String?, now: Date,
                              engine: GoalEngine) -> [RankedRow] {
        guard let field else { return [] }
        let v = challenge.challenge
        let mineLocally: String? = switch place {
        case .field: nil
        case .out(let did): did
        case .in(let mine): mine.did
        }
        var trackers: [String: SpaceReadRecord] = [:]
        for tracker in field.trackers { trackers[tracker.uri] = tracker }

        struct Scored { var did, name, tracker: String?; var status: GoalStatus? }
        var rows: [Scored] = field.participants.compactMap { p in
            let value = p.value?.objectValue
            guard Units.isString(value?["challenge"], challenge.uri), p.did != mineLocally else { return nil }
            let uri = Analytics.truthyString(value?["tracker"])
            let status = uri.flatMap { trackers[$0] }.flatMap { tracker in
                Challenge.progress(v, tracker: record(tracker), entries: (field.entriesByTracker[tracker.uri] ?? []).map(record),
                                   now: now, engine: engine)
            }
            return Scored(did: p.did, name: Analytics.truthyString(value?["displayName"]), tracker: uri, status: status)
        }
        if case .in(let mine) = place {
            let status = Challenge.progress(v, tracker: mine.tracker, entries: mine.entries, now: now, engine: engine)
            rows.append(Scored(did: mine.did, name: Analytics.truthyString(mine.participation.value["displayName"]),
                               tracker: Analytics.truthyString(mine.participation.value["tracker"]), status: status))
        }
        let ordered = Challenge.rankParticipants(rows, progress: { $0.status?.progress })
        return Groups.rankRows(ordered.map { r in
            RankedRow(id: r.did ?? "", did: r.did, name: r.name, current: r.status?.current, progress: r.status?.progress,
                      you: r.did == myDid && myDid?.isEmpty == false, statusCurrent: r.status?.current, trackerUri: r.tracker)
        }, v)
    }

    private static func record(_ r: SpaceReadRecord) -> RepoRecord {
        RepoRecord(uri: r.uri, rkey: r.rkey, cid: r.cid, collection: r.collection, value: r.value?.objectValue ?? [:])
    }
}

private func nonEmpty(_ s: String?) -> String? { s.flatMap { $0.isEmpty ? nil : $0 } }
