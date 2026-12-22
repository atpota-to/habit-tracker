// The session's caches of challenges that aren't in the store (docs/ios/port/
// 13-screens-social-you.md §7.2, §7.3): the ones read off their owner's host or
// across a group's members, a group's field shared between its boards, and the
// notes and replies you just posted.

import Foundation
import Observation

/// Every challenge in a group's space, read across its members' repos
/// (`useGroupsChallenges.js`): a member who isn't the group's owner holds none
/// of them in their own.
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
    private var known: [String: Read] = [:]
    /// The groups being read now.
    public private(set) var reading: Set<String> = []
    @ObservationIgnored private let reads = SharedReads<String, Read>()
    /// The groups whose name and members were asked for this session.
    @ObservationIgnored private var asked: Set<String> = []
    @ObservationIgnored private let spaces: SpaceService

    init(_ spaces: SpaceService) { self.spaces = spaces }

    /// `groupChallengesOf`: what the last read held; nil when there was none.
    public func of(_ space: String) -> Read? { known[space] }

    /// `groupChallengeByUri`.
    public func byUri(_ uri: String) -> RepoRecord? {
        SpaceURI.spaceOf(uri).flatMap { known[$0] }?.challenges.first { $0.uri == uri }
    }

    /// Never throws: a failed read keeps what was read before and says so.
    /// Once a session, unless `force`.
    @discardableResult public func load(_ space: String, force: Bool = false) async -> Read {
        if !force, let held = known[space], held.status == .ready { return held }
        reading.insert(space)
        return await reads.value(for: space) { [self] in
            let collection = TrackerCollection.challenge.nsid
            let read: Read
            do {
                let answer = try await spaces.readAcrossMembers(space: space, collections: [collection])
                let challenges = answer.records.compactMap { row -> RepoRecord? in
                    guard row.collection == collection, !row.uri.isEmpty, let value = row.value?.objectValue else { return nil }
                    return RepoRecord(uri: row.uri, rkey: row.rkey, cid: row.cid, collection: collection, space: space, value: value)
                }
                read = Read(status: .ready, challenges: challenges, partial: answer.partial)
            } catch {
                read = Read(status: .error, challenges: known[space]?.challenges ?? [], partial: true)
            }
            known[space] = read
            reading.remove(space)
            version += 1
            return read
        }
    }

    /// `forgetGroupChallenge`: one just deleted, so its group stops naming it.
    public func forget(_ uri: String) {
        guard let space = SpaceURI.spaceOf(uri), known[space] != nil else { return }
        known[space]?.challenges.removeAll { $0.uri == uri }
        version += 1
    }

    /// True the first time this session: a group's name and members are asked
    /// for once, however many lists show it.
    func isFirstAsk(_ space: String) -> Bool { asked.insert(space).inserted }
}

/// Challenges read from outside the store (`useChallengeRecord.js`): one you
/// joined in someone else's repo, or one opened from a link. Public ones are
/// kept on this device for the account, so a joined one opens offline.
@MainActor @Observable public final class RemoteChallenges {
    /// `STORE_PREFIX`, then the DID.
    public static let keyPrefix = "tracker-challenges-read-"

    public enum State: String, Sendable {
        case ready, gone
        /// The last read got no answer; it is tried again next time.
        case unreachable
        case loading, unread
    }

    /// A nil value: it is gone.
    private var known: [String: RepoRecord?] = [:]
    private var unreachable: Set<String> = []
    private var reading: Set<String> = []
    /// The public ones read on an earlier visit, by account.
    private var stored: [String: [String: JSONValue]] = [:]
    @ObservationIgnored private let reads = SharedReads<String, RepoRecord?>()
    @ObservationIgnored private let identity: IdentityResolver
    @ObservationIgnored private let groups: GroupChallenges
    @ObservationIgnored private let kv: any KeyValueStore

    init(_ identity: IdentityResolver, groups: GroupChallenges, kv: any KeyValueStore) {
        self.identity = identity
        self.groups = groups
        self.kv = kv
    }

