// Your XP, level, title and badges (docs/ios/port/13-screens-social-you.md
// §10.2; `src/hooks/useLeveling.js`): worked out from this device's records at
// once and offline, and the AppView's total wherever it has one, since only it
// has seen the people you invited. You, Achievements, the leaderboard and the
// level watcher read this one.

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

    public init(_ cx: SocialContext) {
        self.cx = cx
        hours = HourTick(cx)
    }

    // MARK: On this device

    private struct Key: Equatable {
        var trackers: [RepoRecord], entries: [String: [RepoRecord]], folders: [RepoRecord]
        var challenges: Int, participations: Int, dashboards: Int, follows: Int, likes: Int, referrals: Int
        /// The streak badges are read at it.
        var today: String
    }
    @ObservationIgnored private let localOnce = Memo<Key, LevelingSummary>()
    @ObservationIgnored private let counted = Leveling.Memory()

    /// What the store's own records come to: the breakdown and the badges are
    /// always these.
    public var local: LevelingSummary {
        let store = cx.store, cal = cx.clock.cal, now = hours.now
        // The stored entries, not what Apple Health adds to a page (00 C-87).
        let key = Key(trackers: store.trackers, entries: store.entriesByTracker, folders: store.folders, challenges: store.challenges.count,
                      participations: store.participations.count, dashboards: store.dashboards.count, follows: store.follows.count,
                      likes: store.likes.count, referrals: referrals, today: cal.dayKey(now))
        return localOnce.value(for: key) {
            Leveling(cal: cal).derive(
                LevelingInput(trackers: key.trackers, entriesByTracker: key.entries, folders: key.folders, challenges: key.challenges,
                              participations: key.participations, dashboards: key.dashboards, follows: key.follows, likes: key.likes,
                              referrals: key.referrals), now: now, memory: counted)
        }
    }

    // MARK: What a screen reads

    private var remoteXp: Int? { remote.flatMap { $0.did == cx.store.did ? $0.xp : nil } }
    public var source: Source { remoteXp == nil ? .local : .appView }

    /// The local breakdown and badges under the total that counts.
    public var summary: LevelingSummary {
        var summary = local
        guard let remoteXp else { return summary }
        let total = Leveling.fromXp(remoteXp)
        (summary.xp, summary.level, summary.progress, summary.title) = (total.xp, total.level, total.progress, total.title)
        return summary
    }

    public var level: Int { summary.level }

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
        watch.follow({ [weak self] in self.map { Ask(did: $0.cx.store.did, xp: $0.local.xp) } }) { [weak self] in self?.readLevel($0?.did) }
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
        hours.stop()
    }

    private func readReferrals(_ did: String?) {
        guard let did else { return countReads.drop() }
        countReads.run(cx, { [referrals = cx.services.referrals] in await referrals.readReferralCount(did) }) { [weak self] count in
            // One that failed proves nothing against the last.
            if let count { self?.invited = (did, count) }
        }
    }

    private func readLevel(_ did: String?) {
        guard let did else { return xpReads.drop() }
        xpReads.run(cx, { [levels = cx.services.levels] in await levels.loadLevel(did) }) { [weak self] level in
            self?.remote = level.map { (did, $0.xp) }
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
