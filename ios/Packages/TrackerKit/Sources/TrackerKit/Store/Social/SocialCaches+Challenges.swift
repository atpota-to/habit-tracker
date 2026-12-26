// The session's caches of challenges that aren't in the store (docs/ios/port/
// 13-screens-social-you.md §7.2, §7.3): the ones read off their owner's host or
// across a group's members, a group's field shared between its boards, and the
// notes and replies you just posted.

import Foundation
import Observation

/// Every challenge in a group's space, read across its members' repos
/// (`useGroupsChallenges.js`): a member who isn't the group's owner holds none
/// of them in their own. What an account read is that account's alone: another
/// signed in here may not be in the group.
@MainActor @Observable public final class GroupChallenges {
    public enum Status: String, Sendable { case ready, error }

    public struct Read: Sendable, Hashable {
        public var status: Status
        public var challenges: [RepoRecord]
        /// Someone's host didn't answer, so one may be missing.
        public var partial: Bool

        public init(status: Status, challenges: [RepoRecord], partial: Bool) {
            self.status = status
            self.challenges = challenges
            self.partial = partial
        }
    }

    /// Up by one each time a read lands or a challenge is forgotten.
    public private(set) var version = 0
    /// Who read which group.
    private struct Key: Hashable, Sendable { var did: String?, space: String }

    private var known: [Key: Read] = [:]
    private var reading: Set<Key> = []
    @ObservationIgnored private let reads = SharedReads<Key, Read>()
    /// The groups whose name and members were asked for this session.
    @ObservationIgnored private var asked: Set<Key> = []
    @ObservationIgnored private let spaces: SpaceService

    init(_ spaces: SpaceService) { self.spaces = spaces }

    /// `groupChallengesOf`: what the last read held; nil when there was none.
    public func of(_ space: String, did: String?) -> Read? { known[Key(did: did, space: space)] }

    /// `isGroupReadInflight`.
    public func isReading(_ space: String, did: String?) -> Bool { reading.contains(Key(did: did, space: space)) }

    /// `groupChallengeByUri`.
    public func byUri(_ uri: String, did: String?) -> RepoRecord? {
        SpaceURI.spaceOf(uri).flatMap { of($0, did: did) }?.challenges.first { $0.uri == uri }
    }

    /// Never throws: a failed read keeps what was read before and says so, and
    /// one that not every member's host answered keeps what it couldn't read.
    /// Once a session, unless `force`.
    @discardableResult public func load(_ space: String, did: String?, force: Bool = false) async -> Read {
        let key = Key(did: did, space: space)
        if !force, let held = known[key], held.status == .ready { return held }
        reading.insert(key)
        return await reads.value(for: key) { [self] in
            let collection = TrackerCollection.challenge.nsid
            let read: Read
            do {
                let answer = try await spaces.of(did).readAcrossMembers(space: space, collections: [collection])
                var challenges = answer.records.compactMap { row -> RepoRecord? in
                    guard row.collection == collection, !row.uri.isEmpty, let value = row.value?.objectValue else { return nil }
                    return RepoRecord(uri: row.uri, rkey: row.rkey, cid: row.cid, collection: collection, space: space, value: value)
                }
                if answer.partial {
                    let found = Set(challenges.map(\.uri))
                    challenges += (known[key]?.challenges ?? []).filter { !found.contains($0.uri) }
                }
                read = Read(status: .ready, challenges: challenges, partial: answer.partial)
            } catch {
                read = Read(status: .error, challenges: known[key]?.challenges ?? [], partial: true)
            }
            known[key] = read
            reading.remove(key)
            version += 1
            return read
        }
    }

    /// `forgetGroupChallenge`: one just deleted, so its group stops naming it.
    public func forget(_ uri: String) {
        guard let space = SpaceURI.spaceOf(uri) else { return }
        for key in known.keys where key.space == space { known[key]?.challenges.removeAll { $0.uri == uri } }
        version += 1
    }

