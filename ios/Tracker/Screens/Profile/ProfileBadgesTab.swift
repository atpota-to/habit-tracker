// Someone's level and the badge they wear (docs/ios/port/
// 13-screens-social-you.md §5.5; `BadgesTab` in
// `src/screens/profile/Profile.jsx`).

import SwiftUI
import TrackerKit

struct ProfileBadgesTab: View {
    let page: ProfileModel
    @Environment(SyncStatus.self) private var sync
    @Environment(\.locale) private var locale

    var body: some View {
        let blocks = page.blocks, trust = page.trust, level = page.level
        switch ProfilePage.badgesTab(blocks, loading: page.isLevelLoading, failed: page.hasLevelFailed, trust: trust, level: level != nil) {
        case .loading: LoadingRegion(label: "Loading their level") { SkeletonText(lines: 3) }
        case .empty:
            ProfileEmptyState(
                ProfilePage.noLevel(failed: blocks.failed || page.hasLevelFailed, trust: trust, online: sync.online, who: page.who),
                icon: .star, busy: page.isLevelRetrying || blocks.busy, retry: page.retry)
        case .items:
            if let level { badges(level) }
        }
    }

    private func badges(_ theirs: UserLevel) -> some View {
        let level = Leveling.fromXp(theirs.xp)
        let words = LevelWords.make(
            level: level.level, title: level.title, into: level.progress.into, span: level.progress.span, locale: locale)
        return VStack(alignment: .leading, spacing: Space.s4) {
            LevelCard(
                level: level.level, title: level.title, xpToNext: words.left > 0 ? words.left : nil,
                nextLevel: words.left > 0 ? level.level + 1 : nil, progress: Double(words.pct) / 100, note: "From their public activity")
            SectionBlock(title: "The badge they wear") {
                if let badge = Leveling.badgesById[theirs.equippedBadge] {
                    // Said and drawn as You and Achievements have it (13 §10.4).
                    let look = YouSettings.badgeLook(badge.id)
                    ConceptList(label: "Badge") {
                        ListRow(title: look.name, subtitle: look.how, leading: { BadgeIcon(badge.id, size: .large) })
                    }
                } else {
                    Text(verbatim: ProfilePage.noBadge(who: page.who)).type(.secondary).foregroundStyle(Palette.dim)
                        .padding(EdgeInsets(top: Space.s1, leading: 6, bottom: Space.s3, trailing: 6))
                }
            }
        }
    }
}
