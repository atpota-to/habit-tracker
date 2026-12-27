// Home (docs/ios/port/11-screens-home-checkin.md §3; `src/screens/home/
// Home.jsx`; D1, D1b, DD1): the next check-in, what is still to come, today and
// this week. One column on a phone; on iPad the day beside a rail with your
// friends and the challenge you're in.
//
// What it says is `HomeDay`'s, worked out afresh each minute and whenever the
// account changes; what it reads of other people is `HomeViewModel`'s.

import SwiftUI
import TrackerKit

struct HomeView: View {
    @Environment(\.social) private var social
    @Environment(LoadErrorCenter.self) private var loadErrors

    var body: some View {
        if let social { HomeScreen(social: social, loadErrors: loadErrors) }
    }
}

private struct HomeScreen: View {
    @State private var model: HomeViewModel
    @Environment(\.storeClock) private var clock
    @Environment(AppRouter.self) private var router

    init(social: SocialContext, loadErrors: LoadErrorCenter) {
        _model = State(initialValue: HomeViewModel(social, loadErrors: loadErrors))
    }

    var body: some View {
        TimelineView(.everyMinute) { _ in HomePage(now: clock.now(), model: model) }
            .onAppear { model.appear() }
            .onDisappear { model.disappear() }
            // A flow covers Home without taking it away.
            .onChange(of: router.flow == nil) { _, isBack in if isBack { model.beginVisit() } }
    }
}

private struct HomePage: View {
    let now: Date
    let model: HomeViewModel
    @Environment(\.layoutMode) private var layout
    @Environment(\.storeClock) private var clock
    @Environment(AppRouter.self) private var router
    @Environment(TrackerStore.self) private var store
    @Environment(CheckinDeviceStore.self) private var device
    @Environment(HealthDeviceStore.self) private var health: HealthDeviceStore?
    @Environment(ReminderCenter.self) private var reminders
    @Environment(SyncStatus.self) private var sync
    @Environment(FocusArea.self) private var focus: FocusArea?
    @State private var kept = KeptDay()

    var body: some View {
        let counts = HomeCounts(store.trackers)
        let stage = HomeStage(status: store.status, counts: counts, loadedBefore: store.loadedAt != nil || store.checkinsKnown,
                              online: sync.online)
        ScrollView {
            HomeFrame(now: now) {
                switch layout {
                case .phone: phone(stage, counts)
                case .desktop: pad(stage, counts)
                }
            } actions: {
                HomeActions()
            }
        }
        .background(layout == .phone ? Palette.page : Palette.canvas)
        .pullsToRefresh { await store.refresh() }
    }

    private func day(_ layout: HomeDay.Layout) -> HomeDay {
        kept.day(layout, inFront: router.selectedTab == .home) {
            HomeFacts(store: store, device: device, reminding: reminders.reminding, health: health, focus: focus, now: now, clock: clock)
        }
    }

    /// One column: the day, then your friends' (D1, D1b).
    private func phone(_ stage: HomeStage, _ counts: HomeCounts) -> some View {
        HomeColumn {
            if stage == .day {
                let day = self.day(.phone)
                HomeCheckinsSection(checkins: day.checkins)
                if day.checkins.hero == nil {
                    HomeTodaySections(day: day, now: now, model: model)
                } else if !day.soFar.isEmpty {
                    HomeReadings(title: "So far today", rows: day.soFar).homeBlock(.section)
                }
                if counts.projectsOnly { HomeProjects(names: counts.projects) }
                if !day.newWeek.isEmpty { HomeReadings(title: "A new week", rows: day.newWeek).homeBlock(.newWeek) }
                if let lastNight = day.checkins.lastNight { HomeLastNight(lastNight: lastNight).homeBlock(.lastNight) }
                if !day.checkins.hasCheckins { HomeSetUpCheckin() }
            } else {
                HomeNoDay(stage: stage, retry: model.retry)
            }
            // Before the account is read, following nobody only means that
            // nobody has been read.
            if stage.isSettled { HomeFriendsStrip(now: now, model: model) }
        }
    }

    /// The day beside your friends and the challenge you're in (DD1). The week
    /// is a table here, so the phone's readings of it aren't drawn.
    private func pad(_ stage: HomeStage, _ counts: HomeCounts) -> some View {
        let day = stage == .day ? self.day(.wide) : HomeDay()
        return PageColumns {
            MainColumn {
                if stage == .day {
                    HomeCheckinsSection(checkins: day.checkins)
                    if !day.today.all.isEmpty {
                        ConceptCard(pad: .list) {
                            VStack(alignment: .leading, spacing: Space.s2) { HomeTodaySections(day: day, now: now, model: model) }
                                .padding(.top, 10 - CardPadding.list.insets.top)
                        }
                    }
                    if counts.projectsOnly { HomeProjects(names: counts.projects) }
                    if let lastNight = day.checkins.lastNight { HomeLastNight(lastNight: lastNight) }
                    if let ledger = day.ledger, !ledger.isEmpty { WeekLedgerCard(ledger: ledger) }
                    if !day.checkins.hasCheckins { HomeSetUpCheckin() }
                } else {
                    HomeNoDay(stage: stage, retry: model.retry)
                }
            }
            if stage.isSettled {
                HomeRail(now: now, model: model, pendingAt: day.checkins.pendingAt, saysNotEncrypted: day.saysNotEncrypted)
            }
        }
    }
}

/// The day as Home last showed it. It is worked out from every tracker, so only
/// when something it is made from has changed; and Home stays alive behind the
/// other places, where it stands: an entry logged there waits for the moment
/// Home is back.
@MainActor final class KeptDay {
    private var held: (layout: HomeDay.Layout, facts: HomeFacts, day: HomeDay)?

    func day(_ layout: HomeDay.Layout, inFront: Bool, _ read: () -> HomeFacts) -> HomeDay {
        if !inFront, let held, held.layout == layout { return held.day }
        let facts = read()
        if let held, held.layout == layout, held.facts == facts { return held.day }
        let day = HomeDay(facts, layout: layout)
        held = (layout, facts, day)
        return day
    }
}

private struct HomeRail: View {
    let now: Date
    let model: HomeViewModel
    let pendingAt: [String: Date?]
    let saysNotEncrypted: Bool

    var body: some View {
        let picked = model.joined.picked(now: now)
        Rail(label: "Friends and challenges") {
            HomeFriendsCard(now: now, model: model)
            if let picked {
                HomeChallengeCardView(picked: picked, pendingAt: pendingAt, now: now, model: model, saysNotEncrypted: saysNotEncrypted)
                    .id(picked.challenge.uri)
            }
        }
        .onChange(of: picked?.challenge, initial: true) { _, challenge in model.board.challenge = challenge }
        .onAppear { model.railAppeared() }
        .onDisappear { model.railDisappeared() }
    }
}