    /// True the first time this session: a group's name and members are asked
    /// for once, however many lists show it.
    func isFirstAsk(_ space: String, did: String?) -> Bool { asked.insert(Key(did: did, space: space)).inserted }
}

/// Challenges read from outside the store (`useChallengeRecord.js`): one you
/// joined in someone else's repo, or one opened from a link. Public ones are
/// kept on this device for the account, so a joined one opens offline. One in a
/// group is `GroupChallenges`' to hold: its page reads the group again, and
/// what it finds is what every list shows (00 C-247).
@MainActor @Observable public final class RemoteChallenges {
    /// `STORE_PREFIX`, then the DID.
    public static let keyPrefix = "tracker-challenges-read-"

    public enum State: String, Sendable {
        case ready, gone
        /// The last read got no answer; it is tried again next time.
        case unreachable
        case loading, unread
    }

    /// Who asked for which: one in a group is only that account's to open.
    private struct Key: Hashable, Sendable { var did: String?, uri: String }

    /// A nil value: it is gone.
    private var known: [Key: RepoRecord?] = [:]
    private var unreachable: Set<Key> = []
    private var reading: Set<Key> = []
    /// The public ones read since this was made, with the ones kept before.
    private var stored: [String: [String: JSONValue]] = [:]
    /// The public ones kept on an earlier visit, by account, as first looked up.
    @ObservationIgnored private var before: [String: [String: JSONValue]] = [:]
    /// Another took its place: a read still on its way is kept nowhere.
    @ObservationIgnored private var isClosed = false
    @ObservationIgnored private let reads = SharedReads<Key, RepoRecord?>()
    @ObservationIgnored private let identity: IdentityResolver
    @ObservationIgnored private let groups: GroupChallenges
    @ObservationIgnored private let kv: any KeyValueStore

    init(_ identity: IdentityResolver, groups: GroupChallenges, kv: any KeyValueStore) {
        self.identity = identity
        self.groups = groups
        self.kv = kv
    }

    /// `readState`, for a challenge that isn't in the store.
    public func readState(_ uri: String, did: String?) -> State {
        let key = Key(did: did, uri: uri)
        if reading.contains(key) { return .loading }
        if let space = SpaceURI.spaceOf(uri) { return Self.state(of: uri, in: groups.of(space, did: did)) }
        if let read = known[key] { return read == nil ? .gone : .ready }
        return unreachable.contains(key) ? .unreachable : .unread
    }

    /// Only a whole read of the group may say one is gone.
    private static func state(of uri: String, in group: GroupChallenges.Read?) -> State {
        guard let group else { return .unread }
        if group.challenges.contains(where: { $0.uri == uri }) { return .ready }
        return group.status == .ready && !group.partial ? .gone : .unreachable
    }

    /// One read this session, leaving out what this device kept from before.
    func readThisSession(_ uri: String, did: String?) -> RepoRecord? {
        SpaceURI.isSpace(uri) ? groups.byUri(uri, did: did) : known[Key(did: did, uri: uri)] ?? nil
    }

    /// `cachedChallenge`: one read earlier, this session or, for a public one,
    /// kept on this device for `did`. nil when it is gone or was never read.
    public func cachedChallenge(_ uri: String, did: String?) -> RepoRecord? {
        if SpaceURI.isSpace(uri) { return groups.byUri(uri, did: did) }
        if let read = known[Key(did: did, uri: uri)] { return read }
        guard let did, !did.isEmpty else { return nil }
        return (stored[did] ?? onDevice(did))[uri]?.objectValue.map { Self.record(uri, $0) }
    }

