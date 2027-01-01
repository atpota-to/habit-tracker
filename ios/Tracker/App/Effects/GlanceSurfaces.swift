// Everything of the account that shows outside the app (docs/ios/port/
// 21-appintents-siri.md §3.5, §6.4, §9, §11.2, §12; 02-store.md §3.10, the
// account-change hub's third row; C-73, C-222): the widgets and the controls,
// Spotlight, the phrases Siri knows, what was donated, and the clock's Live
// Activity. All of it is the account you're in, and goes with it.

import AppIntents
import CoreSpotlight
import Foundation
import Observation
import TrackerIntents
import TrackerKit
import WidgetKit

/// The system's side. A test, or a sample account, stands in for it.
@MainActor struct GlanceSystem {
    /// Draws these kinds again; nil is every widget and control there is.
    var reload: @MainActor (_ kinds: [String]?) -> Void
    var index: @MainActor (_ trackers: [TrackerSnapshot]) async -> Void
    var unindex: @MainActor (_ ids: [String]) async -> Void
    /// The phrases with a tracker's or a check-in's name in them.
    var updateShortcuts: @MainActor () -> Void
    /// The areas' names, in Settings under Focus.
    var updateFocus: @MainActor () -> Void
    var donate: @MainActor (_ intent: any AppIntent) -> Void
    /// Is Siri there to offer anything?
    var offersTips = false
    /// Every one: only the account you're in is ever donated.
    var deleteDonations: @MainActor () async -> Void
    var mirrorClock: @MainActor (_ clock: RunningClockSnapshot?) -> Void
    var showClock: @MainActor (_ clock: RunningClockSnapshot?, _ did: String?) async -> Void
    var endClock: @MainActor (_ did: String) async -> Void
    /// Is a challenge's widget placed?
    var showsChallenge: @MainActor () async -> Bool

    /// Nothing shows anywhere.
    init() {
        reload = { _ in }
        index = { _ in }
        unindex = { _ in }
        updateShortcuts = {}
        updateFocus = {}
        donate = { _ in }
        deleteDonations = {}
        mirrorClock = { _ in }
        showClock = { _, _ in }
        endClock = { _ in }
        showsChallenge = { false }
    }

    static var live: GlanceSystem {
        var system = GlanceSystem()
        system.reload = { kinds in
            // What Siri has up is today's too.
            TodaySnippetIntent.reload()
            guard let kinds else {
                WidgetCenter.shared.reloadAllTimelines()
                ControlCenter.shared.reloadAllControls()
                return
            }
            for kind in kinds {
                if kind.contains(".control.") { ControlCenter.shared.reloadControls(ofKind: kind) } else { WidgetCenter.shared.reloadTimelines(ofKind: kind) }
            }
        }
        system.index = { trackers in
            do { try await TrackerSpotlight.index(trackers) } catch { log(error) }
        }
        system.unindex = { ids in
            do { try await TrackerSpotlight.remove(ids: ids) } catch { log(error) }
        }
        system.updateShortcuts = { TrackerShortcuts.updateAppShortcutParameters() }
        system.updateFocus = { TrackerFocusFilter.invalidateFocusFilterAppContext() }
        system.donate = { intent in _ = intent.donate() }
        system.offersTips = true
        system.deleteDonations = { await forgetDonations() }
        system.mirrorClock = { SharedClockMirror.write($0) }
        system.showClock = { await TimerActivityController.shared.reconcile(with: $0, accountDID: $1) }
        system.endClock = { await TimerActivityController.shared.end(accountDID: $0) }
        system.showsChallenge = {
            let placed = try? await WidgetCenter.shared.currentConfigurations()
            return placed?.contains { $0.kind == WidgetKinds.challenge } ?? false
        }
        return system
    }

    @concurrent private nonisolated static func forgetDonations() async {
        for type in [LogValueIntent.self, MarkHabitDoneIntent.self, RateMoodIntent.self, StartTimerIntent.self, StopTimerIntent.self,
                     AddNoteIntent.self, LogWorkoutIntent.self, LogRowIntent.self] as [any AppIntent.Type] {
            _ = try? await IntentDonationManager.shared.deleteDonations(matching: .intentType(type))
        }
    }

    private static func log(_ error: any Error) {
        LogSink.system("spotlight")(.error, "The trackers weren't indexed: \(error.localizedDescription)")
    }
}

@MainActor final class GlanceSurfaces: AccountChangeHandler {
    private let store: TrackerStore
    private let clock: any StoreClock
    private let system: GlanceSystem
    private let standing: GlanceChallenge
    private var writer: WidgetSnapshotWriter?
    /// The account whose leaving this has been told of.
    private var left: String?

    /// - Parameter file: `StoreFiles.widgetSnapshot`.
    init(_ social: SocialContext, clock: any StoreClock, file: URL, system: GlanceSystem, pause: Duration = .seconds(1)) {
        store = social.store
        self.clock = clock
        self.system = system
        standing = GlanceChallenge(social)
        writer = WidgetSnapshotWriter(store: store, clock: clock, file: file, pause: pause,
                                      challenge: { [standing] in standing.snapshot(now: clock.now(), last: $0) },
                                      didWrite: { [weak self] in self?.changed($0, from: $1) })
    }

    /// Called once whose app it is is known.
    func follow() { writer?.follow() }

    /// Writes the file and the clock now, for a widget or a control about to be
    /// drawn from them.
    func flush() {
        writer?.write()
        if knowsClock { system.mirrorClock(store.clockSnapshot) }
    }

    /// The clock the store has, wherever it was started: mirrored for the
    /// controls, and on the Lock Screen.
    func clockChanged() async {
        guard knowsClock else { return }
        let clock = store.clockSnapshot
        system.mirrorClock(clock)
        await system.showClock(clock, store.did)
    }

