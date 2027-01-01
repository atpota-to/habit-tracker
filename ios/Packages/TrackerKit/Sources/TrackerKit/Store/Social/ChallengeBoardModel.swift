// A challenge's board, read and kept up (docs/ios/port/13-screens-social-you.md
// §7.3; `src/hooks/useChallengeBoard.js`, `useChallengeStandings.js`,
// `useSpaceLeaderboard.js`, `useGroups.js#useGroupBoard`,
// `useChallengePeople.js`): Groups' rows, Friends' cards, Home's rail and the
// challenge's page draw the same one. What each reading holds and how a board
// is put together are `ChallengeBoards`'.

import Foundation
import Observation

/// One challenge's board. Set `challenge` and `isActive` as they change; the
/// rest (whether you're in it, what you count it with, what you logged) is the
/// store's.
@MainActor @Observable public final class ChallengeBoardModel {
    public var challenge: RepoRecord?
    /// False reads nothing: a row for a challenge you aren't in.
    public var isActive: Bool

    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let atAGlance: Bool
    @ObservationIgnored private let standings: ChallengeStandingsModel
    @ObservationIgnored private let group: GroupBoardModel
    @ObservationIgnored private let blocks: BlocksModel
    @ObservationIgnored private let made = Memo<Made, ChallengeBoard>()

    /// A box, so that the models inside can ask what this one shows now.
    @MainActor private final class Asked { weak var model: ChallengeBoardModel? }

    /// - Parameter atAGlance: for a widget or Siri: your own standing without
    ///   the figures of Apple Health that show only in the app.
    public init(_ cx: SocialContext, challenge: RepoRecord? = nil, isActive: Bool = true, atAGlance: Bool = false) {
        self.cx = cx
        self.challenge = challenge
        self.isActive = isActive
        self.atAGlance = atAGlance
        let asked = Asked()
        standings = ChallengeStandingsModel(cx) { asked.model.flatMap { $0.isActive && !$0.isInGroup ? $0.challenge : nil } }
        group = GroupBoardModel(cx, atAGlance: atAGlance) { asked.model.flatMap { $0.isActive && $0.isInGroup ? $0.challenge : nil } }
        blocks = BlocksModel(cx) { asked.model.flatMap { $0.isActive && !$0.isInGroup && $0.challenge != nil ? cx.store.did : nil } }
        asked.model = self
    }

    public func start() {
        standings.start()
        group.start()
        blocks.start()
    }

    public func stop() {
        standings.stop()
        group.stop()
        blocks.stop()
    }

    /// Reads the board again: a Try again.
    public func retry() { isInGroup ? group.retry() : standings.retry() }

    private var isInGroup: Bool { challenge.map { SpaceURI.isSpace($0.uri) || $0.space != nil } ?? false }

    /// What an open board is put together from.
    private struct Made: Equatable {
        var challenge: RepoRecord
        var reading: ChallengeStandings.Reading
        var measure: Groups.BoardMeasure?
        var blocked: Set<String>
        var did: String?
        var place: GroupBoard.Place?
        /// Of the tracker you count it with, Apple Health's figures among them.
        var entries: [RepoRecord]?
        var joined: Bool
        var day: String
        var viewer: UnitsViewer
    }

    public var board: ChallengeBoard {
        guard let challenge else { return ChallengeBoard(kind: .own) }
        let (store, clock) = (cx.store, cx.clock)
        let place = GroupBoard.place(in: challenge.uri, store)
        if isInGroup { return .group(group.reading, ranked: group.ranked, status: group.ownStatus) }
        let now = clock.now(), did = store.did
        let joined = store.participation(forChallenge: challenge.uri) != nil
        let key = Made(challenge: challenge, reading: standings.reading, measure: standings.measure, blocked: blocks.both, did: did,
                       place: place, entries: place?.standingEntries(store, atAGlance: atAGlance), joined: joined,
                       day: clock.cal.dayKey(now), viewer: store.unitsViewer)
        return made.value(for: key) {
            .open(challenge.challenge, key.reading, measure: key.measure, blocked: key.blocked, myDid: did, joined: joined,
                  counted: !Groups.notInvited(challenge, viewerDid: did),
                  status: store.challengeSelfProgress(challenge, atAGlance: atAGlance), entries: key.entries, now: now, cal: clock.cal)
        }
    }
}

