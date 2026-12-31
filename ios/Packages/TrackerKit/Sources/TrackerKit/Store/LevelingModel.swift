// Your XP, level, title and badges (docs/ios/port/13-screens-social-you.md
// §10.2; `src/hooks/useLeveling.js`): worked out from this device's records at
// once, so a log counts as soon as it is made, and offline too. The AppView's
// total is a moment behind that log and never has what a private space holds,
// so it counts only where it is the higher (`Leveling.own`). You,
// Achievements, the leaderboard and the level watcher read this one.

import Foundation
import Observation

@MainActor @Observable public final class LevelingModel {
    public enum Source: String, Sendable { case appView = "appview", local }

    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let watch = SocialWatch()
    @ObservationIgnored private let countReads = LatestRead()
    @ObservationIgnored private let xpReads = LatestRead()
    @ObservationIgnored private let hours: HourTick
    private var invited: (did: String, count: Int)?
    private var remote: (did: String, xp: Int)?
    /// The AppView is asked again this long after an answer higher than this
    /// device's count: it hears of a deleted record a moment after the device.
    static let recheck: Duration = .seconds(5)
    @ObservationIgnored private var again: StoreTimer?

    public init(_ cx: SocialContext) {
        self.cx = cx
        hours = HourTick(cx)
    }

    // MARK: On this device

    private struct Key: Equatable {
        var trackers: [RepoRecord], entries: [String: [RepoRecord]], folders: [RepoRecord]
        var challenges: Int, participations: Int, dashboards: Int, follows: Int, likes: Int, referrals: Int
        var spaceChallenges: Int, spaceParticipations: Int
        var checkins: RepoRecord?, occurrences: [RepoRecord]
        /// The streak badges are read at it.
        var today: String
    }
    @ObservationIgnored private let localOnce = Memo<Key, LevelingSummary>()
    @ObservationIgnored private let counted = Leveling.Memory()

    /// What the store's own records come to: the breakdown and the badges are
    /// always these.
    public var local: LevelingSummary {
        let (key, now) = held
        return localOnce.value(for: key) { Leveling(cal: cx.clock.cal).derive(Self.input(key), now: now, memory: counted) }
    }

    private var held: (key: Key, now: Date) {
        let store = cx.store, cal = cx.clock.cal, now = hours.now
        func inSpaces(_ records: [RepoRecord]) -> Int { records.count { SpaceURI.isSpace($0.uri) } }
        // The stored entries, not what Apple Health adds to a page (00 C-87).
        let key = Key(trackers: store.trackers, entries: store.entriesByTracker, folders: store.folders, challenges: store.challenges.count,
                      participations: store.participations.count, dashboards: store.dashboards.count, follows: store.follows.count,
                      likes: store.likes.count, referrals: referrals, spaceChallenges: inSpaces(store.challenges),
                      spaceParticipations: inSpaces(store.participations), checkins: store.checkins, occurrences: store.checkinRecords,
                      today: cal.dayKey(now))
        return (key, now)
    }

    private static func input(_ key: Key) -> LevelingInput {
        LevelingInput(trackers: key.trackers, entriesByTracker: key.entries, folders: key.folders, challenges: key.challenges,
                      participations: key.participations, dashboards: key.dashboards, follows: key.follows, likes: key.likes,
                      referrals: key.referrals, checkins: key.checkins?.checkins, occurrences: key.occurrences.map(OccurrenceRecord.init),
                      spaceChallenges: key.spaceChallenges, spaceParticipations: key.spaceParticipations)
    }

    private struct Earned: Equatable { var key: Key, answers: Leveling.CheckinAnswers }
    @ObservationIgnored private let earnedOnce = Memo<Earned, Int>()

    /// What a check-in's answers earned, for its summary: "36 XP", "140 to
    /// level 8"; nil when they earned nothing.
    public func earned(by checkin: CheckinSummary, locale: Locale) -> EarnedWords? {
        let earned = Earned(key: held.key, answers: checkin.answers)
        let xp = earnedOnce.value(for: earned) { Leveling(cal: cx.clock.cal).checkinXp(Self.input(earned.key), earned.answers) }
        return YouSettings.earnedWords(xp, summary, locale: locale)
    }

    // MARK: What a screen reads

    private var remoteXp: Int? { remote.flatMap { $0.did == cx.store.did ? $0.xp : nil } }
    /// Whose public total counts: the AppView's only when it is the higher.
    public var source: Source { remoteXp ?? 0 > local.publicXp ? .appView : .local }

    /// The local breakdown and badges under the total that counts.
    public var summary: LevelingSummary { Leveling.own(local, remote: remoteXp) }

    public var level: Int { summary.level }
    /// The level other people see (`LevelClaim`).
    public var publicLevel: Int { summary.publicLevel }

