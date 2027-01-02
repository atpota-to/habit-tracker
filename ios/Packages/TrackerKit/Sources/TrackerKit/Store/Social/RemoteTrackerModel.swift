// The page of someone else's tracker (docs/ios/port/12-screens-trackers.md §9;
// `src/screens/tracker/RemoteTracker.jsx`): the record, who is either side of a
// block, the entries its tiles read, and Track this too. `RemoteTrackerPage`
// has the rules.
//
// A visitor's is the same with nothing that needs an account: nobody blocks
// them, and there is no copy to make.

import Foundation
import Observation

@MainActor @Observable public final class RemoteTrackerModel {
    public let uri: String
    /// Whose it is.
    public let did: String
    /// The bare space it is in.
    public let space: String?

    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let record: RemoteRecordModel
    @ObservationIgnored private let blocks: BlocksModel
    @ObservationIgnored private let names: PeopleNamesModel
    /// Whether a moderator hid it, or stopped showing its owner (web D-66).
    @ObservationIgnored private let taken: TakenDownModel
    @ObservationIgnored private let watch = SocialWatch()
    @ObservationIgnored private lazy var entries = RemoteEntriesReader(cx, uri: uri, did: did, space: space) { [weak self] in
        self?.readsEntries ?? false
    }

    public init(_ cx: SocialContext, uri: String) {
        self.cx = cx
        self.uri = uri
        let record = RemoteRecordModel(cx, uri: uri), did = record.at?.did ?? ""
        self.record = record
        self.did = did
        space = record.space
        blocks = BlocksModel(cx) { [store = cx.store] in BlockSet.asks(viewer: store.did, owner: did) ? store.did : nil }
        names = PeopleNamesModel(cx) { did.isEmpty ? [] : [did] }
        // Never asked of one in a space, which the index never sees.
        let asked = record.space == nil ? TakenDownModel.Asked(did: did, uris: [uri]) : .nothing
        taken = TakenDownModel(cx) { asked }
    }

    public func start() {
        guard !watch.isRunning else { return }
        // The group's name, for the way back and "Who can see it". An
        // Atmosphere Group's isn't in its space.
        watch.follow({ [weak self] in self.flatMap { me in me.cx.groups.group(ofSpace: me.group) == nil ? me.group : nil } }) { [weak self] group in
            guard let self, let group else { return }
            Task { [spaces = cx.spaces] in await spaces.loadLabel(group) }
        }
        record.start()
        blocks.start()
        taken.start()
        names.start()
        entries.start()
    }

    public func stop() {
        watch.stop()
        record.stop()
        blocks.stop()
        taken.stop()
        names.stop()
        entries.stop()
    }

    // MARK: What the page shows

    private var isSignedIn: Bool { cx.store.did?.isEmpty == false }
    /// Yours, on its public page or read back out of a group.
    public var isMine: Bool { isSignedIn && cx.store.did == did }
    /// By the store's own blocks, or the AppView's row until it has read them.
    private var youBlocked: Bool {
        !isMine && (cx.store.isBlocked(did) || (cx.store.ownGraph(.block, fresh: true) != .known && blocks.blockedBy(did).iBlocked))
    }
    private var eitherBlocked: Bool { !isMine && isSignedIn && blocks.both.contains(did) }

    public var person: PersonRef {
        let profile = names.person(did)
        return PersonRef(did: did, handle: profile.handle, name: profile.displayName.isEmpty ? nil : profile.displayName)
    }

    public var state: RemoteTrackerPage.State {
        RemoteTrackerPage.state(record.read, isMine: isMine, youBlocked: youBlocked, eitherBlocked: eitherBlocked, blocks: blocks.blockedBy(did),
                                taken: isMine ? .nothing : taken.state, person: person, inSpace: space != nil, online: cx.sync.online)
    }

    /// Whether what Try again reads is being read.
    public func isBusy(_ again: RemoteTrackerPage.Again) -> Bool {
        switch again {
        case .blocks: blocks.blockedBy(did).with(taken.state).busy
        case .record: record.isRetrying
        }
    }

    public func retry(_ again: RemoteTrackerPage.Again) {
        switch again {
        case .blocks:
            blocks.retry()
            taken.retry()
        case .record: record.retry()
        }
    }

    /// Unblock, on the page of someone you blocked.
    public func unblock() { blocks.unblock(did, who: Moderation.personWords(person)) }

    public func name(of tracker: TrackerRef) -> String { Analytics.truthyString(tracker.value["name"]) ?? "Untitled" }
    public func description(of tracker: TrackerRef) -> String? { Analytics.truthyString(tracker.value["description"]) }
    public var eyebrow: String { RemoteTrackerWords.eyebrow(person, signedOut: !isSignedIn) }

    /// What More may report; nil where there is no More: on your own, and
    /// signed out.
    public func reportTarget(_ tracker: TrackerRef) -> ReportTarget? {
        guard isSignedIn, !isMine else { return nil }
        let person = person
        return ReportTarget(type: ReportType.tracker.rawValue, did: did, uri: uri, collection: tracker.collection, handle: person.handle,
                            name: person.name, label: name(of: tracker))
    }

    /// What a moderator's items act on: the tracker; nil where there are
    /// none (your own, signed out, in a space).
    public func staffTarget(_ tracker: TrackerRef) -> ReportTarget? { space == nil ? reportTarget(tracker) : nil }

