// Achievements (docs/ios/port/13-screens-social-you.md §10;
// `src/screens/achievements/Achievements.jsx`): your level, the badge you wear
// beside your name, the ones still to earn, and where your XP came from.
//
// Badges come in families (a streak of 7, 30, 100 and 365 days; D-45): the
// choice offers the furthest of each, and Still to earn only the next one, the
// nearest first with how far along it is ("24 of 30"), the first with a bar.
//
// Before the account's first load the page holds its shapes, not "Level 1" and
// "No badges yet".

import SwiftUI
import TrackerKit

struct AchievementsView: View {
    @Environment(\.social) private var social
    @Environment(TrackerStore.self) private var store
    @Environment(LoadErrorCenter.self) private var loadErrors

    var body: some View {
        if let social { AchievementsPage(social, again: LoadRetry(center: loadErrors, store: store)) }
    }
}

private struct AchievementsPage: View {
    private let hasLeaderboard: Bool
    @State private var leveling: LevelingModel
    @State private var again: LoadRetry
    @Environment(TrackerStore.self) private var store
    @Environment(\.locale) private var locale

    init(_ social: SocialContext, again: LoadRetry) {
        hasLeaderboard = social.appView.configured
        _leveling = State(initialValue: LevelingModel(social))
        _again = State(initialValue: again)
    }

    var body: some View {
        ScreenScaffold("Achievements", isRoot: false) {
            switch store.status {
            case .ready: page
            case .error: LoadFailedView(again: again)
            default: AchievementsShape()
            }
        }
        .onAppear { leveling.start() }
        .onDisappear { leveling.stop() }
    }

    private var page: some View {
        let summary = leveling.summary
        let badges = YouSettings.badgeGallery(
            summary.earnedIds, equipped: leveling.equippedBadge, stats: summary.stats, locale: locale)
        return PageColumns {
            MainColumn {
                LevelPanel(summary: summary, hasLeaderboard: hasLeaderboard)
                SectionBlock(
                    title: "The badge you wear", meta: "\(badges.earned.count) of \(badges.total) earned"
                ) { WornBadge(badges: badges) }
                    .youPanel()
                SectionBlock(title: "Still to earn") { BadgesToEarn(locked: badges.locked) }
                    .youPanel()
                    .modifier(PhoneGap())
            }
            SectionBlock(title: "How you earned XP") { EarnedXP(summary: summary, source: leveling.source) }
                .youPanel()
        }
    }
}

/// On a phone, where no panel parts them, a section stands further from the one
/// before.
private struct PhoneGap: ViewModifier {
    @Environment(\.layoutMode) private var layout

    func body(content: Content) -> some View { content.padding(.top, layout == .phone ? Space.s4 : 0) }
}

// MARK: - Your level

private struct LevelPanel: View {
    let summary: LevelingSummary
    let hasLeaderboard: Bool
    @Environment(\.layoutMode) private var layout
    @Environment(\.locale) private var locale

    var body: some View {
        let card = YouSettings.levelCardProps(summary, locale: locale)
        VStack(spacing: Space.s2) {
            LevelCard(
                level: card.level, title: card.title, xpToNext: card.xpToNext, nextLevel: card.nextLevel, progress: card.progress,
                note: YouSettings.levelNote(summary, locale: locale))
            ConceptList(label: "More about your level") {
                ListRow(
                    title: "Leaderboard", subtitle: hasLeaderboard ? "Everyone’s levels, ranked by XP" : "Comes online soon",
                    target: .navigate(AppRoute.leaderboard), size: .md)
                    .opens(.leaderboard)
            }
        }
        .modifier(LevelPanelSurface())
    }
}

/// The level card is sunken, so on iPad's canvas it stands on a surface.
private struct LevelPanelSurface: ViewModifier {
    @Environment(\.layoutMode) private var layout

    func body(content: Content) -> some View {
        if layout == .phone {
            content
        } else {
            content.padding(Space.s4)
                .background(Palette.surface, in: .rounded(Radius.cardLarge))
                .innerRing(Palette.fill2, in: .rounded(Radius.cardLarge))
        }
    }
}

// MARK: - Badges

private struct WornBadge: View {
    let badges: BadgeGallery
    @Environment(TrackerStore.self) private var store
    @Environment(ToastCenter.self) private var toasts
    @AccessibilityFocusState private var isAtNone: Bool

    private static let publicWords = "The badge you wear is public. It shows beside your name wherever your level does."
    /// What no card stands for: with a lost badge none is chosen, so None is a
    /// change like any other.
    private static let lost = "\u{0}lost"

    var body: some View {
        if badges.earned.isEmpty, badges.lost == nil {
            EmptyState(
                title: "No badges yet", message: "Log your first entry to earn one. The ones you earn can be worn beside your name.",
                icon: .star, headingLevel: 3)
        } else {
            VStack(alignment: .leading, spacing: Space.s3) {
                if let lost = badges.lost { stillWorn(lost) }
                PrivacyNote(kind: .public) { Text(verbatim: Self.publicWords) }.padding(.horizontal, 6)
                if !badges.earned.isEmpty { choice }
            }
        }
    }