extension GroupBoard {
    /// Your place in a challenge as the store has it, whether or not it has
    /// finished loading.
    @MainActor static func place(in uri: String, _ store: TrackerStore) -> Place? {
        guard let did = store.did, !did.isEmpty else { return nil }
        guard let participation = store.participation(forChallenge: uri) else { return .out(did: did) }
        let tracker = Analytics.truthyString(participation.value["tracker"]).flatMap { store.tracker(byUri: $0) }
        return .in(Mine(did: did, participation: participation, tracker: tracker, entries: tracker.map { store.entries(for: $0.uri) } ?? []))
    }
}

private extension GroupBoard.Place {
    /// What your own progress counts, which moves when only Apple Health's
    /// figures do; nil with no tracker.
    @MainActor func standingEntries(_ store: TrackerStore, atAGlance: Bool) -> [RepoRecord]? {
        guard case .in(let mine) = self, let tracker = mine.tracker else { return nil }
        return store.standingEntries(for: tracker.uri, atAGlance: atAGlance)
    }
}

// MARK: - Everyone's standings

/// A public challenge's standings, off the AppView (`useChallengeStandings.js`).
@MainActor @Observable public final class ChallengeStandingsModel {
    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let challenge: @MainActor () -> RepoRecord?
    @ObservationIgnored private let watch = SocialWatch()
    @ObservationIgnored private let reads = LatestRead()
    private var held = ChallengeStandings.Reading()
    /// Whose standings `held` are.
    private var heldFor: Subject?
    private var tries = 0

    private struct Subject: Hashable { var did: String?, uri: String }
    private struct Ask: Equatable { var subject: Subject, tries: Int }

    /// - Parameter challenge: the one to read; nil reads nothing.
    public init(_ cx: SocialContext, challenge: @escaping @MainActor () -> RepoRecord?) {
        self.cx = cx
        self.challenge = challenge
    }

    private var subject: Subject? {
        guard measure != nil, let uri = challenge()?.uri else { return nil }
        return Subject(did: cx.store.did, uri: uri)
    }

    /// What the board counts; nil when it isn't read.
    public var measure: Groups.BoardMeasure? {
        ChallengeStandings.reads(challenge(), configured: cx.services.challenges.readsConfigured)
    }

    /// Everyone on it, with nobody left out for a block.
    public var reading: ChallengeStandings.Reading {
        let subject = subject
        if let subject, subject == heldFor { return held }
        // Nobody's yet: one that is read is on its way.
        var reading = ChallengeStandings.Reading()
        if subject != nil { reading.begin() }
        return reading
    }

    public func start() {
        guard !watch.isRunning else { return }
        watch.follow({ [weak self] in self.flatMap { it in it.subject.map { Ask(subject: $0, tries: it.tries) } } }) { [weak self] ask in
            self?.read(ask?.subject)
        }
        watch.whenBackOnline(cx.sync) { [weak self] in
            if self?.reading.readsAgain(online: true) == true { self?.retry() }
        }
    }

    public func stop() {
        watch.stop()
        reads.drop()
    }

    public func retry() { tries += 1 }