    /// Reads one, once a session unless `force`; nil when it is gone or
    /// couldn't be read, which `readState` tells apart. `did` is whose device
    /// copy a public one is kept in.
    @discardableResult public func readChallenge(_ uri: String, did: String?, force: Bool = false) async -> RepoRecord? {
        guard !uri.isEmpty else { return nil }
        let key = Key(did: did, uri: uri)
        if let space = SpaceURI.spaceOf(uri) {
            if !force, [.ready, .gone].contains(Self.state(of: uri, in: groups.of(space, did: did))) { return groups.byUri(uri, did: did) }
            return await share(key) { [groups] in
                await groups.load(space, did: did, force: force).challenges.first { $0.uri == uri }
            }
        }
        if !force, let read = known[key] { return read }
        guard let at = Permalinks.splitAtUri(uri), at.space == nil else {
            keep(key, nil)
            return nil
        }
        return await share(key) { [self] in
            do {
                let read = try await identity.getRecordFromPds(at.did, collection: at.collection, rkey: at.rkey)
                let record = read.value.isEmpty ? nil : Self.record(read.uri, read.value, cid: read.cid)
                keep(key, record)
                store(uri, record?.value, for: did)
                return record
            } catch let answer as XRPCError where answer.status == 400 || answer.isRecordNotFound {
                // The owner's host says there is no such record. The same
                // answer about the account itself is one that may pass.
                keep(key, nil)
                store(uri, nil, for: did)
            } catch {
                unreachable.insert(key)
            }
            return nil
        }
    }

    private func share(_ key: Key, _ read: @escaping @MainActor () async -> RepoRecord?) async -> RepoRecord? {
        reading.insert(key)
        return await reads.value(for: key) { [self] in
            let record = await read()
            reading.remove(key)
            return record
        }
    }

    private func keep(_ key: Key, _ record: RepoRecord?) {
        known.updateValue(record, forKey: key)
        unreachable.remove(key)
    }

    private static func record(_ uri: String, _ value: JSONObject, cid: String? = nil) -> RepoRecord {
        RepoRecord(uri: uri, rkey: Permalinks.splitAtUri(uri)?.rkey ?? "", cid: cid, collection: TrackerCollection.challenge.nsid, value: value)
    }

    // MARK: The device's copy

    private func onDevice(_ did: String) -> [String: JSONValue] {
        if let held = before[did] { return held }
        let kept = kv.string(forKey: Self.keyPrefix + did).flatMap { try? TrackerJSON.decodeKept(Data($0.utf8)) }?.objectValue ?? [:]
        before[did] = kept
        return kept
    }

    func close() { isClosed = true }

    /// Takes out what this device kept for `did`.
    func forget(_ did: String) {
        stored[did] = nil
        before[did] = nil
        kv.setString(nil, forKey: Self.keyPrefix + did)
    }

    private func store(_ uri: String, _ value: JSONObject?, for did: String?) {
        guard let did, !did.isEmpty, !isClosed else { return }
        var all = stored[did] ?? onDevice(did)
        all[uri] = value.map(JSONValue.object)
        stored[did] = all
        guard let data = try? TrackerJSON.encode(.object(all)) else { return }
        kv.setString(String(decoding: data, as: UTF8.self), forKey: Self.keyPrefix + did)
    }
}

/// `useSpaceField.js#loadSpaceFieldShared`: boards of one group and substrate
/// that open together share a read of the field. The window is short, so none is
/// handed a field read before a change made on this device.
@MainActor public final class SpaceFieldShare {
    /// `SHARE_MS`.
    nonisolated static let window: Duration = .milliseconds(400)

    private struct Shared {
        let id: Int
        let at: Duration
        let task: Task<SpaceChallengeField, any Error>
    }

    private var under: [String: Shared] = [:]
    private var last = 0
    private let spaces: SpaceService
    private let timers: any StoreTimers

    init(_ spaces: SpaceService, timers: any StoreTimers) {
        self.spaces = spaces
        self.timers = timers
    }

    public func load(space: String, substrate: String, did: String?) async throws -> SpaceChallengeField {
        let key = "\(did ?? "") \(space) \(substrate)"
        if let hit = under[key], timers.now - hit.at < Self.window { return try await hit.task.value }
        last += 1
        let id = last
        let task = Task { [spaces] in try await spaces.of(did).loadSpaceChallengeField(space: space, substrate: substrate) }
        under[key] = Shared(id: id, at: timers.now, task: task)
        defer { if under[key]?.id == id { under[key] = nil } }
        return try await task.value
    }
}

