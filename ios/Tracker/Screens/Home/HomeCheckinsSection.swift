// Home's check-in block (docs/ios/port/11-screens-home-checkin.md §3.4;
// `src/screens/home/HomeCheckins.jsx`; D1, D1b, DD1): last night's leftovers,
// the dark card of the check-in due soonest, and the rest as rows under it.
// With nothing due, the next one: today's as the dark card, another day's as a
// quiet one.
//
// It is several views, not one: Home's column spaces each.

import SwiftUI
import TrackerKit

struct HomeCheckinsSection: View {
    let checkins: HomeCheckins
    @Environment(\.layoutMode) private var layout
    @Environment(CheckinDeviceStore.self) private var device
    @Environment(ToastCenter.self) private var toasts
    @Environment(AppRouter.self) private var router
    @State private var focus = HomeFocusTurn()

    var body: some View {
        ForEach(checkins.catchUps) { card in
            CatchUpCard(card: card, focus: $focus) { letGo(card) }
        }
        if let lead = checkins.lead {
            HomeHero(checkin: lead, focus: $focus).homeBlock(.hero)
        } else if let next = checkins.later {
            // A `ListRow` that leads on, in a line of its own.
            ListRow(title: next.name, subtitle: next.laterLine, target: .perform { router.openCheckinSetup(next.id) }, variant: .card)
                .opens(.checkinSetup(id: next.id))
        } else if checkins.saysPaused {
            ListRow(title: "Check-ins are paused", subtitle: "Resume them in your check-ins",
                    target: .perform { router.openCheckins() }, variant: .card)
                .opens(.checkins)
        }
        if !checkins.others.isEmpty {
            if layout == .phone {
                OtherCheckins(others: checkins.others)
            } else {
                // On the iPad's canvas every block stands on a surface.
                ConceptCard(pad: .list) { OtherCheckins(others: checkins.others).padding(.top, Space.s2 - CardPadding.list.insets.top) }
            }
        }
    }

    /// Off this device's list until its Undo. Nothing in the account changes.
    private func letGo(_ card: CatchUpCardModel) {
        let undo = device.letGo(card)
        // The next leftover, else the hero, else the page's title.
        if let next = checkins.catchUps.first(where: { $0.key != card.key }) {
            focus.move(to: .answer(next.key))
        } else if checkins.lead != nil {
            focus.move(to: .start)
        } else {
            router.focus.focusTitle()
        }
        toasts.push(HomeModel.letGoWords(card), .info, ttl: .milliseconds(6000), action: ToastAction(label: "Undo") {
            undo()
            focus.move(to: .answer(card.key))
        })
    }
}

/// Where VoiceOver goes after a card is let go, or put back.
struct HomeFocusTurn: Equatable {
    enum Target: Equatable { case answer(String), start }

    private(set) var target: Target?
    /// Counts the moves: one to the same place twice is another.
    private(set) var count = 0

    mutating func move(to target: Target) {
        self.target = target
        count += 1
    }

    /// Whether `target` is the one to go to; from then on none is.
    mutating func settle(on target: Target) -> Bool {
        guard self.target == target else { return false }
        self.target = nil
        return true
    }
}

/// `startCheckin(d)`: last night's opens on its own occurrence.
@MainActor private extension AppRouter {
    func start(_ checkin: DescribedCheckin) {
        openCheckin(checkin.id, start: checkin.startRkey.map { CheckinStart(rkey: $0) })
    }
}

private struct HomeHero: View {
    let checkin: DescribedCheckin
    @Binding var focus: HomeFocusTurn
    @Environment(\.layoutMode) private var layout
    @Environment(AppRouter.self) private var router
    @AccessibilityFocusState private var isFocused: Bool

    var body: some View {
        let d = checkin
        CheckinHero(
            name: d.name, state: A11yText.HeroState(d.state), remaining: d.remaining, done: d.done, total: d.total, headline: d.headline,
            line: layout == .phone ? d.line : d.lineDesktop, streak: d.streak.isEmpty ? nil : d.streak,
            streakTarget: .perform { router.openCheckinDone(d.id, rkey: d.streakRkey) },
            queue: d.queue.map { QueueChip(id: $0.id, name: $0.name, color: $0.color) }, startLabel: d.startLabel,
            start: .perform { router.start(d) }, startKey: DesignStrings.spaceKey, startFocus: $isFocused)
            .onChange(of: focus.count) { if focus.settle(on: .start) { isFocused = true } }
            .shortcuts([Shortcut("Space", "Start check-in") { router.start(d) }])
    }
}

private struct OtherCheckins: View {
    let others: [DescribedCheckin]
    @Environment(AppRouter.self) private var router

    var body: some View {
        ConceptList(label: "Other check-ins") {
            ForEach(others) { other in
                ListRow(title: other.name, subtitle: other.subtitle) {
                    EmptyView()
                } trailing: {
                    if other.startable {
                        let start = other.startLabel ?? "Start"
                        Button(start) { router.start(other) }
                            .buttonStyle(.concept(.secondary, size: .sm, pill: true))
                            .accessibilityLabel(Text(verbatim: "\(start) \(other.name)"))
                    }
                }
            }
        }
    }
}

private extension A11yText.HeroState {
    init(_ state: CheckinHeroState) {
        self = switch state {
        case .catchup: .catchup
        case .waiting: .waiting
        case .partial: .partial
        case .upcoming: .upcoming
        // One for any time never leads the page; it would be due.
        case .due, .anytime: .due
        }
    }
}
