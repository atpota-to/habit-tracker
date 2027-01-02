// A challenge as a row (docs/ios/port/13-screens-social-you.md §6.4;
// `src/screens/groups/Groups.jsx#ChallengeRow`, `#UnreadRow`; D12): its name,
// its rule and how long is left, and where you stand. Groups and challenges, a
// group's page and an area's page list them.
//
//     ConceptList(label: "Your challenges") {
//         ForEach(list.items) { item in
//             if item.challenge != nil {
//                 ChallengeRow(item: item, now: now)
//             } else {
//                 UnreadRow(item: item, online: sync.online)
//             }
//         }
//     }

import SwiftUI
import TrackerKit

struct ChallengeRow: View {
    let item: ChallengeListItem
    let now: Date
    /// To `TrackerRow`'s measure, for a row among an area's trackers.
    var compact = false
    @Environment(\.social) private var social

    var body: some View {
        if let challenge = item.challenge {
            if let social {
                LiveChallengeRow(cx: social, item: item, challenge: challenge, now: now, compact: compact)
            } else {
                ChallengeRowDrawing(item: item, challenge: challenge, board: ChallengeBoard(kind: .own), now: now, compact: compact)
            }
        }
    }
}

/// Reads the board the challenge's page draws, so that the row and the page
/// agree ("3rd of 6"). One you aren't in reads nothing.
private struct LiveChallengeRow: View {
    let item: ChallengeListItem
    let challenge: ChallengeRef
    let now: Date
    let compact: Bool
    @State private var model: ChallengeBoardModel

    init(cx: SocialContext, item: ChallengeListItem, challenge: ChallengeRef, now: Date, compact: Bool) {
        self.item = item
        self.challenge = challenge
        self.now = now
        self.compact = compact
        _model = State(initialValue: ChallengeBoardModel(cx, challenge: challenge, isActive: item.participation != nil))
    }

    var body: some View {
        ChallengeRowDrawing(item: item, challenge: challenge, board: model.board, now: now, compact: compact)
            .onChange(of: challenge) { _, challenge in model.challenge = challenge }
            .onChange(of: item.participation != nil) { _, joined in model.isActive = joined }
            .onAppear { model.start() }
            .onDisappear { model.stop() }
    }
}

private struct ChallengeRowDrawing: View {
    let item: ChallengeListItem
    let challenge: ChallengeRef
    let board: ChallengeBoard
    let now: Date
    let compact: Bool
    @Environment(\.storeClock) private var clock
    @Environment(TrackerStore.self) private var store
    @Environment(AppRouter.self) private var router

    var body: some View {
        let row = ChallengeRowReading(
            challenge, tracker: item.tracker, joined: item.participation != nil, board: board,
            entries: item.tracker.map { store.readEntries(for: $0.uri) }, trackers: store.trackers, now: now,
            words: DateWords(locale: clock.locale, cal: clock.cal), cal: clock.cal, viewer: store.unitsViewer)
        ListRow(
            title: row.title,
            a11yValue: [row.line.words, row.spokenValue].filter { !$0.isEmpty }.joined(separator: ", "),
            chevron: row.value == .nothing,
            target: .perform { router.openChallenge(challenge.uri, value: challenge.challenge) },
            density: compact ? .tracker : .standard
        ) {
            RowIcon(emoji: row.emoji, color: row.color, size: compact ? .s36 : .s40)
        } subtitle: {
            ChallengeLine(line: row.line)
        } value: {
            value(row.value)
        }
        .opens(.challenge(uri: challenge.uri))
    }

    @ViewBuilder private func value(_ value: ChallengeRowReading.Value) -> some View {
        switch value {
        case .loading: SkeletonBlock(width: .points(56), height: 14)
        case .standing(let standing): ListRowValueText(value: ListRowValue(strong: standing.strong, " \(standing.rest)"))
        case .notJoined: Text(verbatim: ChallengeRowReading.notJoined)
        case .nothing: EmptyView()
        }
    }
}

/// A challenge you joined whose record isn't here: gone (open it to take it off
/// your list), hidden by a moderator (web D-66: nothing of it is drawn, its
/// name neither), or not reachable just now (open it to try again).
struct UnreadRow: View {
    let item: ChallengeListItem
    let online: Bool
    /// As `ChallengeRow`'s.
    var compact = false
    @Environment(AppRouter.self) private var router

    var body: some View {
        let words = GroupPage.unread(gone: item.state == .missing, down: item.state == .down, online: online)
        ListRow(
            title: words.title, subtitle: words.text, target: .perform { router.openChallenge(item.uri) },
            density: compact ? .tracker : .standard
        ) {
            RowIcon(icon: .trophy, size: compact ? .s36 : .s40, tone: .neutral)
        }
        .opens(.challenge(uri: item.uri))
    }
}
