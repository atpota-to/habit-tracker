// One Atmosphere Group as this device holds it, and what is kept of it all
// between launches (docs/ios/port/02-store.md §2.23a, §3.6; the `GroupEntry` and
// the cache of `src/state/groupStore.js`).

import Foundation

/// A group as last read. Each part has its own state beside it: a read that
/// failed leaves what an earlier one brought, and says so.
public struct AtGroupEntry: Sendable, Hashable {
    /// What the group's host says this account may do there.
    public enum Detail: Sendable, Hashable {
        case unread
        /// It doesn't say, or didn't answer.
        case silent
        case says(AtGroupDetail)
    }

    public let did: String
    public internal(set) var handle: String?
    public internal(set) var profile: AtGroupProfile?
    /// `closed`: only its members can see it.
    public internal(set) var profileState = AtGroupStore.ReadState.idle
    public internal(set) var roster: AtGroupRoster?
    public internal(set) var rosterState = AtGroupStore.ReadState.idle
    /// This account's own session as the group, as last heard.
    public internal(set) var session: AtGroupSession?
    /// `error`: whether there is one isn't known, and can be asked again.
    public internal(set) var sessionState = AtGroupStore.ReadState.idle
    /// Who is waiting to be let in, newest first.
    public internal(set) var requests: [AtGroupRequest]?
    /// `refused`: this account's roles don't show them.
    public internal(set) var requestsState = AtGroupStore.ReadState.idle
    /// The invites the group has out.
    public internal(set) var sent: [AtGroupSentInvite]?
    /// `refused`: its host doesn't list them, or not to this account.
    public internal(set) var sentState = AtGroupStore.ReadState.idle
    public internal(set) var detail = Detail.unread
    /// Who may read and write in each of its spaces asked about.
    public internal(set) var policies: [String: AtGroupPolicy] = [:]
    /// Whether apps can find it; nil until that is read.
    public internal(set) var isListed: Bool?
    /// Where its challenges and trackers are, as its roster last said.
    public internal(set) var trackerSpace: String?
    /// How many were in it when that was last known.
    public internal(set) var lastCount: Int?

    public init(did: String) {
        self.did = did
    }

    /// `memberCount`: how many are in it, everyone who confirmed. While some
    /// aren't known, the count last read stands as far as it can still be true;
    /// with none, it is how many were found once everyone was asked, and nil
    /// before that.
    public var memberCount: Int? {
        guard let roster else { return lastCount }
        let found = roster.confirmedCount, unknown = roster.members.count { $0.isConfirmed == nil }
        guard unknown > 0 else { return found }
        if let lastCount { return min(max(lastCount, found), found + unknown) }
        return roster.hasAskedAll ? found : nil
    }

    /// Something was read of it that only a group has. An account looked up by
    /// its name, or named in an invite, may be a person's.
    var isGroup: Bool {
        profile?.about != nil || profile?.config != nil || trackerSpace != nil || roster.map { !$0.members.isEmpty || !$0.roles.isEmpty } == true
    }
}

extension AtGroupStore {
    /// `tracker-groups-<did>`: enough for a launch with no signal to show the
    /// groups there are, and how many are in each. Never who they are, who asked
    /// to be, or a session.
    struct Kept {
        var mine: [String]
        var groups: [String: AtGroupEntry]
        var asked: [String: String]
        var events: [AtGroupEvent]
        var declined: [String: String]

        @MainActor init(_ store: AtGroupStore) {
            mine = store.mine
            groups = store.groups
            asked = store.asking.merging(store.asked) { $1 }
            events = store.events
            declined = store.declined
        }

        /// nil: nothing kept, or nothing that reads. A row that doesn't is left out.
        init?(_ text: String?) {
            guard let text, let kept = (try? TrackerJSON.decode(Data(text.utf8)))?.objectValue else { return nil }
            func times(_ key: String) -> [String: String] {
                (kept[key]?.objectValue ?? [:]).filter { AtGroups.isDID($0.key) }.compactMapValues(\.stringValue)
            }
            mine = AtGroups.unique((kept["mine"]?.arrayValue ?? []).compactMap(\.stringValue).filter(AtGroups.isDID))
            groups = [:]
            for (did, row) in kept["groups"]?.objectValue ?? [:] {
                guard AtGroups.isDID(did), let row = row.objectValue else { continue }
                var entry = AtGroupEntry(did: did)
                entry.handle = Analytics.truthyString(row["handle"])
                entry.profile = AtGroupProfile(kept: row["profile"])
                entry.profileState = entry.profile == nil ? .idle : .ready
                entry.trackerSpace = row["trackerSpace"]?.stringValue.flatMap { SpaceURI.isSpace($0) ? $0 : nil }
                entry.lastCount = row["lastCount"]?.intValue
                groups[did] = entry
            }
            asked = times("asked")
            events = (kept["events"]?.arrayValue ?? []).compactMap { row in
                guard let type = row.objectValue?["type"]?.stringValue, let group = row.objectValue?["group"]?.stringValue,
                      AtGroups.isDID(group) else { return nil }
                return AtGroupEvent(type: type, group: group, at: row.objectValue?["at"]?.stringValue ?? "")
            }
            declined = times("declined")
        }

        /// As the web writes it: only the groups this account is in.
        var json: OrderedJSON {
            func text(_ s: String?) -> OrderedJSON { s.map(OrderedJSON.string) ?? .null }
            func times(_ rows: [String: String]) -> OrderedJSON {
                .object(rows.sorted { $0.key < $1.key }.map { .init($0.key, .string($0.value)) })
            }
            return .object([
                .init("mine", .array(mine.map(OrderedJSON.string))),
                .init("groups", .object(mine.compactMap { groups[$0] }.map { entry in
                    .init(entry.did, .object([
                        .init("did", .string(entry.did)), .init("handle", text(entry.handle)), .init("profile", entry.profile?.kept ?? .null),
                        .init("trackerSpace", text(entry.trackerSpace)), .init("lastCount", entry.memberCount.map(OrderedJSON.int) ?? .null),
                    ]))
                })),
                .init("asked", times(asked)),
                .init("events", .array(events.prefix(AtGroupStore.mostEvents).map { event in
                    .object([.init("type", .string(event.type)), .init("group", .string(event.group)), .init("at", .string(event.at))])
                })),
                .init("declined", times(declined)),
            ])
        }
    }
}
