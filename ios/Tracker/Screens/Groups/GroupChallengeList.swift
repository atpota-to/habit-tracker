// A group's challenges, a circle's or an Atmosphere Group's (docs/ios/
// port/13-screens-social-you.md §6.6, §6.10; `GroupPage.jsx#ChallengesBlock`):
// each is its row, then its standings as the members' repos have them, and
// under them a new one, for whoever may start it. And two small parts both
// kinds of page say things with: what couldn't be read, and why a sheet waits.

import SwiftUI
import TrackerKit

/// The section: its challenges, else what they wait for.
struct GroupChallengeList: View {
    /// Whose they are, in its words.
    let kind: GroupKind
    let challenges: [RepoRecord]
    let state: GroupRow.ChallengesState
    /// The space a new one is made in.
    let spaceUri: String
    /// Whether you may start one.
    let canStart: Bool
    let retry: () -> Void
    @Environment(\.social) private var social
    @Environment(AppRouter.self) private var router

    var body: some View {
        GroupsSection(title: "Challenges") {
            if challenges.isEmpty {
                switch state {
                case .loading: LoadingRegion(label: GroupPage.challengesLoading(kind)) { SkeletonText(lines: 2) }.padding(.horizontal, 6).padding(.top, Space.s2)
                case .error: GroupReadFailed(GroupPage.challengesFailed, onRetry: retry)
                case .ready: GroupsLine(GroupPage.noChallenges)
                }
            } else if let social {
                VStack(spacing: 0) {
                    ForEach(Array(challenges.enumerated()), id: \.element.uri) { i, challenge in
                        GroupChallenge(social, challenge: challenge)
                            .padding(.top, i == 0 ? 0 : Space.s1)
                            .padding(.bottom, Space.s3)
                            .hairline(.bottom, i == challenges.count - 1 ? .clear : Palette.rule)
                    }
                }
                .accessibilityElement(children: .contain)
                .accessibilityLabel(Text(verbatim: GroupPage.challengesLabel(kind)))
            }
            if canStart {
                Button(GroupPage.startOne(kind)) { router.openNewChallenge(group: spaceUri) }
                    .buttonStyle(.concept(.secondary, size: .sm, icon: .plus))
                    .padding(.top, Space.s3)
                    .padding(.bottom, Space.s2)
            }
        }
    }
}

/// What couldn't be read, on the section's inset.
struct GroupReadFailed: View {
    let failure: ReadFailure
    var busy = false
    let onRetry: () -> Void

    init(_ failure: ReadFailure, busy: Bool = false, onRetry: @escaping () -> Void) {
        self.failure = failure
        self.busy = busy
        self.onRetry = onRetry
    }

    var body: some View {
        ReadFailed(failure.online, offline: failure.offline, busy: busy, onRetry: onRetry)
            .padding(.horizontal, 6)
            .padding(.top, Space.s2)
    }
}

/// One of its challenges: the row, which opens its page, and under it the
/// standings as the members' repos have them.
private struct GroupChallenge: View {
    let challenge: RepoRecord
    @State private var asked: Asked
    @State private var board: GroupBoardModel
    @Environment(TrackerStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.storeClock) private var clock

    /// What the board reads: the challenge as it changes, and, once it has
    /// ended, only when asked, so a group of long standing doesn't read every
    /// old league each time.
    @Observable final class Asked {
        var challenge: RepoRecord
        var isAsked = false
        @ObservationIgnored let clock: any StoreClock

        init(_ challenge: RepoRecord, clock: any StoreClock) {
            self.challenge = challenge
            self.clock = clock
        }

        var read: RepoRecord? {
            isAsked || Groups.phaseOf(challenge.challenge, now: clock.now(), cal: clock.cal) != .ended ? challenge : nil
        }
    }

    init(_ social: SocialContext, challenge: RepoRecord) {
        self.challenge = challenge
        let asked = Asked(challenge, clock: social.clock)
        _asked = State(initialValue: asked)
        _board = State(initialValue: GroupBoardModel(social) { asked.read })
    }