    /// `readState`, for a challenge that isn't in the store.
    public func readState(_ uri: String) -> State {
        if reading.contains(uri) { return .loading }
        if let read = known[uri] { return read == nil ? .gone : .ready }
        return unreachable.contains(uri) ? .unreachable : .unread
    }

    /// `cachedChallenge`: one read earlier, this session or, for a public one,
    /// kept on this device for `did`. nil when it is gone or was never read.
    public func cachedChallenge(_ uri: String, did: String?) -> RepoRecord? {
        if let read = known[uri] { return read }
        if SpaceURI.isSpace(uri) { return groups.byUri(uri) }
        guard let did, !did.isEmpty else { return nil }
        return (stored[did] ?? onDevice(did))[uri]?.objectValue.map { Self.record(uri, $0) }
    }

    /// Reads one, once a session unless `force`; nil when it is gone or
    /// couldn't be read, which `readState` tells apart. `did` is whose device
    /// copy a public one is kept in.
    @discardableResult public func readChallenge(_ uri: String, did: String?, force: Bool = false) async -> RepoRecord? {
        guard !uri.isEmpty else { return nil }
        if !force, let read = known[uri] { return read }
        if let space = SpaceURI.spaceOf(uri) {
            return await share(uri) { [self] in
                let read = await groups.load(space, force: force)
                if let found = read.challenges.first(where: { $0.uri == uri }) {
                    keep(uri, found)
                    return found
                }
                // Only a whole read of the group may say it is gone.
                if read.status == .ready, !read.partial { keep(uri, nil) } else { unreachable.insert(uri) }
                return nil
            }
        }
        guard let at = Permalinks.splitAtUri(uri), at.space == nil else {
            keep(uri, nil)
            return nil
        }
        return await share(uri) { [self] in
            do {
                let read = try await identity.getRecordFromPds(at.did, collection: at.collection, rkey: at.rkey)
                let record = read.value.isEmpty ? nil : Self.record(read.uri, read.value, cid: read.cid)
                keep(uri, record)
                store(uri, record?.value, for: did)
                return record
            } catch let answer as HTTPStatusError where [400, 404].contains(answer.status) && answer.message.hasPrefix("getRecord ") {
                // The owner's host says there is no such record. The same
                // answer about the account itself is one that may pass.
                keep(uri, nil)
                store(uri, nil, for: did)
            } catch {
                unreachable.insert(uri)
            }
            return nil
        }
    }

    private func share(_ uri: String, _ read: @escaping @MainActor () async -> RepoRecord?) async -> RepoRecord? {
        reading.insert(uri)
        return await reads.value(for: uri) { [self] in
            let record = await read()
            reading.remove(uri)
            return record
        }
    }

    private func keep(_ uri: String, _ record: RepoRecord?) {
        known.updateValue(record, forKey: uri)
        unreachable.remove(uri)
    }

    private static func record(_ uri: String, _ value: JSONObject, cid: String? = nil) -> RepoRecord {
        RepoRecord(uri: uri, rkey: Permalinks.splitAtUri(uri)?.rkey ?? "", cid: cid, collection: TrackerCollection.challenge.nsid, value: value)
    }

    // MARK: The device's copy

    private func onDevice(_ did: String) -> [String: JSONValue] {
        kv.string(forKey: Self.keyPrefix + did).flatMap { try? TrackerJSON.decode(Data($0.utf8)) }?.objectValue ?? [:]
    }

    private func store(_ uri: String, _ value: JSONObject?, for did: String?) {
        guard let did, !did.isEmpty else { return }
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

    public func load(space: String, substrate: String) async throws -> SpaceChallengeField {
        let key = "\(space) \(substrate)"
        if let hit = under[key], timers.now - hit.at < Self.window { return try await hit.task.value }
        last += 1
        let id = last
        let task = Task { [spaces] in try await spaces.loadSpaceChallengeField(space: space, substrate: substrate) }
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

    private func onDevice(_ did: String) -> JSONObject {
        kv.string(forKey: Self.keyPrefix + did).flatMap { try? TrackerJSON.decode(Data($0.utf8)) }?.objectValue ?? [:]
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
