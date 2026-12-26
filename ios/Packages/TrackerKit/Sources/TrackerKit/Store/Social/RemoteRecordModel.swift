// Someone else's tracker, read (docs/ios/port/12-screens-trackers.md §9.1;
// `src/hooks/useRemoteRecord.js`, `useSpaceRecord.js`): a public one off its
// owner's own host, one in a space through the backend, which holds the space's
// credential. What it has read it keeps through a lost connection and a read
// that fails; only an answer without it, or a refusal, takes it away.

import Foundation
import Observation

@MainActor @Observable public final class RemoteRecordModel {
    public let uri: String
    /// nil for an address that names no record.
    public let at: SplitURI?
    /// The bare space it is in.
    public let space: String?

    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let watch = SocialWatch()
    @ObservationIgnored private let reads = LatestRead()
    public private(set) var read = RemoteTrackerPage.Read.loading
    private var isReading = false
    private var tries = 0
    /// Who read what is held.
    @ObservationIgnored private var reader: String?

    public init(_ cx: SocialContext, uri: String) {
        self.cx = cx
        self.uri = uri
        at = Permalinks.splitAtUri(uri)
        space = at?.space == nil ? nil : SpaceURI.spaceOf(uri)
        if at == nil { read = .missing }
    }

    public var tracker: TrackerRef? { if case .ready(let tracker) = read { tracker } else { nil } }
    /// Try again is reading: the failure stays until it lands.
    public var isRetrying: Bool { isReading && isBlip }

    /// A read that didn't answer.
    private var isBlip: Bool {
        switch read {
        case .failed, .space(.error), .space(.partial): true
        case .loading, .ready, .offline, .missing, .space: false
        }
    }

    /// Why nothing is read yet, or can't be at all.
    private enum Skip: Equatable { case wait, offline, because(RemoteSpaceReason) }
    private struct Ask: Equatable { var skip: Skip?, did: String?, tries: Int }

    private var skip: Skip? {
        guard let space, let parsed = SpaceURI.parse(space) else { return cx.sync.online ? nil : .offline }
        // A visitor holds no credential, and the store of spaces never starts.
        guard let me = cx.store.did, !me.isEmpty else { return .because(.signedOut) }
        switch cx.spaces.status {
        case .idle, .checking: return .wait
        case .ready, .unsupported: break
        }
        guard cx.spaces.supported else { return .because(.unsupported) }
        // Only its owner is ever in a personal space.
        if SpaceType(nsid: parsed.type) == .personal, !JSText.utf8Equal(parsed.authority, me) { return .because(.personal) }
        return cx.sync.online ? nil : .offline
    }

    public func start() {
        guard !watch.isRunning, at != nil else { return }
        watch.follow({ [weak self] in self.map { Ask(skip: $0.skip, did: $0.cx.store.did, tries: $0.tries) } }) { [weak self] ask in
            if let ask { self?.follow(ask) }
        }
    }

    public func stop() {
        watch.stop()
        reads.drop()
        isReading = false
    }

    public func retry() { tries += 1 }

    private func follow(_ ask: Ask) {
        // What one account read in a space isn't the next one's to see.
        if space != nil, reader != ask.did { read = .loading }
        reader = ask.did
        guard let skip = ask.skip else { return begin() }
        reads.drop()
        isReading = false
        switch skip {
        case .wait: if tracker == nil { read = .loading }
        case .offline: if tracker == nil { read = space == nil ? .offline : .space(.offline) }
        case .because(let reason): read = .space(reason)
        }
    }

    private func begin() {
        guard let at else { return }
        if tracker == nil, !isBlip { read = .loading }
        isReading = true
        reads.run(cx, { [uri, space, reader, services = cx.services] in
            if let space { await Self.inSpace(space, at, uri, services.spaces.of(reader)) } else { await Self.byItsHost(at, uri, services.identity) }
        }) { [weak self] answer in
            guard let self else { return }
            isReading = false
            switch answer {
            // A blip leaves what was read.
            case .failed where tracker != nil, .space(.error) where tracker != nil, .space(.partial) where tracker != nil: break
            default: read = answer
            }
        }
    }

    @concurrent private static func byItsHost(_ at: SplitURI, _ uri: String, _ identity: IdentityResolver) async -> RemoteTrackerPage.Read {
        do {
            let found = try await identity.getRecordFromPds(at.did, collection: at.collection, rkey: at.rkey)
            return .ready(RepoRecord(uri: uri, rkey: at.rkey, cid: found.cid, collection: at.collection, value: found.value))
        } catch {
            return TrackerPage.remoteReadFailure(error) == .missing ? .missing : .failed
        }
    }

    @concurrent private static func inSpace(_ space: String, _ at: SplitURI, _ uri: String, _ spaces: SpaceService) async -> RemoteTrackerPage.Read {
        do {
            let answer = try await spaces.readAcrossMembers(space: space, collections: [at.collection], dids: [at.did])
            let found = answer.records.lazy.filter { $0.did == at.did && $0.rkey == at.rkey && $0.collection == at.collection }
            for row in found {
                guard let value = row.value?.objectValue else { continue }
                return .ready(RepoRecord(uri: uri, rkey: at.rkey, cid: row.cid, collection: at.collection, space: space, value: value))
            }
            // A host that didn't answer isn't the tracker being gone.
            return .space(answer.partial ? .partial : .missing)
        } catch {
            return .space(SpacesView.spaceReadReason(error))
        }
    }
}

extension SpacesView {
    /// `spaceReadReason` of what a read threw.
    static func spaceReadReason(_ error: any Error) -> RemoteSpaceReason {
        switch error {
        case let e as XRPCError: spaceReadReason(status: e.status, code: e.code, message: e.message)
        case let e as HTTPStatusError: spaceReadReason(status: e.status, code: nil, message: e.message)
        default: .error
        }
    }
}
