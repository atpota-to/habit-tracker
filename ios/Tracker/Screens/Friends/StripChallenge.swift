// One of Friends' challenges with your standing in it (docs/ios/port/
// 13-screens-social-you.md §2.4; `useFigure` and `useColorOf` in
// `src/screens/friends/GroupsStrip.jsx`): the board its own page draws, read
// while it is on the screen, and the colour and mark it wears everywhere.
//
//     StripChallenge(entry, cx: cx, now: now) { strip in … }

import SwiftUI
import TrackerKit

struct StripReading {
    enum Figure: Equatable {
        /// Its board is still being read: no figure yet, rather than your own
        /// that turns into a rank a moment later.
        case loading
        case standing(Groups.Standing)
        case none
    }

    var figure: Figure
    var color: TrackerLabel
    var glyph: GlyphName

    /// "3rd of 6"; nil while there is nothing to read.
    var words: String? {
        guard case .standing(let s) = figure else { return nil }
        return s.rest.isEmpty ? s.strong : "\(s.strong) \(s.rest)"
    }
}

struct StripChallenge<Content: View>: View {
    private let entry: ChallengeEntry
    private let now: Date
    private let content: (StripReading) -> Content
    @State private var model: ChallengeBoardModel
    @Environment(\.storeClock) private var clock
    @Environment(TrackerStore.self) private var store

    init(_ entry: ChallengeEntry, cx: SocialContext, now: Date, @ViewBuilder content: @escaping (StripReading) -> Content) {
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

    private var reading: StripReading {
        let v = entry.challenge.challenge, tracker = entry.tracker(in: store)
        let subject = tracker.map { TrackerGlyph.name(for: $0) } ?? TrackerGlyph.name(for: TrackerGlyph.challengeAsTracker(v))
        return StripReading(
            figure: figure(v, tracker), color: entry.color(in: store),
            glyph: GlyphName(rawValue: Groups.challengeGlyph(v, trackerGlyph: subject.rawValue)) ?? .trophy)
    }

    private func figure(_ v: ChallengeValue, _ tracker: TrackerRef?) -> StripReading.Figure {
        guard entry.joined else { return .none }
        let board = model.board
        guard !board.loading else { return .loading }
        let standing = Groups.standingFor(
            v: v, status: board.status, board: board.ranked.count > 1 ? board.ranked : nil, entries: tracker.map { store.entries(for: $0.uri) },
            now: now, cal: clock.cal, locale: clock.locale, viewer: store.unitsViewer)
        return standing.map(StripReading.Figure.standing) ?? .none
    }
}

extension ChallengeEntry {
    /// The tracker you count it with.
    @MainActor func tracker(in store: TrackerStore) -> TrackerRef? {
        participation?.value["tracker"]?.stringValue.flatMap { store.tracker(byUri: $0) }
    }

    @MainActor func color(in store: TrackerStore) -> TrackerLabel {
        TrackerLabel(rawValue: Groups.challengeColor(
            challenge, tracker: Groups.colorTrackerFor(challenge, tracker: tracker(in: store), trackers: store.trackers))) ?? .grey
    }
}
