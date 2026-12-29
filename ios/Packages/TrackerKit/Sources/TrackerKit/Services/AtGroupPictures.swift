// Services/AtGroupPictures.swift (owner 03; docs/ios/port/03-services.md
// §2.8.17, §3.8; C-293; `groupService.js#groupAvatarUrl`): groups' pictures.
//
// A group's picture is in its meta space, not at a public address: it is read
// through the backend as the person. So it is kept in memory only, never in
// the picture cache on disk, and goes with the account it was read for.

import Foundation

public actor AtGroupPictures {
    /// The most kept, and how much they may take: the oldest go first.
    static let most = 60
    static let mostBytes = 20_000_000
    /// How long one that couldn't be read is left alone, as a host is (C-53).
    static let retryAfter: TimeInterval = 5 * 60

    /// Whose reading, of which group's picture. A CID names its bytes, so what
    /// is kept is never out of date.
    private struct Key: Hashable {
        var did: String
        var group: String
        var cid: String
    }

    private enum Kept {
        /// Everyone who wants it waits for the one read, known by its number.
        case asking(Task<AtGroupPicture?, Never>, Int)
        case found(AtGroupPicture)
        case missed(Date)
    }

    private let read: @Sendable (_ did: String, _ group: String, _ cid: String) async throws -> AtGroupPicture
    private let clock: any StoreClock
    private var kept: [Key: Kept] = [:]
    /// The ones found, the longest unasked for first.
    private var found: [Key] = []
    private var reads = 0

    public init(client: BFFClient, clock: any StoreClock) {
        self.init(clock: clock) { did, group, cid in
            guard let space = AtGroups.metaSpace(of: group) else { throw JSONValue.unanswered("groups/blob") }
            return try await client.groupBlob(space: space, repo: group, cid: cid, as: did)
        }
    }

    init(clock: any StoreClock, read: @escaping @Sendable (_ did: String, _ group: String, _ cid: String) async throws -> AtGroupPicture) {
        self.clock = clock
        self.read = read
    }

    /// The picture `cid` of `group`, as `did` reads it
    /// (`AtGroupProfile.avatarCid`); nil when there is none to show.
    public func picture(of group: String, cid: String?, as did: String) async -> AtGroupPicture? {
        guard let cid, !cid.isEmpty, AtGroups.isDID(group) else { return nil }
        let key = Key(did: did, group: group, cid: cid)
        switch kept[key] {
        case .found(let picture):
            touch(key)
            return picture
        case .asking(let task, _):
            let picture = await task.value
            // Gone with its account while this waited.
            return kept[key] == nil ? nil : picture
        case .missed(let at) where clock.now().timeIntervalSince(at) < Self.retryAfter: return nil
        case .missed, nil: break
        }
        // A task of its own: the view that asked first may go before the others.
        let task = Task { [read] in try? await read(did, group, cid) }
        reads += 1
        let number = reads
        kept[key] = .asking(task, number)
        let picture = await task.value
        // The account may have gone meanwhile, and another read begun since.
        guard case .asking(_, number)? = kept[key] else { return nil }
        keep(picture, key)
        return picture
    }

    /// Lets go of everything read for `did`: it signed out, was switched from,
    /// or left the device. A read still out is shown to nobody and kept nowhere.
    public func clear(did: String) {
        kept = kept.filter { $0.key.did != did }
        found.removeAll { $0.did == did }
    }

    private func keep(_ picture: AtGroupPicture?, _ key: Key) {
        guard let picture else { return kept[key] = .missed(clock.now()) }
        kept[key] = .found(picture)
        touch(key)
        var bytes = found.reduce(0) { sum, key in if case .found(let picture)? = kept[key] { sum + picture.data.count } else { sum } }
        // The one just read stays, however big it is: it is on the screen.
        while found.count > 1, found.count > Self.most || bytes > Self.mostBytes {
            let oldest = found.removeFirst()
            if case .found(let picture)? = kept.removeValue(forKey: oldest) { bytes -= picture.data.count }
        }
    }

    private func touch(_ key: Key) {
        found.removeAll { $0 == key }
        found.append(key)
    }
}
