// What the app lets you use without supporting it (D-43; `src/utils/limits.js`,
// which this is held to by `Fixtures/limits.json`): so many active trackers, so
// many custom boards. The store, the screens, Siri, the widgets and Apple
// Health all go by these rules.
//
// The numbers are the server's (`backend/lib/limits.js`), kept on this device
// with when support ended (`SupportReading`). Nothing known of them limits
// nothing, and neither does support that counts now, or that ended less than
// `graceDays` ago.
//
// Past a limit, what is over it is read only: it stays, with its history and
// its figures, and can be exported, archived and deleted, but takes no log, and
// a connected one stops counting. The oldest stay in use. The store marks each
// one (`RepoRecord.overLimit`) as its state changes, so a screen asks
// `isReadOnly` and never counts for itself.

import Foundation

/// The server's limits: each a count, or nil for no limit.
public struct FreeLimits: Sendable, Hashable {
    public var trackers: Int?
    public var boards: Int?

    /// `cleanLimits`: nil when neither can be used. No trackers at all is never
    /// a limit; no custom boards is one.
    public init?(trackers: Int?, boards: Int?) {
        self.trackers = trackers.flatMap { $0 >= 1 ? $0 : nil }
        self.boards = boards.flatMap { $0 >= 0 ? $0 : nil }
        if self.trackers == nil, self.boards == nil { return nil }
    }

    public init?(json: JSONValue?) {
        let raw = json?.objectValue
        self.init(trackers: raw?["trackers"]?.intValue, boards: raw?["boards"]?.intValue)
    }

    var json: JSONValue {
        .object(["trackers": trackers.map { .int($0) } ?? .null, "boards": boards.map { .int($0) } ?? .null])
    }
}

/// What this device keeps of the server's answer about an account's support.
public struct SupportReading: Sendable, Hashable {
    /// What supporters have, without paying: an Anisota membership, given by an
    /// admin (web D-55), or earned by bringing friends (web D-73). Any other
    /// word, a provider someone pays among them, is nil.
    public enum Via: String, Sendable, Hashable { case anisota, grant, invites }

    public var limits: FreeLimits?
    /// Support counts now.
    public var active: Bool
    /// When support that is over ended, as the server says it.
    public var endedAt: String?
    /// How it came, for someone who doesn't pay.
    public var via: Via?

    public init(limits: FreeLimits?, active: Bool = false, endedAt: String? = nil, via: Via? = nil) {
        self.limits = limits
        self.active = active
        self.endedAt = endedAt.flatMap { Limits.instant($0) == nil ? nil : $0 }
        self.via = via
    }

    /// `cleanReading`: nil for one that can't be read.
    public init?(json: JSONValue?) {
        guard let raw = json?.objectValue else { return nil }
        self.init(
            limits: FreeLimits(json: raw["limits"]), active: raw["active"] == .bool(true), endedAt: raw["endedAt"]?.stringValue,
            via: raw["via"]?.stringValue.flatMap(Via.init(rawValue:)))
    }

    public var json: JSONValue {
        var out: [String: JSONValue] = ["limits": limits?.json ?? .null, "active": .bool(active), "endedAt": endedAt.map(JSONValue.string) ?? .null]
        if let via { out["via"] = .string(via.rawValue) }
        return .object(out)
    }

    /// When limits come back after support that ended.
    public var graceEnds: Date? {
        guard !active, let ended = Limits.instant(endedAt) else { return nil }
        return ended.addingTimeInterval(Double(Limits.graceDays) * 86400)
    }

    /// `limitsFor`: the limits in force at `now`, or nil for none.
    public func inForce(at now: Date) -> FreeLimits? {
        guard let limits, !active else { return nil }
        if let until = graceEnds, now < until { return nil }
        return limits
    }
}

/// What the limits in force leave: how many more trackers can be active and
/// custom boards made (nil for no limit), and how many trackers are past it.
public struct LimitsRoom: Sendable, Hashable {
    public var limits: FreeLimits?
    public var trackers: Int?
    public var boards: Int?
    public var past: Int

    public init(limits: FreeLimits? = nil, trackers: Int? = nil, boards: Int? = nil, past: Int = 0) {
        self.limits = limits
        self.trackers = trackers
        self.boards = boards
        self.past = past
    }

    /// There is a limit on active trackers, and it is reached.
    public var isFull: Bool { trackers == 0 }
    /// The same of custom boards.
    public var hasNoBoard: Bool { boards == 0 }
}