    private var choice: some View {
        ChoiceGroup(legend: "Wear one beside your name", hideLegend: true, selection: worn) {
            ChoiceCard(value: "", title: "None", description: "Just your name.").accessibilityFocused($isAtNone)
            ForEach(badges.wear) { badge in
                ChoiceCard(
                    value: badge.id, title: badge.name, description: badge.how, picture: AnyView(BadgeIcon(badge.id, size: .small)))
            }
        }
        .accessibilityHint(Text(verbatim: Self.publicWords))
    }

    private var worn: Binding<String> {
        Binding {
            badges.wearing?.id ?? (badges.lost == nil ? "" : Self.lost)
        } set: { id in
            Task { await store.equipBadge(id) }
        }
    }

    /// The record names one you hold no more: what earned it was deleted.
    private func stillWorn(_ badge: BadgeLook) -> some View {
        let words = "You still wear \(badge.name), which you no longer hold. Take it off, or wear one you have."
        return VStack(alignment: .leading, spacing: Space.s2) {
            Text(verbatim: words)
                .type(.secondary, weight: .semibold)
                .foregroundStyle(Palette.ink3)
                .fixedSize(horizontal: false, vertical: true)
            Button("Take off \(badge.name)") {
                Task {
                    let did = store.did
                    await store.equipBadge("")
                    guard store.did == did else { return }
                    toasts.push("Took off \(badge.name).")
                    // The button went with its note: on to None, now chosen.
                    isAtNone = true
                }
            }
            .buttonStyle(.concept(.secondary, size: .sm))
        }
        .padding(.vertical, Space.s3)
        .padding(.horizontal, 6)
        .saysOnAppear(words)
    }
}

private struct BadgesToEarn: View {
    let locked: [LockedBadge]

    var body: some View {
        if locked.isEmpty {
            EarnedNote("You have every badge there is.")
        } else {
            ConceptList(label: "Badges still to earn") {
                ForEach(locked) { badge in
                    if let along = badge.along, badge.id == locked.first?.id {
                        nearest(badge.look, along)
                    } else {
                        ListRow(title: badge.look.name, subtitle: badge.look.how, value: badge.along.map { ListRowValue($0.words) }, size: .lg) {
                            BadgeIcon(badge.id, size: .large, locked: true)
                        }
                    }
                }
            }
        }
    }

    private func nearest(_ badge: BadgeLook, _ along: BadgeAlong) -> some View {
        ListRow(title: badge.name, a11yValue: "\(badge.how), \(along.words)", size: .lg) {
            BadgeIcon(badge.id, size: .large, locked: true)
        } subtitle: {
            VStack(alignment: .leading, spacing: Space.s2) {
                Text(verbatim: badge.how)
                ProgressBar(value: Double(along.n), max: Double(along.at), tone: .ink, size: .sm)
            }
            .padding(.bottom, Space.s1)
        } value: {
            ListRowValueText(value: ListRowValue(along.words))
        }
    }
}

// MARK: - Where it came from

private struct EarnedXP: View {
    let summary: LevelingSummary
    let source: LevelingModel.Source
    @Environment(\.locale) private var locale

    var body: some View {
        let rows = YouSettings.xpRows(summary.sources, locale: locale)
        if rows.isEmpty {
            EarnedNote("Nothing yet. Logging, showing up each day and joining challenges all earn XP.")
        } else {
            VStack(alignment: .leading, spacing: Space.s3) {
                ConceptList(label: "XP by where it came from") {
                    ForEach(rows) { row in
                        ListRow(title: row.title, subtitle: row.detail, value: ListRowValue(strong: row.xpText), size: .lg)
                    }
                }
                if rows.contains(where: { $0.key == "day" }) { EarnedNote(YouSettings.xpDayNote) }
                if YouSettings.reachedCut(summary.sources) { EarnedNote(YouSettings.xpReachedNote) }
                if summary.privateXp > 0 { EarnedNote(YouSettings.privateXpNote) }
                EarnedNote(differs(rows) ?? "Streaks and boards earn badges, not XP.")
            }
        }
    }

    /// Why the server's total isn't what the rows add up to; nil when it is.
    private func differs(_ rows: [XPRow]) -> String? {
        guard source == .appView else { return nil }
        let words = YouSettings.xpDifferenceWords(YouSettings.xpRowsTotal(rows), summary.xp, locale: locale)
        return words.isEmpty ? nil : words
    }
}

/// A line under a section's rows, starting where its heading does.
private struct EarnedNote: View {
    private let words: String

    init(_ words: String) { self.words = words }

    var body: some View {
        Text(verbatim: words)
            .type(.caption, weight: .semibold)
            .foregroundStyle(Palette.dim)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 6)
    }
}

// MARK: - Before the first load

private struct AchievementsShape: View {
    @Environment(\.layoutMode) private var layout

    var body: some View {
        LoadingRegion(label: "Loading your level and badges") {
            LevelShape().modifier(LevelPanelSurface())
            VStack(alignment: .leading, spacing: Space.s3) {
                SkeletonBlock(width: .share(0.45), height: 18)
                SkeletonRow()
                SkeletonRow()
            }
            .padding(.horizontal, layout == .phone ? 6 : 0)
            .padding(.top, layout == .phone ? 0 : Space.s1)
            .youPanel()
            .padding(.top, Space.s5)
        }
    }
}