    private func read(_ subject: Subject?) {
        guard let subject, let challenge = challenge() else {
            reads.drop()
            return
        }
        if heldFor != subject {
            heldFor = subject
            held = ChallengeStandings.Reading()
        }
        held.begin()
        let ticket = cx.ticket
        reads.run(cx, { [cx, held] in
            var reading = held
            let answer = await cx.services.challenges.loadChallengeStandings(
                subject.uri, viewerDid: subject.did, least: Groups.rankOrder(challenge.challenge) == .asc)
            guard answer.answered, !answer.rows.isEmpty else {
                reading.land([], answered: answer.answered, failed: answer.failed)
                return reading
            }
            if cx.holds(ticket) { cx.appView.markLive() }
            let profiles = await cx.services.bsky.getProfiles(answer.rows.map(\.participantDid))
            reading.land(ChallengeStandings.people(answer.rows, profiles: profiles, challenge.challenge), of: answer.of, place: answer.place,
                         answered: true, failed: false)
            return reading
        }) { [weak self] reading in
            self?.held = reading
        }
    }
}

// MARK: - How many are in it

/// How many people are in a public challenge (`useChallengePeople.js`): the
/// count its page's head prints before anyone has logged for it.
@MainActor @Observable public final class ChallengePeopleModel {
    public var challenge: RepoRecord?
    public var isEnabled: Bool

    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let watch = SocialWatch()
    @ObservationIgnored private let reads = LatestRead()
    private var reading = ChallengePeople.Reading()
    private var tries = 0

    private struct Ask: Equatable { var uri: String, did: String?, tries: Int }

    public init(_ cx: SocialContext, challenge: RepoRecord? = nil, isEnabled: Bool = true) {
        self.cx = cx
        self.challenge = challenge
        self.isEnabled = isEnabled
    }

    private var isOn: Bool {
        ChallengePeople.reads(challenge, enabled: isEnabled, configured: cx.services.challenges.readsConfigured)
    }

    /// Unknown until the AppView answered; a 0 means nobody only once it has
    /// been seen live.
    public var count: ChallengePeople.Reading.Count { reading.of(challenge?.uri, on: isOn) }

    public func start() {
        guard !watch.isRunning else { return }
        watch.follow({ [weak self] () -> Ask? in
            guard let self, isOn, let uri = challenge?.uri else { return nil }
            return Ask(uri: uri, did: cx.store.did, tries: tries)
        }) { [weak self] ask in
            guard let self else { return }
            guard let uri = ask?.uri else { return reads.drop() }
            reads.run(cx, proof: { ChallengePeople.marksLive($0.count) }, { [cx] in
                await cx.services.challenges.countChallengePeople(uri)
            }) { [weak self] answer in
                self?.reading.land(uri, count: answer.count, answered: answer.answered, failed: answer.failed)
            }
        }
        watch.whenBackOnline(cx.sync) { [weak self] in
            if self?.count.failed == true { self?.retry() }
        }
    }

    public func stop() {
        watch.stop()
        reads.drop()
    }

    public func retry() { tries += 1 }
}

// MARK: - A private group's board

/// A group challenge's board, put together from its members' repos
/// (`useSpaceLeaderboard.js`): it works without an AppView. Your own row is
/// this device's once the store has loaded, and the others' are read again once
/// your writes are up.
@MainActor @Observable public final class GroupBoardModel {
    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let atAGlance: Bool
    @ObservationIgnored private let challenge: @MainActor () -> RepoRecord?
    @ObservationIgnored private let watch = SocialWatch()
    @ObservationIgnored private let reads = LatestRead()
    @ObservationIgnored private var settling: StoreTimer?
    @ObservationIgnored private let scored = Memo<Scored, [RankedRow]>()
    @ObservationIgnored private let progress = Memo<Own, GoalStatus?>()
    private var held = GroupBoard.Reading()
    /// Whose board `held` is.
    private var heldFor: Subject?
    /// Up by one at each landing: a cheap stand-in for the field in a key.
    private var landed = 0
    private var tries = 0

    private struct Subject: Hashable { var did: String?, uri: String, space: String, substrate: String }
    private struct Ask: Equatable { var subject: Subject, tries: Int }

    /// - Parameters:
    ///   - atAGlance: as `ChallengeBoardModel`'s.
    ///   - challenge: one in a group's space; nil reads nothing.
    public init(_ cx: SocialContext, atAGlance: Bool = false, challenge: @escaping @MainActor () -> RepoRecord?) {
        self.cx = cx
        self.atAGlance = atAGlance
        self.challenge = challenge
    }

