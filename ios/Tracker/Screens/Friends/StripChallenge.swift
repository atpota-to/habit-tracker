// One of Friends' challenges with your standing in it (docs/ios/port/
// 13-screens-social-you.md §2.4; `useFigure` and `useColorOf` in
// `src/screens/friends/GroupsStrip.jsx`): the board its own page draws, read
// while it is on the screen, and the colour and mark it wears everywhere.
//
//     StripChallenge(entry, cx: cx, now: now) { strip in … }

import SwiftUI
import TrackerKit

struct StripChallenge<Content: View>: View {
    private let entry: ChallengeEntry
    private let now: Date
    private let content: (ChallengeRowReading) -> Content
    @State private var model: ChallengeBoardModel
    @Environment(\.storeClock) private var clock
    @Environment(TrackerStore.self) private var store

    init(_ entry: ChallengeEntry, cx: SocialContext, now: Date, @ViewBuilder content: @escaping (ChallengeRowReading) -> Content) {
        self.entry = entry
        self.now = now
        self.content = content
        _model = State(initialValue: ChallengeBoardModel(cx, challenge: entry.challenge, isActive: entry.joined))
    }

    var body: some View {
        content(reading)
            .onAppear { model.start() }
            .onDisappear { model.stop() }
            .onChange(of: entry) { _, entry in
                model.challenge = entry.challenge
                model.isActive = entry.joined
            }
    }

    private var reading: ChallengeRowReading {
        let tracker = entry.tracker(in: store)
        return ChallengeRowReading(
            entry.challenge, tracker: tracker, joined: entry.joined, board: model.board, entries: tracker.map { store.readEntries(for: $0.uri) },
            trackers: store.trackers, now: now, words: DateWords(locale: clock.locale, cal: clock.cal), cal: clock.cal,
            viewer: store.unitsViewer)
    }
}

extension ChallengeEntry {
    /// The tracker you count it with.
    @MainActor func tracker(in store: TrackerStore) -> TrackerRef? {
        participation?.value["tracker"]?.stringValue.flatMap { store.tracker(byUri: $0) }
    }

    @MainActor func color(in store: TrackerStore) -> TrackerLabel {
        ChallengeRowReading.color(challenge, tracker: tracker(in: store), trackers: store.trackers)
    }
}
