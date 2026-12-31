// The leaderboard (docs/ios/port/13-screens-social-you.md §9; `src/screens/
// leaderboard/Leaderboard.jsx`; not drawn: rows in a 680 column on iPad), under
// You, from Achievements. Everyone's levels come from the social feed; where it
// isn't running, didn't answer or can't be reached, the page says which and
// shows your own level from this device.

import SwiftUI
import TrackerKit

struct LeaderboardView: View {
    @Environment(\.social) private var social

    var body: some View {
        if let social { LeaderboardScreen(social) }
    }
}

private struct LeaderboardScreen: View {
    @State private var board: LeaderboardModel
    @State private var leveling: LevelingModel
    /// Try again took its own button away: VoiceOver goes to the title.
    @State private var isRetrying = false
    @Environment(\.layoutMode) private var layout
    @Environment(AppRouter.self) private var router

    init(_ social: SocialContext) {
        _board = State(initialValue: LeaderboardModel(social))
        _leveling = State(initialValue: LevelingModel(social))
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SubPageHeader(LeaderboardWords.title)
                PageBody {
                    content.frame(maxWidth: layout == .phone ? .infinity : 680, alignment: .leading)
                }
                .padding(.top, Space.s4)
                .padding(.bottom, layout == .phone ? Space.s8 : Space.s12)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(layout == .phone ? Palette.page : Palette.canvas)
        .subPage(LeaderboardWords.title)
        .pullsToRefresh { await board.refresh() }
        .onChange(of: board.rows.isEmpty) { _, isEmpty in
            if !isEmpty, isRetrying { router.focus.focusTitle() }
        }
        .onAppear {
            board.start()
            leveling.start()
        }
        .onDisappear {
            board.stop()
            leveling.stop()
        }
    }

    private var content: some View {
        let rows = board.rows
        return VStack(alignment: .leading, spacing: 0) {
            if !rows.isEmpty {
                if leveling.summary.privateXp > 0 {
                    Text(verbatim: LeaderboardWords.privateXpNote).type(.caption).foregroundStyle(Palette.dim)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 6)
                        .padding(.bottom, Space.s3)
                }
                LeaderboardRows(rows: rows)
                if board.hasMore {
                    Button("Show more") { board.showMore() }
                        .buttonStyle(.concept(.secondary, size: .sm))
                        .frame(maxWidth: .infinity)
                        .padding(.top, Space.s4)
                }
                NotInTop(rows: rows, me: leveling.summary)
            } else if !board.isSettled {
                LoadingRegion(label: LeaderboardWords.loading) {
                    ForEach(0 ..< 4, id: \.self) { _ in SkeletonRow().padding(6) }
                }
            } else {
                LeaderboardEmpty(board: board, me: leveling.summary) {
                    isRetrying = true
                    await board.refresh()
                    isRetrying = false
                }
            }
        }
    }
}

/// The board: a card on iPad.
private struct LeaderboardRows: View {
    let rows: [LeaderboardRow]
    @Environment(\.layoutMode) private var layout
    @Environment(\.social) private var social

    var body: some View {
        let list = ConceptList(label: LeaderboardWords.rows) {
            ForEach(rows) { row in
                BoardRow(row: row, isSupporter: social?.caches.supporters.isSupporter(row.did) == true)
            }
        }
        if layout == .phone {
            list
        } else {
            list.padding(.vertical, Space.s2).padding(.horizontal, Space.s3)
                .background(Palette.surface, in: .rounded(Radius.cardLarge))
                .innerRing(Palette.fill2, width: 1, in: .rounded(Radius.cardLarge))
        }
    }
}

private struct BoardRow: View {
    let row: LeaderboardRow
    let isSupporter: Bool
    @Environment(\.storeClock) private var clock
    @Environment(\.dynamicTypeSize) private var textSize
    @Environment(AppRouter.self) private var router
    @ScaledMetric(relativeTo: .subheadline) private var rankWidth: CGFloat = 24

    var body: some View {
        let name = row.you ? "You" : row.name
        ListRow(
            title: name, subtitle: LeaderboardWords.level(row.level, row.title),
            value: ListRowValue(strong: LeaderboardWords.xp(row.xp, locale: clock.locale), " XP"), chevron: false,
            target: .perform(open), size: .lg, current: row.you
        ) {
            HStack(spacing: 10) {
                Text(verbatim: "\(row.rank)").type(.secondary, weight: .heavy).foregroundStyle(Palette.dim)
                    .lineLimit(1).fixedSize()
                    .frame(minWidth: rankWidth, alignment: textSize.isAccessibilitySize ? .leading : .trailing)
                if row.you {
                    Avatar(name: name, initials: "You", size: .s36, tone: .ink)
                } else {
                    Avatar(name: name, size: .s36, imageURL: URL(string: row.avatar))
                }
            }
        }
        .titled(
            LeaderboardWords.rank(row.rank) + SupporterBadge.joined(name, isSupporter: isSupporter),
            badge: isSupporter ? AnyView(SupporterBadge(size: .xs, onCurrent: row.you)) : nil
        )
        .opens(.profile(actor: row.did, tab: nil))
    }

    private func open() {
        if row.you {
            router.openYou()
        } else {
            router.openProfile(row.did, hint: PersonRef(did: row.did, handle: row.handle, name: row.name, avatar: row.avatar))
        }
    }
}

/// "You’re not in the top 20 yet. You have 1,240 XP, level 7."
private struct NotInTop: View {
    let rows: [LeaderboardRow]
    let me: LevelingSummary
    @Environment(\.storeClock) private var clock

    var body: some View {
        if let words = LeaderboardWords.notInTop(rows: rows, xp: me.publicXp, level: me.publicLevel, locale: clock.locale) {
            Text(verbatim: words).type(.caption).foregroundStyle(Palette.dim)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.top, Space.s3)
                .padding(.horizontal, 6)
        }
    }
}

/// No board: why, and your own level.
private struct LeaderboardEmpty: View {
    let board: LeaderboardModel
    let me: LevelingSummary
    let retry: () async -> Void
    @Environment(\.storeClock) private var clock
    @Environment(AuthSession.self) private var auth
    @Environment(SyncStatus.self) private var sync
    @Environment(AppRouter.self) private var router

    var body: some View {
        let empty = LeaderboardWords.empty(online: sync.online, failed: board.hasFailed, configured: board.isConfigured)
        EmptyState(title: empty.title, message: empty.text, icon: empty.isFailure ? .alert : .trophy, live: true) {
            if empty.canRetry {
                Button("Try again") { Task { await retry() } }
                    .buttonStyle(.concept(.secondary, size: .sm, busy: board.isLoading, busyLabel: LeaderboardWords.loading))
            }
        }
        // Named by what it shows, in a list that says whose it is.
        ConceptList(label: LeaderboardWords.mine) {
            ListRow(
                title: LeaderboardWords.myName(auth.session?.displayName, handle: auth.session?.handle), subtitle: LeaderboardWords.level(me.level, me.title),
                value: ListRowValue(strong: LeaderboardWords.xp(me.xp, locale: clock.locale), " XP"),
                target: .perform { router.openAchievements() }, size: .lg, current: true
            ) {
                Avatar(name: "You", initials: "You", size: .s36, tone: .ink)
            }
            .opens(.achievements)
        }
        .padding(.top, Space.s4)
    }
}