/// The likes you took back this session (`useUnliked.js`), by subject. Until
/// the store has read your likes the AppView's word on yours stands, and an
/// unlike can't take one out of a list it was never in; this says you did.
@MainActor @Observable public final class UnlikedCache {
    public private(set) var uris: Set<String> = []

    /// Remembers it, then `unlikeSubject`.
    public func unlike(_ uri: String, in store: TrackerStore) {
        if !uri.isEmpty { uris.insert(uri) }
        store.unlikeSubject(uri)
    }
}

/// A note you posted on a challenge.
public struct KeptNote: Sendable, Hashable {
    public var uri: String?
    public var did: String
    public var text: String
    public var createdAt: String

    public init(uri: String? = nil, did: String, text: String, createdAt: String) {
        self.uri = uri
        self.did = did
        self.text = text
        self.createdAt = createdAt
    }
}

/// Your notes posted on this device, by account and challenge, until a read
/// returns them (`useChallengeNotes.js`): the outbox may not have sent them.
@MainActor @Observable public final class KeptNotes {
    /// `KEY`, then the DID.
    public static let keyPrefix = "tracker-challenge-notes-"
    /// `KEEP`, for each challenge.
    public static let kept = 30

    private var byDid: [String: JSONObject] = [:]
    /// What an earlier visit kept, by account, as first looked up.
    @ObservationIgnored private var before: [String: JSONObject] = [:]
    @ObservationIgnored private let kv: any KeyValueStore

    init(kv: any KeyValueStore) { self.kv = kv }

    public func notes(did: String?, uri: String) -> [KeptNote] {
        guard let did, !did.isEmpty else { return [] }
        return ((byDid[did] ?? onDevice(did))[uri]?.arrayValue ?? []).compactMap { row in
            guard let row = row.objectValue else { return nil }
            return KeptNote(uri: row["uri"]?.stringValue, did: row["did"]?.stringValue ?? did, text: row["text"]?.stringValue ?? "",
                            createdAt: row["createdAt"]?.stringValue ?? "")
        }
    }

    public func set(_ notes: [KeptNote], did: String?, uri: String) {
        guard let did, !did.isEmpty else { return }
        var all = byDid[did] ?? onDevice(did)
        all[uri] = notes.isEmpty ? nil : .array(notes.suffix(Self.kept).map { note in
            .object(["uri": note.uri.map(JSONValue.string) ?? .null, "did": .string(note.did), "text": .string(note.text),
                     "createdAt": .string(note.createdAt)])
        })
        byDid[did] = all
        guard let data = try? TrackerJSON.encode(.object(all)) else { return }
        kv.setString(String(decoding: data, as: UTF8.self), forKey: Self.keyPrefix + did)
    }

    /// Takes out what this device kept for `did`.
    func forget(_ did: String) {
        byDid[did] = nil
        before[did] = nil
        kv.setString(nil, forKey: Self.keyPrefix + did)
    }

    private func onDevice(_ did: String) -> JSONObject {
        if let held = before[did] { return held }
        let kept = kv.string(forKey: Self.keyPrefix + did).flatMap { try? TrackerJSON.decodeKept(Data($0.utf8)) }?.objectValue ?? [:]
        before[did] = kept
        return kept
    }
}

/// Your own replies, kept for the session until the AppView returns them
/// (`useThread.js`): the store keeps none.
@MainActor @Observable public final class KeptReplies {
    private var bySubject: [String: [ThreadComment]] = [:]

    public func replies(did: String?, to uri: String) -> [ThreadComment] { bySubject["\(did ?? "") \(uri)"] ?? [] }

    public func keep(_ reply: ThreadComment, did: String, on uri: String) {
        bySubject["\(did) \(uri)", default: []].append(reply)
    }
}