    /// Before the account has been read, whether a clock runs isn't known, and
    /// one whose tracker isn't here to name runs all the same.
    private var knowsClock: Bool {
        guard let did = store.did else { return true }
        return did != left && store.trackersReady && (store.clockSnapshot != nil || store.runningTimer == nil)
    }

    /// The app is in front: the day may be another one.
    func becameActive() {
        writer?.write()
        readStanding()
    }

    /// The standings are read off the network, so only for a widget that shows
    /// them.
    private func readStanding() {
        Task { if await system.showsChallenge(), store.did != nil, store.did != left { standing.start() } }
    }

    /// The app may be stopped from here on.
    func enteredBackground() {
        writer?.write()
        standing.stop()
    }

    /// The file says something new: what draws from it is drawn again, and what
    /// is named in it is known by its new name.
    private func changed(_ next: WidgetSnapshot, from last: WidgetSnapshot?) {
        guard next.did == last?.did else {
            system.reload(nil)
            // Left while the app was closed, so nothing here was told.
            if let last, let did = last.did, did != left {
                Task { await forget(did, last.trackers.map(\.id)) }
            }
            return named(next, from: nil)
        }
        system.reload([WidgetKinds.today, WidgetKinds.nextCheckin, WidgetKinds.challenge, WidgetKinds.tracker, WidgetKinds.quickLog,
                       WidgetKinds.markDoneControl]
            + (next.trackers == last?.trackers ? [] : [WidgetKinds.timerControl])
            + (next.checkins == last?.checkins ? [] : [WidgetKinds.startCheckinControl]))
        named(next, from: last)
    }

    private func named(_ next: WidgetSnapshot, from last: WidgetSnapshot?) {
        guard next.did != nil else { return }
        if next.trackers != last?.trackers || next.checkins != last?.checkins { system.updateShortcuts() }
        if next.folders != last?.folders { system.updateFocus() }
        guard next.trackers != last?.trackers else { return }
        let known = Set(last?.trackers ?? []), kept = Set(next.trackers.map(\.id))
        let fresh = next.trackers.filter { !known.contains($0) }, gone = known.map(\.id).filter { !kept.contains($0) }.sorted()
        let system = system
        inTurn {
            await system.unindex(gone)
            await system.index(fresh)
        }
    }

    /// Spotlight is told of one change after another, never two at once.
    private var last: Task<Void, Never>?

    @discardableResult private func inTurn(_ work: @escaping @MainActor () async -> Void) -> Task<Void, Never> {
        let before = last
        let next = Task {
            await before?.value
            await work()
        }
        last = next
        return next
    }

    // MARK: The account changing

    func leaving(_ did: String, _ why: StoreSignOut.Leaving) async {
        // One that was being deleted has been bound to nothing for a while: the
        // widgets' file still names what Spotlight has of it.
        let shown = why.isErased ? writer?.shown(of: did) : nil
        guard why.isInUse || shown != nil else { return await system.endClock(did) }
        if why.isInUse {
            left = did
            standing.stop()
        }
        await forget(did, Array(Set(store.did == did ? store.trackers.map(\.uri) : []).union(shown ?? [])).sorted())
        if why.isInUse { system.mirrorClock(nil) }
        writer?.clear(did)
    }

    func stillHolds(_ did: String) async -> Bool { writer?.shown(of: did) != nil }

    func arrived(_ did: String) async {
        bound()
        await clockChanged()
    }

    /// The stores hold an account again: at launch, a sign-in, or a change of
    /// one.
    func bound() {
        left = nil
        writer?.arrived()
        readStanding()
    }

    private func forget(_ did: String, _ ids: [String]) async {
        let system = system
        await inTurn { await system.unindex(ids) }.value
        await system.deleteDonations()
        await system.endClock(did)
    }
}

/// The challenge you're in that ends soonest, for its widget: read as Home's
/// rail reads it, off the network only while one is placed.
@MainActor final class GlanceChallenge {
    private let social: SocialContext
    private let joined: JoinedChallengeModel
    private let board: ChallengeBoardModel
    private var isOn = false

    init(_ social: SocialContext) {
        self.social = social
        joined = JoinedChallengeModel(social)
        board = ChallengeBoardModel(social, atAGlance: true)
    }

    func start() {
        guard !isOn else { return }
        isOn = true
        joined.start()
        board.start()
    }

    func stop() {
        guard isOn else { return }
        isOn = false
        joined.stop()
        board.stop()
    }

    /// nil when you are in none, and for one counted with a tracker whose
    /// figures show only in the app. One not known here yet stays as it was
    /// `last`.
    func snapshot(now: Date, last: ChallengeStandingSnapshot?) -> ChallengeStandingSnapshot? {
        let store = social.store, clock = social.clock
        if let last, joined.awaits(last.challenge.id), let mine = store.participation(forChallenge: last.challenge.id) {
            return mayShow(self.tracker(in: mine)) ? last : nil
        }
        guard let picked = joined.picked(now: now) else { return nil }
        let tracker = self.tracker(in: picked.participation)
        guard mayShow(tracker) else { return nil }
        if board.challenge?.uri != picked.challenge.uri { board.challenge = picked.challenge }
        return ChallengeStandingSnapshot(picked.challenge, board: board.board, tracker: tracker, last: last, now: now,
                                         words: DateWords(locale: clock.locale, cal: clock.cal), viewer: store.unitsViewer)
    }

    private func tracker(in participation: ParticipantRef) -> TrackerRef? {
        participation.value["tracker"]?.stringValue.flatMap(social.store.tracker(byUri:))
    }

    private func mayShow(_ tracker: TrackerRef?) -> Bool { tracker.map { !social.store.trackerSnapshot($0).figuresInApp } ?? true }
}