    /// What the page that stands in its place is of, once it is taken down.
    public var takenTarget: ReportTarget {
        let person = person
        return ReportTarget(type: ReportType.tracker.rawValue, did: did, uri: uri, handle: person.handle, name: person.name)
    }

    // MARK: Its tiles

    /// It has a metric it may show, and the block read says there is no block.
    private var readsEntries: Bool {
        let taken = taken.state
        guard let tracker = record.tracker, tracker.substrate != nil, blocks.blockedBy(did).with(taken).known, !taken.down, !youBlocked,
              !eitherBlocked else { return false }
        return hasTiles(tracker)
    }

    private func hasTiles(_ tracker: TrackerRef) -> Bool {
        TrackerMetrics.metricsOf(tracker).contains { FieldPrivacy.metricShownToOthers(tracker, $0) }
    }

    private struct TilesKey: Equatable {
        var tracker: TrackerRef, entries: [EntryRef]?, now: Date, viewer: UnitsViewer, locale: Locale
    }
    @ObservationIgnored private let tilesOnce = Memo<TilesKey, [MetricTile]>()

    /// One for each metric that reads nothing private; every one waits until
    /// the entries are read.
    public func tiles(of tracker: TrackerRef, now: Date) -> [MetricTile] {
        let key = TilesKey(tracker: tracker, entries: entries.status == .ready ? entries.entries : nil, now: now, viewer: cx.store.unitsViewer,
                           locale: cx.clock.locale)
        return tilesOnce.value(for: key) {
            TrackerPage.metricTiles(tracker, key.entries.map { FieldPrivacy.viewerRows(tracker, $0) }, now: now, cal: cx.clock.cal,
                                    locale: key.locale, hide: { !FieldPrivacy.metricShownToOthers(tracker, $0) }, viewer: key.viewer)
        }
    }

    /// Why the tiles have no figures; nil once they do.
    public var tilesHold: RemoteTrackerWords.TilesHold? {
        switch entries.status {
        case .idle, .ready: nil
        case .loading: .loading
        case .failed: .failed
        case .partial: .partial
        case .offline: .offline
        }
    }
    public var isRetryingTiles: Bool { entries.isRetrying }
    public func retryTiles() { entries.retry() }

    // MARK: About it

    public func goal(of tracker: TrackerRef, now: Date) -> String? {
        TrackerPage.goalRowWords(tracker, now: now, cal: cx.clock.cal, locale: cx.clock.locale, viewer: cx.store.unitsViewer)
    }

    /// The group it is in, when it is one of yours.
    public var group: String? { space.flatMap { space in cx.spaces.groups.first { $0.uri == space }?.uri } }
    /// nil until it is read, and for one with none.
    /// Which shared space it is in; nil for none.
    public var spaceKind: GroupKind? { cx.groups.kind(ofSpace: space) }

    public var groupName: String? { group.map { cx.spaces.groupName($0, cx.groups) }.flatMap { $0.isEmpty ? nil : $0 } }

    // MARK: Track this too

    public func copying(_ tracker: TrackerRef) -> RemoteTrackerPage.Copying {
        RemoteTrackerPage.copying(tracker, yours: cx.store.trackers, inYourGroup: group != nil, kind: spaceKind, own: cx.store.ownRecords, signedIn: isSignedIn)
    }

    /// Your copy, and the toast that said it was made.
    public struct Made: Sendable, Hashable {
        public var uri: String
        public var toast: Int
    }

    /// What has to be picked before `trackThisToo`; nil when nothing has: an
    /// ordinary tracker, one in a group's space, and while it only says why it
    /// waits. Nor with no room for another tracker (D-43), which
    /// `trackThisToo` then says.
    public func asking(_ tracker: TrackerRef) -> WhoCanSeeAsk? {
        guard space == nil, !cx.store.room.isFull, case .offer(_, nil, _) = copying(tracker) else { return nil }
        return WhoCanSeeAsk(TrackerPage.foreignCopy(tracker.value), name: name(of: tracker), starts: cx.store.defaultVisibility,
                            action: RemoteTrackerWords.trackThisToo)
    }

    /// Makes your own copy: the same setup, none of their entries, in the same
    /// group for one in a space. nil when it makes none, with a toast that says
    /// why while your trackers are still to be read.
    ///
    /// - Parameter answer: what `asking` came to.
    public func trackThisToo(_ tracker: TrackerRef, _ answer: WhoCanSeeAsk.Answer? = nil) -> Made? {
        guard case .offer(_, let waits, _) = copying(tracker), let substrate = tracker.substrate else { return nil }
        if let waits {
            cx.toasts.push(waits.toast)
            return nil
        }
        // No room for another past the free limit (D-43), and the store says so.
        guard cx.store.refuseFull() == nil else { return nil }
        var source = TrackerSource(raw: [:])
        source.uri = uri
        source.did = did
        guard let copy = cx.store.copyTracker(substrate, record: TrackerPage.foreignCopy(tracker.value), source: source,
                                              visibility: space == nil ? answer?.visibility : nil, heart: answer?.heart, space: space) else {
            cx.toasts.push(TrackThisToo.failed, .error, ttl: TrackThisToo.failedTTL)
            return nil
        }
        return Made(uri: copy.uri, toast: cx.toasts.push(RemoteTrackerWords.made(name(of: tracker)), .success, ttl: .seconds(3)))
    }
}
