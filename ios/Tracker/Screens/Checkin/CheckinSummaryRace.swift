// The challenge an answer counted in, on the check-in's summary (docs/ios/port/
// 11-screens-home-checkin.md §5; `CheckinDone.jsx#challengeLine`; D3): of the
// ones the answered trackers are in, the active one ending soonest, with your
// own figure, and where you stand once its board has someone else on it.

import SwiftUI
import TrackerKit

struct CheckinSummaryRace: View {
    /// The trackers it answered.
    let trackers: Set<String>
    let now: Date
    @Environment(\.social) private var social
    @State private var reads: Reads?

    private struct Reads {
        let joined: JoinedChallengeModel
        let board: ChallengeBoardModel
    }

    var body: some View {
        VStack(spacing: 0) {
            if let reads, let picked = reads.joined.picked(now: now) { RaceRow(picked: picked, board: reads.board, now: now) }
        }
        .onAppear {
            if reads == nil, let social { reads = Reads(joined: JoinedChallengeModel(social, trackers: trackers), board: ChallengeBoardModel(social)) }
            reads?.joined.start()
            reads?.board.start()
        }
        .onDisappear {
            reads?.joined.stop()
            reads?.board.stop()
        }
        .onChange(of: trackers) { reads?.joined.trackers = trackers }
    }
}

private struct RaceRow: View {
    let picked: ChallengePick
    let board: ChallengeBoardModel
    let now: Date
    @Environment(AppRouter.self) private var router
    @Environment(TrackerStore.self) private var store
    @Environment(\.storeClock) private var clock

    var body: some View {
        let challenge = picked.challenge
        let active = Groups.phaseOf(challenge.challenge, now: now, cal: clock.cal) == .active
        let tracker = picked.participation.value["tracker"]?.stringValue.flatMap { store.tracker(byUri: $0) }
        VStack(spacing: 0) {
            if active {
                let race = CheckinSummary.race(
                    challenge, status: store.challengeSelfProgress(challenge), trackerName: tracker?.value["name"]?.stringValue,
                    ranked: board.board.ranked, flow: store.checkinFlow)
                ListRow(
                    title: race.title, subtitle: race.subtitle,
                    target: .perform { router.openChallenge(challenge.uri, value: challenge.challenge) }, variant: .card
                ) {
                    RowIcon(
                        icon: ConceptIcon(HomeChallengeCardView.glyph(challenge, tracker)), color: TrackerLabels.colorIdOf(tracker))
                }
                .padding(.top, 10)
            }
        }
        .onChange(of: active ? challenge : nil, initial: true) { _, shown in board.challenge = shown }
    }
}