public extension RepoRecord {
    /// `isReadOnly(tracker)`: it takes nothing now, archived or past the limit.
    var isReadOnly: Bool { tracker.isArchived || overLimit != nil }
}

public enum Limits {
    /// `SUPPORT_GRACE_DAYS`.
    public static let graceDays = 30

    /// When the server says support ended: an instant with its offset, so the
    /// zone here has no part in it.
    static func instant(_ iso: String?) -> Date? { JSDate.parse(iso, cal: JSCalendar(timeZone: .gmt)) }

    // MARK: Which count, and which are past it

    /// Oldest first; one with no date last, and the same date by address, so
    /// every device agrees.
    private static func oldestFirst(_ list: [RepoRecord], _ cal: JSCalendar) -> [RepoRecord] {
        list.map { (record: $0, made: JSDate.parse($0.value["createdAt"]?.stringValue, cal: cal) ?? .distantFuture) }
            .sorted { $0.made != $1.made ? $0.made < $1.made : Analytics.precedes($0.record.uri, $1.record.uri) }
            .map(\.record)
    }

    /// Whose challenge it is: in a space, the member who wrote it, not the
    /// space's.
    public static func challengeOwner(_ uri: String?) -> String? {
        guard let uri else { return nil }
        if SpaceURI.isSpace(uri) { return SpaceURI.parse(uri)?.did }
        guard uri.hasPrefix("at://") else { return nil }
        let owner = uri.dropFirst(5).prefix { $0 != "/" }
        return owner.isEmpty ? nil : String(owner)
    }

    /// `challengeTrackers`: the trackers that count toward no limit, each made
    /// to join someone else's challenge, until that challenge is over.
    ///
    /// - Parameter over: the challenges known to be over, or gone. One that
    ///   couldn't be looked up is taken to be running.
    public static func challengeTrackers(_ participations: [RepoRecord], did: String?, over: Set<String> = []) -> Set<String> {
        participations.reduce(into: []) { free, p in
            guard p.value["joinedVia"]?.stringValue == "clone", let tracker = Analytics.truthyString(p.value["tracker"]),
                  let challenge = Analytics.truthyString(p.value["challenge"]) else { return }
            if challengeOwner(challenge) != did, !over.contains(challenge) { free.insert(tracker) }
        }
    }

    /// The active trackers that count toward the limit.
    private static func counted(_ trackers: [RepoRecord], exempt: Set<String>) -> [RepoRecord] {
        trackers.filter { !$0.tracker.isArchived && !exempt.contains($0.uri) }
    }

    /// The addresses past `limit`, of `list` oldest first.
    private static func past(_ list: [RepoRecord], _ limit: Int, _ cal: JSCalendar) -> Set<String> {
        list.count > limit ? Set(oldestFirst(list, cal).dropFirst(limit).map(\.uri)) : []
    }

    /// `markOver`: `list` with those in `over` marked, or nil when nothing in it
    /// changes, so no screen draws again.
    private static func marked(_ list: [RepoRecord], over: Set<String>, _ limit: Int?) -> [RepoRecord]? {
        guard list.contains(where: { $0.overLimit != (over.contains($0.uri) ? limit : nil) }) else { return nil }
        return list.map { record in
            var record = record
            record.overLimit = over.contains(record.uri) ? limit : nil
            return record
        }
    }

    /// `applyLimits`, for the trackers: nil when each is marked as it should be.
    ///
    /// - Parameter exempt: `challengeTrackers`.
    static func markTrackers(_ trackers: [RepoRecord], exempt: Set<String>, limits: FreeLimits?, cal: JSCalendar) -> [RepoRecord]? {
        let limit = limits?.trackers
        return marked(trackers, over: limit.map { past(counted(trackers, exempt: exempt), $0, cal) } ?? [], limit)
    }

    /// `applyLimits`, for the custom boards.
    static func markBoards(_ boards: [RepoRecord], limits: FreeLimits?, cal: JSCalendar) -> [RepoRecord]? {
        let limit = limits?.boards
        return marked(boards, over: limit.map { past(boards, $0, cal) } ?? [], limit)
    }

    /// `roomOf`.
    static func room(trackers: [RepoRecord], boards: [RepoRecord], exempt: Set<String>, limits: FreeLimits?) -> LimitsRoom {
        guard let limits else { return LimitsRoom() }
        let active = counted(trackers, exempt: exempt).count
        return LimitsRoom(limits: limits, trackers: limits.trackers.map { max(0, $0 - active) },
                          boards: limits.boards.map { max(0, $0 - boards.count) },
                          past: limits.trackers.map { max(0, active - $0) } ?? 0)
    }
}