    private var subject: Subject? {
        guard let it = challenge(), !it.uri.isEmpty, let space = it.space ?? SpaceURI.spaceOf(it.uri), let did = cx.store.did else { return nil }
        return Subject(did: did, uri: it.uri, space: space, substrate: it.value["substrate"]?.stringValue ?? "")
    }

    public var reading: GroupBoard.Reading { heldFor == subject ? held : GroupBoard.Reading() }

    /// Whose word your own place is: this device's once the store has loaded.
    private var place: GroupBoard.Place {
        guard cx.store.status == .ready, let uri = challenge()?.uri else { return .field }
        return GroupBoard.place(in: uri, cx.store) ?? .field
    }

    private struct Scored: Equatable {
        var challenge: RepoRecord, landed: Int, place: GroupBoard.Place, day: String, viewer: UnitsViewer
    }
    private struct Own: Equatable {
        var challenge: RepoRecord, place: GroupBoard.Place?, entries: [RepoRecord]?, day: String, viewer: UnitsViewer
    }

    /// Everyone in it by the challenge's rule, you marked.
    public var ranked: [RankedRow] {
        guard let challenge = challenge(), let field = reading.field else { return [] }
        let now = cx.clock.now()
        let key = Scored(challenge: challenge, landed: landed, place: place, day: cx.clock.cal.dayKey(now), viewer: cx.store.unitsViewer)
        return scored.value(for: key) {
            GroupBoard.ranked(field, challenge, place: key.place, myDid: cx.store.did, now: now,
                              engine: GoalEngine(cal: cx.clock.cal, viewer: key.viewer))
        }
    }

    /// Your own progress in it.
    var ownStatus: GoalStatus? {
        guard let challenge = challenge() else { return nil }
        let place = GroupBoard.place(in: challenge.uri, cx.store)
        let key = Own(challenge: challenge, place: place, entries: place?.standingEntries(cx.store, atAGlance: atAGlance),
                      day: cx.clock.cal.dayKey(cx.clock.now()), viewer: cx.store.unitsViewer)
        return progress.value(for: key) { cx.store.challengeSelfProgress(challenge, atAGlance: atAGlance) }
    }

    private struct Settle: Equatable {
        var subject: Subject?, signature: String, online: Bool, pending: Int, syncing: Bool
    }

    public func start() {
        guard !watch.isRunning else { return }
        watch.follow({ [weak self] in self.flatMap { it in it.subject.map { Ask(subject: $0, tries: it.tries) } } }) { [weak self] ask in
            self?.read(ask?.subject)
        }
        watch.follow({ [weak self] () -> Settle? in
            guard let self else { return nil }
            let sync = cx.sync
            return Settle(subject: subject, signature: place.signature, online: sync.online, pending: sync.pending, syncing: sync.syncing)
        }) { [weak self] now in
            guard let self, let now else { return }
            settling?.cancel()
            settling = nil
            guard now.subject != nil, heldFor == now.subject,
                  held.wantsAgain(place, online: now.online, pending: now.pending, syncing: now.syncing) else { return }
            settling = cx.timers.after(GroupBoard.settle) { [weak self] in self?.retry() }
        }
    }

    public func stop() {
        watch.stop()
        reads.drop()
        settling?.cancel()
        settling = nil
    }

    public func retry() { tries += 1 }

    private func read(_ subject: Subject?) {
        guard let subject else {
            reads.drop()
            heldFor = nil
            return
        }
        if heldFor != subject {
            heldFor = subject
            held = GroupBoard.Reading()
        }
        held.begin(place)
        reads.run(cx, { [cx] in
            try? await cx.caches.spaceFieldShare.load(space: subject.space, substrate: subject.substrate, did: subject.did)
        }) { [weak self] field in
            guard let self else { return }
            if let field { held.land(field) } else { held.fail() }
            landed += 1
        }
    }
}