    /// People you invited, as the AppView counts them; 0 while it can't say.
    public var referrals: Int { invited.flatMap { $0.did == cx.store.did ? $0.count : nil } ?? 0 }
    public var referralPerks: ReferralPerks { ReferralLadder.perks(referrals) }

    public var equippedBadge: String { Analytics.truthyString(cx.store.progress?.value["equippedBadge"]) ?? "" }
    /// The level this account has been told of; nil before the first.
    public var claimedLevel: Int? { cx.store.progress.flatMap { ProgressValue(raw: $0.value).claimedLevel } }
    public var hasProgressRecord: Bool { cx.store.progress != nil }
    public var status: LoadStatus { cx.store.status }

    // MARK: Reading

    private struct Ask: Equatable { var did: String?, xp: Int }

    public func start() {
        guard !watch.isRunning else { return }
        hours.start()
        guard cx.services.levels.isConfigured else {
            // Nothing to ask: the watch only marks it as started.
            return watch.follow({ 0 }) { _ in }
        }
        watch.follow({ [weak self] in self?.cx.store.did }) { [weak self] in self?.readReferrals($0) }
        // Again as the records score more: the AppView counts them as they arrive.
        watch.follow({ [weak self] in self.map { Ask(did: $0.cx.store.did, xp: $0.local.publicXp) } }) { [weak self] in self?.readLevel($0?.did) }
        watch.whenBackOnline(cx.sync) { [weak self] in
            guard let self else { return }
            readReferrals(cx.store.did)
            readLevel(cx.store.did)
        }
    }

    public func stop() {
        watch.stop()
        countReads.drop()
        xpReads.drop()
        again?.cancel()
        again = nil
        hours.stop()
    }

    private func readReferrals(_ did: String?) {
        guard let did else { return countReads.drop() }
        countReads.run(cx, { [referrals = cx.services.referrals] in await referrals.readReferralCount(did) }) { [weak self] count in
            // One that failed proves nothing against the last.
            if let count { self?.invited = (did, count) }
        }
    }

    private func readLevel(_ did: String?, isLast: Bool = false) {
        again?.cancel()
        again = nil
        guard let did else { return xpReads.drop() }
        xpReads.run(cx, { [levels = cx.services.levels] in await levels.loadLevel(did) }) { [weak self] level in
            guard let self else { return }
            remote = level.map { (did, $0.xp) }
            guard !isLast, source == .appView else { return }
            again = cx.timers.after(Self.recheck) { [weak self] in self?.readLevel(self?.cx.store.did, isLast: true) }
        }
    }
}

/// The time, moved on at each hour while something reads it: a day turns and
/// a check-in's night closes with nobody touching the app.
@MainActor @Observable final class HourTick {
    @ObservationIgnored private let clock: any StoreClock
    @ObservationIgnored private let timers: any StoreTimers
    @ObservationIgnored private var next: StoreTimer?
    private var ticks = 0

    init(_ cx: SocialContext) {
        clock = cx.clock
        timers = cx.timers
    }

    var now: Date {
        _ = ticks
        return clock.now()
    }

    func start() {
        guard next == nil else { return }
        let hour = 3_600_000, left = hour - JSEpoch.ms(clock.now()) % hour
        next = timers.after(.milliseconds(left)) { [weak self] in
            self?.next = nil
            self?.ticks += 1
            self?.start()
        }
    }

    func stop() {
        next?.cancel()
        next = nil
    }
}

/// Your check-in streak for the level card (`useYouStreak.js`): the longest
/// current one across your check-ins, with this device's times saying when a
/// night's is over.
@MainActor @Observable public final class YouStreakModel {
    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let hours: HourTick

    private struct Key: Equatable {
        var checkins: JSONObject?, records: [RepoRecord], devices: [String: CheckinDevice], hour: Int
    }
    @ObservationIgnored private let once = Memo<Key, YourStreak?>()

    public init(_ cx: SocialContext) {
        self.cx = cx
        hours = HourTick(cx)
    }

    public func start() { hours.start() }
    public func stop() { hours.stop() }

    /// nil with none.
    public var streak: YourStreak? {
        let store = cx.store, now = hours.now, checkins = store.checkins
        let ids = Set((checkins?.checkins.checkins ?? []).compactMap(\.id))
        let key = Key(checkins: checkins?.value, records: store.checkinRecords,
                      devices: Dictionary(uniqueKeysWithValues: ids.map { ($0, store.device.settings(for: $0)) }), hour: JSEpoch.ms(now) / 3_600_000)
        return once.value(for: key) {
            YouSettings.yourStreak(checkins?.checkins, records: key.records.map(OccurrenceRecord.init), now: now, devices: .map(key.devices),
                                   model: CheckinModel(cal: cx.clock.cal))
        }
    }
}
