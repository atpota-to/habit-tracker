// The challenge you're in, on the iPad's rail (docs/ios/port/
// 11-screens-home-checkin.md §3.8; `src/screens/home/HomeChallenge.jsx`; DD1).
// What it says is TrackerKit's `HomeChallengeCard`; the board is the one the
// challenge's page draws.

import SwiftUI
import TrackerKit

struct HomeChallengeCardView: View {
    let picked: ChallengePick
    let pendingAt: [String: Date?]
    let now: Date
    let model: HomeViewModel
    /// Today's list already says that a space isn't encrypted: once a screen.
    let saysNotEncrypted: Bool
    @Environment(\.storeClock) private var clock
    @Environment(TrackerStore.self) private var store
    @Environment(SyncStatus.self) private var sync
    @Environment(AppRouter.self) private var router
    @AccessibilityFocusState private var focused: Focus?
    /// Try again was pressed, and hasn't come back.
    @State private var isRetrying = false

    private enum Focus { case head, retry }

    var body: some View {
        let challenge = picked.challenge
        let tracker = picked.participation.value["tracker"]?.stringValue.flatMap { store.tracker(byUri: $0) }
        let card = HomeChallengeCard(
            challenge, tracker: tracker, board: model.board.board, online: sync.online, configured: model.friends.isConfigured,
            live: model.friends.isLive, pendingAt: pendingAt, now: now, cal: clock.cal, locale: clock.locale, viewer: store.unitsViewer)
        ConceptCard {
            VStack(alignment: .leading, spacing: Space.s3) {
                head(card, glyph: Self.glyph(challenge, tracker))
                figures(card)
                if card.failed {
                    HomeReadError(words: "The standings didn’t load just now.") {
                        isRetrying = true
                        // Where it can wait: the button goes with the words.
                        focused = .head
                        model.board.retry()
                    }
                    .accessibilityFocused($focused, equals: .retry)
                    .padding(.horizontal, Space.s1)
                }
                if !card.note.isEmpty { HomeNote(words: card.note).padding(.horizontal, Space.s1) }
                if card.isInSpace, !saysNotEncrypted {
                    PrivacyNote(kind: .space(notEncrypted: SpaceCopy.notEncrypted)) {
                        Text(verbatim: "These standings are in a private space.")
                    }
                    .padding(.horizontal, Space.s1)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: card.name))
        .onChange(of: card.figures == .loading) { _, isLoading in
            guard !isLoading, isRetrying else { return }
            isRetrying = false
            if card.failed { focused = .retry }
        }
    }

    private func head(_ card: HomeChallengeCard, glyph: GlyphName) -> some View {
        Button { router.openChallenge(card.id, value: picked.challenge.challenge) } label: {
            HStack(spacing: Space.s3) {
                RowIcon(icon: ConceptIcon(glyph), color: card.color)
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: card.name).type(.row, weight: .heavy).foregroundStyle(Palette.ink)
                    Text(verbatim: card.meta).type(.caption, weight: .medium).foregroundStyle(Palette.dim)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, Space.s1)
        }
        .buttonStyle(HomeHeadStyle())
        .padding(.horizontal, -Space.s1)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: card.name))
        .accessibilityValue(Text(verbatim: card.meta))
        .accessibilityAddTraits([.isButton, .isHeader])
        .accessibilityHeading(.h2)
        .accessibilityFocused($focused, equals: .head)
        .opens(.challenge(uri: card.id))
    }

    @ViewBuilder private func figures(_ card: HomeChallengeCard) -> some View {
        switch card.figures {
        case .standings(let rows):
            Standings(
                rows: rows.map {
                    Standings.Row(id: $0.id, rank: $0.rank, name: $0.name, value: $0.value, unit: $0.unit, fraction: $0.fraction, isYou: $0.isYou)
                },
                color: card.color, compact: true, label: "Standings")
        case .loading:
            LoadingRegion(label: "Loading the standings") {
                SkeletonRow(subtitle: false)
                SkeletonRow(subtitle: false)
            }
        case .you(let figure):
            HomeYouLine(figure: figure).trackerLabel(card.color)
        case .nothing:
            EmptyView()
        }
    }

    /// The counted tracker's own; before you count it with one, the one its
    /// setup would make.
    static func glyph(_ challenge: ChallengeRef, _ tracker: TrackerRef?) -> GlyphName {
        let own = tracker.map { TrackerGlyph.name(for: $0) }
            ?? TrackerGlyph.challengeAsTracker(challenge.challenge).map { TrackerGlyph.name(for: $0) }
        return GlyphName(rawValue: Groups.challengeGlyph(challenge.challenge, trackerGlyph: own?.rawValue)) ?? .trophy
    }
}

/// A line under a card's figures.
private struct HomeNote: View {
    let words: String

    var body: some View {
        Text(verbatim: words).type(.caption, weight: .semibold).foregroundStyle(Palette.ink3).fixedSize(horizontal: false, vertical: true)
    }
}

/// "You 47.6 km", as the standings will draw your row.
private struct HomeYouLine: View {
    let figure: String
    @Environment(\.trackerLabel) private var label

    var body: some View {
        HStack(spacing: 10) {
            Text(verbatim: "You").frame(maxWidth: .infinity, alignment: .leading)
            Text(verbatim: figure)
        }
        .type(.secondary, weight: .heavy)
        .foregroundStyle(label.palette.inkDeep)
        .padding(.horizontal, 10)
        .frame(minHeight: 40)
        .background(label.palette.tint, in: .rounded(Radius.segment))
        .accessibilityElement(children: .combine)
    }
}

private struct HomeHeadStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        let shape: RoundedRectangle = .rounded(Radius.segment)
        configuration.label
            .frame(maxWidth: .infinity, minHeight: Size.target, alignment: .leading)
            .contentShape(shape)
            .pressState(configuration.isPressed, in: shape)
    }
}