    var body: some View {
        MinuteClock { now in drawing(now) }
            .onChange(of: challenge) { _, challenge in asked.challenge = challenge }
            .onAppear { board.start() }
            .onDisappear { board.stop() }
    }

    private func drawing(_ now: Date) -> some View {
        let v = challenge.challenge
        let tracker = store.participation(forChallenge: challenge.uri)
            .flatMap { $0.value["tracker"]?.stringValue }.flatMap { store.tracker(byUri: $0) }
        let name = ChallengeRowReading.name(challenge)
        let color = ChallengeRowReading.color(challenge, tracker: tracker, trackers: store.trackers)
        let line = Groups.rowLine(v, now: now, words: DateWords(locale: clock.locale, cal: clock.cal), cal: clock.cal, viewer: store.unitsViewer)
        let ranked = board.ranked, place = SpacesView.groupPlace(ranked), reading = board.reading
        return VStack(alignment: .leading, spacing: 2) {
            ListRow(
                title: name,
                a11yValue: [line.words, place.map { "\($0.strong) \($0.rest)" } ?? ""].filter { !$0.isEmpty }.joined(separator: ", "),
                chevron: place == nil, target: .perform { router.openChallenge(challenge.uri, value: v) }
            ) {
                RowIcon(emoji: ChallengeRowReading.emoji(v, tracker: tracker), color: color)
            } subtitle: {
                ChallengeLine(line: line)
            } value: {
                if let place { ListRowValueText(value: ListRowValue(strong: place.strong, " \(place.rest)")) }
            }
            .opens(.challenge(uri: challenge.uri))
            foot(GroupPage.foot(
                v, ranked: ranked, loading: reading.loading, failed: reading.failed, partial: reading.partial, asked: asked.isAsked,
                hrefFor: { did, row in row.trackerUri ?? did }, now: now, cal: clock.cal, locale: clock.locale, viewer: store.unitsViewer),
                 name: name, color: color)
                .padding(.horizontal, 6)
        }
    }

    @ViewBuilder private func foot(_ foot: GroupPage.Foot, name: String, color: TrackerLabel) -> some View {
        switch foot {
        case .ask:
            Button(GroupPage.askLabel) { asked.isAsked = true }
                .buttonStyle(.concept(.text, size: .sm))
                .accessibilityLabel(Text(verbatim: GroupPage.askSpoken(name)))
        case .loading:
            LoadingRegion(label: GroupPage.standingsLoading(name)) { SkeletonText(lines: 2) }
        case .failed:
            ReadFailed(GroupPage.standingsFailed.online, offline: GroupPage.standingsFailed.offline, busy: board.reading.loading) { board.retry() }
        case .line(let words): BoardLine(words)
        case .few(let words, let partial): BoardLine(words, partial: partial)
        case .board(let rows, let unit, let line, let partial):
            VStack(alignment: .leading, spacing: Space.s2) {
                Standings(rows: rows.map(standing), color: color, unit: unit.isEmpty ? nil : unit, compact: true, label: "Standings, \(name)")
                BoardLine(line, partial: partial)
            }
        }
    }

    /// A member's row opens their tracker in the group, else their profile.
    private func standing(_ row: GroupBoardRow) -> Standings.Row {
        Standings.Row(
            id: row.id, rank: row.rank, name: row.name, value: row.value, fraction: row.fraction, isYou: row.you,
            target: row.href.map { to in
                .perform { if let tracker = row.trackerURI { router.openTracker(tracker) } else { router.openProfile(to) } }
            })
    }
}

/// The line under a challenge's standings, and whether someone may be missing.
private struct BoardLine: View {
    let words: String
    let partial: Bool

    init(_ words: String, partial: Bool = false) {
        self.words = words
        self.partial = partial
    }

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            Text(verbatim: words)
            if partial { Text(verbatim: GroupPage.partial) }
        }
        .type(.caption, weight: .semibold)
        .foregroundStyle(Palette.dim)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Why a sheet's button waits.
struct SheetLine: View {
    let words: String

    init(_ words: String) { self.words = words }

    var body: some View {
        Text(verbatim: words).type(.secondary, weight: .semibold).foregroundStyle(Palette.dim)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 6)
            .saysOnAppear(words)
    }
}
