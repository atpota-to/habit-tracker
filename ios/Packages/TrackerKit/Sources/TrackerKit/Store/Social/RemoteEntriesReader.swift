// Someone else's entries for one tracker, for the figures its page works out
// (docs/ios/port/12-screens-trackers.md §9.1; `src/hooks/useRemoteEntries.js`):
// every page of a public repo's entries, since no page's order is the days',
// or the member's own through the backend for a tracker in a space. A read that
// didn't finish is never an empty history, and never part of one.

import Foundation
import Observation

@MainActor @Observable public final class RemoteEntriesReader {
    nonisolated static let pageSize = 100
    /// Past these it stops, and says it is part of the history.
    nonisolated static let maxPages = 100
    /// And past this many bytes of them: the pages are a stranger's host's to
    /// fill, and all of them are held at once.
    nonisolated static let maxBytes = 64 << 20

    public enum Status: Sendable, Hashable {
        /// Nothing is read: the page has no use for them.
        case idle
        case loading, ready, offline, failed
        /// Part of them came: a host didn't answer, or there are too many.
        case partial
    }

    /// In entry-time order; empty until `ready`.
    public private(set) var entries: [EntryRef] = []
    public private(set) var status = Status.idle

    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let uri: String
    @ObservationIgnored private let did: String
    @ObservationIgnored private let space: String?
    @ObservationIgnored private let maxBytes: Int
    @ObservationIgnored private let isWanted: @MainActor () -> Bool
    @ObservationIgnored private let watch = SocialWatch()
    @ObservationIgnored private let reads = LatestRead()
    /// The read running: it may be a hundred pages long, so it goes with the
    /// page that asked.
    @ObservationIgnored private var running: Task<Void, Never>?
    private var isReading = false
    private var tries = 0
    /// Who read what is held.
    @ObservationIgnored private var reader: String?

    /// - Parameters:
    ///   - uri: the tracker's.
    ///   - did: whose it is.
    ///   - isWanted: read only then: it has a metric to show, and no block
    ///     hides it.
    public convenience init(_ cx: SocialContext, uri: String, did: String, space: String?, isWanted: @escaping @MainActor () -> Bool) {
        self.init(cx, uri: uri, did: did, space: space, maxBytes: Self.maxBytes, isWanted: isWanted)
    }

    init(_ cx: SocialContext, uri: String, did: String, space: String?, maxBytes: Int, isWanted: @escaping @MainActor () -> Bool) {
        self.cx = cx
        self.uri = uri
        self.did = did
        self.space = space
        self.maxBytes = maxBytes
        self.isWanted = isWanted
    }

    /// Try again is reading: the failure stays until it lands.
    public var isRetrying: Bool { isReading && (status == .failed || status == .partial) }

    private struct Ask: Equatable { var isIdle: Bool, online: Bool, did: String?, tries: Int }

    public func start() {
        guard !watch.isRunning, !did.isEmpty, !uri.isEmpty else { return }
        watch.follow({ [weak self] () -> Ask? in
            guard let self else { return nil }
            let me = cx.store.did
            // Nobody signed out can read a space.
            return Ask(isIdle: !isWanted() || space != nil && me == nil, online: cx.sync.online, did: me, tries: tries)
        }) { [weak self] ask in
            if let ask { self?.follow(ask) }
        }
    }

    public func stop() {
        watch.stop()
        drop()
    }

    public func retry() { tries += 1 }

    private func drop() {
        reads.drop()
        running?.cancel()
        running = nil
        isReading = false
    }

    private func set(_ status: Status, _ entries: [EntryRef] = []) {
        self.status = status
        self.entries = entries
    }

    private func follow(_ ask: Ask) {
        drop()
        // What one account read in a space isn't the next one's to see.
        if ask.isIdle || space != nil && reader != ask.did { set(.idle) }
        reader = ask.did
        guard !ask.isIdle else { return }
        guard ask.online else {
            if status != .ready { set(.offline) }
            return
        }
        if status == .idle || status == .offline { set(.loading) }
        isReading = true
        running = reads.run(cx, { [uri, did, space, maxBytes, services = cx.services] in
            if let space { await Self.inSpace(space, did, uri, services.spaces.of(ask.did)) } else { await Self.byItsHost(did, uri, maxBytes, services.identity) }
        }) { [weak self] (answer: Answer) in
            guard let self else { return }
            isReading = false
            switch answer {
            case .whole(let entries): set(.ready, entries)
            // What was read stays through a blip.
            case .partial: if status != .ready { set(.partial) }
            case .failed: if status != .ready { set(.failed) }
            }
        }
    }

    private enum Answer: Sendable { case whole([EntryRef]), partial, failed }

    @concurrent private static func byItsHost(_ did: String, _ uri: String, _ maxBytes: Int, _ identity: IdentityResolver) async -> Answer {
        do {
            let host = try await identity.resolvePdsEndpoint(did).pdsEndpoint, entry = TrackerCollection.entry.nsid
            var out: [EntryRef] = [], cursor: String?, read = 0
            for _ in 0 ..< maxPages where read < maxBytes {
                try Task.checkCancellation()
                let (page, bytes) = try await identity.recordsPage(pdsEndpoint: host, did: did, collection: entry, cursor: cursor, limit: pageSize)
                read += bytes
                let records = page["records"]?.arrayValue ?? []
                out += records.compactMap { $0.objectValue.flatMap { row($0, of: uri) } }
                cursor = page["cursor"]?.stringValue
                if records.isEmpty || cursor?.isEmpty != false { return .whole(out.inEntryOrder()) }
            }
            return .partial
        } catch {
            return .failed
        }
    }

    private nonisolated static func row(_ record: JSONObject, of tracker: String) -> EntryRef? {
        guard let value = record["value"]?.objectValue, names(value, tracker), let uri = record["uri"]?.stringValue else { return nil }
        return RepoRecord(uri: uri, rkey: SpaceURI.rkeyOf(uri) ?? "", cid: record["cid"]?.stringValue, collection: TrackerCollection.entry.nsid, value: value)
    }

    @concurrent private static func inSpace(_ space: String, _ did: String, _ uri: String, _ spaces: SpaceService) async -> Answer {
        let entry = TrackerCollection.entry.nsid
        guard let answer = try? await spaces.readAcrossMembers(space: space, collections: [entry], dids: [did]) else { return .failed }
        if answer.partial { return .partial }
        return .whole(answer.records.compactMap { row in
            guard row.did == did, row.collection == entry, let value = row.value?.objectValue, names(value, uri) else { return nil }
            return RepoRecord(uri: row.uri, rkey: row.rkey, cid: row.cid, collection: entry, space: space, value: value)
        }.inEntryOrder())
    }

    private nonisolated static func names(_ value: JSONObject, _ tracker: String) -> Bool {
        value["tracker"]?.stringValue.map { JSText.utf8Equal($0, tracker) } ?? false
    }
}
