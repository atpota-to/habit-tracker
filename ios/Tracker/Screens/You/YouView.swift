// You (docs/ios/port/13-screens-social-you.md §13; `src/screens/you/You.jsx`;
// D16): who you are and the badge you wear, your followers and following, your
// level and badges, last week (22 §11.3), then the settings. On iPad what is
// over the settings stands in a rail beside them where both fit, its level and
// badges side by side over them where they don't.

import SwiftUI
import TrackerKit

struct YouView: View {
    @Environment(\.social) private var social
    @Environment(TrackerStore.self) private var store
    @Environment(LoadErrorCenter.self) private var loadErrors

    var body: some View {
        if let social { YouPage(social, again: LoadRetry(center: loadErrors, store: store)) }
    }
}

private struct YouPage: View {
    private let social: SocialContext
    @State private var leveling: LevelingModel
    @State private var streak: YouStreakModel
    @State private var follows: YouFollowsModel
    @State private var again: LoadRetry
    @Environment(TrackerStore.self) private var store
    @Environment(SupportModel.self) private var support
    @Environment(\.layoutMode) private var layout
    @Environment(\.locale) private var locale
    /// The rail stands on the right of Settings, and is read after it.
    @State private var isRailBeside = false

    init(_ social: SocialContext, again: LoadRetry) {
        self.social = social
        _leveling = State(initialValue: LevelingModel(social))
        _streak = State(initialValue: YouStreakModel(social))
        _follows = State(initialValue: YouFollowsModel(social))
        _again = State(initialValue: again)
    }

    var body: some View {
        let summary = leveling.summary
        let badges = YouSettings.badgeGallery(summary.earnedIds, equipped: leveling.equippedBadge, locale: locale)
        ScrollView {
            if layout == .phone {
                VStack(alignment: .leading, spacing: 0) {
                    YouHead(wearing: badges.wearing, follows: follows)
                        .padding(EdgeInsets(top: Space.s3, leading: Space.gutterTitle, bottom: 0, trailing: Space.gutter))
                    SyncStatusView().padding(.leading, Space.gutterTitle).padding(.top, Space.s3)
                    parts(summary, badges)
                        .padding(EdgeInsets(top: 18, leading: Space.gutter, bottom: Space.s10, trailing: Space.gutter))
                }
            } else {
                PageBody {
                    VStack(alignment: .leading, spacing: Space.s8) {
                        YouHead(wearing: badges.wearing, follows: follows)
                        parts(summary, badges)
                    }
                }
                .padding(.vertical, Space.s10)
            }
        }
        .background(layout == .phone ? Palette.page : Palette.canvas)
        .placePage("You")
        .pullsToRefresh { await refresh() }
        .onAppear {
            read()
            askSupport()
        }
        .onDisappear(perform: stop)
        .onChange(of: store.did) { askSupport() }
    }

    private func parts(_ summary: LevelingSummary, _ badges: BadgeGallery) -> some View {
        YouColumns(isPhone: layout == .phone) {
            VStack(alignment: .leading, spacing: 0) {
                YouProgress(summary: summary, badges: badges, streak: streak.streak, again: again)
                YourWeek()
            }
            YouSettingsSection().accessibilitySortPriority(isRailBeside ? 1 : 0)
        }
        .onGeometryChange(for: Bool.self) { [isPhone = layout == .phone] in
            YouColumns(isPhone: isPhone).fits($0.size.width)
        } action: { isRailBeside = $0 }
    }

    private func read() {
        leveling.start()
        streak.start()
        follows.start()
    }

    private func stop() {
        leveling.stop()
        streak.stop()
        follows.stop()
    }

    private func askSupport() {
        if let did = store.did { social.caches.supporters.request([did]) }
    }

    /// Pull to refresh: the account, whether you support the app, and what the
    /// AppView says of you.
    private func refresh() async {
        async let account: Void = store.refresh()
        async let status: Void = support.readStatus(force: true)
        _ = await (account, status)
        stop()
        read()
    }
}

// MARK: - The head

/// Your picture, your name with the badge you wear, your handle, Edit, and who
/// follows you and whom you follow.
private struct YouHead: View {
    let wearing: BadgeLook?
    let follows: YouFollowsModel
    @Environment(AppRouter.self) private var router
    @Environment(AuthSession.self) private var auth
    @Environment(TrackerStore.self) private var store
    @Environment(SupportModel.self) private var support
    @Environment(\.social) private var social
    @Environment(\.layoutMode) private var layout
    @Environment(\.dynamicTypeSize) private var textSize
    /// The app's own profile's picture, once its address is known.
    @State private var ownAvatar: URL?

    var body: some View {
        let session = social?.me()
        let saved = store.profile?.profile
        let profile = EffectiveProfile.resolve(saved, session: session)
        let name = YouSettings.youName(saved, session: session)
        VStack(alignment: .leading, spacing: 0) {
            if textSize.isAccessibilitySize {
                HStack(spacing: gap) {
                    avatar(name.name, profile)
                    Spacer(minLength: 0)
                    edit
                }
                who(name, handle: session?.handle).padding(.top, Space.s2)
                meta
            } else {
                HStack(spacing: gap) {
                    avatar(name.name, profile)
                    who(name, handle: session?.handle).frame(maxWidth: .infinity, alignment: .leading)
                    edit
                }
                // Under the words, not the picture, and clear of the handle's own line.
                meta.padding(.leading, AvatarSize.s60.diameter + gap).padding(.top, isPhone ? 0 : Space.s1)
            }
        }
        .accessibilityElement(children: .contain)
        .resolvesPicture(profile.avatarBlob, to: $ownAvatar)
    }

    private var isPhone: Bool { layout == .phone }
    private var gap: CGFloat { isPhone ? 14 : Space.s5 }

    private func avatar(_ name: String, _ profile: EffectiveProfile) -> some View {
        Avatar(name: name, size: .s60, imageURL: ownAvatar ?? profile.bskyAvatarUrl.flatMap(URL.init(string:)))
    }

    private func who(_ name: YouName, handle: String?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            FlowLayout(spacing: Space.s2, lineSpacing: Space.s1) {
                Text(verbatim: HandleBreaks.text(name.name))
                    .type(isPhone ? .sheet : .titleXL)
                    .foregroundStyle(Palette.ink)
                    .accessibilityLabel(Text(verbatim: name.name))
                    .heading(1)
                    .pageTitle()
                    // The picture's initials are the name again.
                    .alsoCovers { [gap, isUnder = textSize.isAccessibilitySize] name in
                        let side = AvatarSize.s60.diameter
                        return isUnder
                            ? CGRect(x: name.minX, y: name.minY - Space.s2 - side, width: side, height: side)
                            : CGRect(x: name.minX - gap - side, y: name.minY, width: side, height: max(name.height, side))
                    }
                if let wearing {
                    HStack(spacing: 0) { BadgeIcon(wearing.id, size: isPhone ? .small : .head) }
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text(verbatim: "Wearing \(wearing.name)"))
                        .accessibilityAddTraits(.isImage)
                }
                if isSupporter, !isPhone { SupporterBadge() }
            }
            if name.showHandle, let handle {
                Text(verbatim: HandleBreaks.text("@\(handle)"))
                    .type(isPhone ? .secondary : .row, weight: .medium)
                    .foregroundStyle(Palette.dim)
                    .lineLimit(textSize.isAccessibilitySize ? nil : 1)
                    .truncationMode(.tail)
                    .accessibilityLabel(Text(verbatim: "@\(handle)"))
            }
        }
        // Read together: Edit starts higher than the handle, and at the largest
        // text over them both.
        .accessibilityElement(children: .contain)
        .accessibilitySortPriority(1)
    }

    private var edit: some View {
        Button("Edit") { router.openEditProfile() }
            .buttonStyle(.concept(.secondary, size: .sm, pill: true))
            .accessibilityLabel(Text(verbatim: "Edit your profile"))
    }

    /// The two counts wrap as a pair, until the text is too large for one line.
    private var meta: some View {
        FlowLayout(spacing: 14, lineSpacing: 0) {
            if isSupporter, isPhone { SupporterBadge() }
            // By DID: a handle would be looked up first, and offline your own
            // account would be called missing.
            if let actor = store.did {
                if textSize.isAccessibilitySize {
                    counts(actor)
                } else {
                    HStack(spacing: 14) { counts(actor) }.fixedSize()
                }
            }
        }
    }

    @ViewBuilder private func counts(_ actor: String) -> some View {
        CountLink(follows.followers, opens: .profile(actor: actor, tab: .followers))
        CountLink(follows.following, opens: .profile(actor: actor, tab: .following))
    }

    /// The backend's word or the public list's, whichever knows first.
    private var isSupporter: Bool { support.isSupporter || social?.caches.supporters.isSupporter(store.did) ?? false }
}

// MARK: - Your level and badges

private struct YouProgress: View {
    let summary: LevelingSummary
    let badges: BadgeGallery
    let streak: YourStreak?
    let again: LoadRetry
    @Environment(TrackerStore.self) private var store
    @Environment(\.layoutMode) private var layout
    @Environment(\.locale) private var locale
    @AccessibilityFocusState private var isAtLevel: Bool

    var body: some View {
        YouCards(isPhone: isPhone) {
            switch store.status {
            case .ready: cards
            // The level card takes the button's place.
            case .error: LoadFailedView(again: again) { isAtLevel = true }
            default: YouProgressShape(isPhone: isPhone)
            }
        }
    }

    private var isPhone: Bool { layout == .phone }

    @ViewBuilder private var cards: some View {
        let card = YouSettings.levelCardProps(summary, locale: locale)
        let note = YouSettings.streakNote(streak)
        LevelCard(
            level: card.level, title: card.title, xpToNext: card.xpToNext, nextLevel: card.nextLevel, progress: card.progress,
            note: note.isEmpty ? nil : note, tone: isPhone ? .sunken : .surface, target: .navigate(AppRoute.achievements))
            .opens(.achievements)
            .accessibilityFocused($isAtLevel)
        ListRow(
            title: YouSettings.badgesWord(badges.earned.count), a11yValue: "Achievements", target: .navigate(AppRoute.achievements),
            size: .lg, variant: .card
        ) {
            if badges.earned.isEmpty {
                BadgeIcon("firstSteps", locked: true)
            } else {
                BadgeStack(ids: YouSettings.stackOrder(badges.wear, wearing: badges.wearing), ring: isPhone ? Palette.page : Palette.surface)
            }
        } subtitle: {
            EmptyView()
        }
        .background(isPhone ? .clear : Palette.surface, in: .rounded(Radius.button))
    }
}

/// What the two cards hold before the first load, when they would read "Level
/// 1" and "No badges yet".
private struct YouProgressShape: View {
    let isPhone: Bool

    var body: some View {
        LoadingRegion(label: "Loading your level") {
            VStack(spacing: 10) {
                LevelShape(tone: isPhone ? .sunken : .surface)
                HStack(spacing: Space.s3) {
                    SkeletonBlock(height: 34, circle: true)
                    SkeletonBlock(width: .share(0.3), height: 16)
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 60)
                .background(isPhone ? .clear : Palette.surface, in: .rounded(Radius.button))
                .innerRing(Palette.line, width: 1.5, in: .rounded(Radius.button))
            }
        }
    }
}

/// The level card's own shape.
struct LevelShape: View {
    var tone = LevelCardTone.sunken

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            SkeletonBlock(width: .share(0.55), height: 26)
            SkeletonBlock(height: 8, radius: 4)
            SkeletonBlock(width: .share(0.4), height: 13)
        }
        .padding(.vertical, Space.s4)
        .padding(.horizontal, tone == .surface ? 18 : Space.s5)
        .background(tone == .surface ? Palette.surface : Palette.sunken, in: .rounded(Radius.card))
        .innerRing(tone == .surface ? Palette.fill2 : .clear, in: .rounded(Radius.card))
    }
}

// MARK: - Settings

private struct YouSettingsSection: View {
    var body: some View {
        SectionBlock(title: "Settings", action: SectionAction(label: "All settings", target: .navigate(AppRoute.settings))) {
            // The head shows the badge and the handle.
            SettingsRowsView(layout: .list, supporterInHead: true, handleInHead: true)
        }
        .youPanel()
    }
}

extension View {
    /// A section of You or Achievements: the page itself on a phone, a panel on
    /// iPad's canvas.
    func youPanel() -> some View { modifier(YouPanel()) }
}

private struct YouPanel: ViewModifier {
    @Environment(\.layoutMode) private var layout

    func body(content: Content) -> some View {
        if layout == .phone {
            content
        } else {
            content
                .padding(EdgeInsets(top: Space.s3, leading: Space.s5, bottom: Space.s5, trailing: Space.s5))
                .background(Palette.surface, in: .rounded(Radius.cardLarge))
                .innerRing(Palette.fill2, in: .rounded(Radius.cardLarge))
        }
    }
}

// MARK: - The columns

/// Your level, badges and week, then Settings: under them on a phone, and on iPad
/// beside them, on the left, where 560, a gap and the rail fit.
nonisolated struct YouColumns: Layout {
    static let mainMin: CGFloat = 560
    static let gap: CGFloat = Space.s8

    var isPhone: Bool

    func fits(_ width: CGFloat) -> Bool { !isPhone && width >= Self.mainMin + Self.gap + Size.inspectorW }

    private func frames(in width: CGFloat, _ subviews: Subviews) -> [CGRect] {
        guard subviews.count == 2 else {
            return subviews.map { CGRect(origin: .zero, size: $0.sizeThatFits(ProposedViewSize(width: width, height: nil))) }
        }
        func height(_ i: Int, _ width: CGFloat) -> CGFloat { subviews[i].sizeThatFits(ProposedViewSize(width: width, height: nil)).height }
        if fits(width) {
            let main = width - Self.gap - Size.inspectorW
            return [CGRect(x: main + Self.gap, y: 0, width: Size.inspectorW, height: height(0, Size.inspectorW)),
                    CGRect(x: 0, y: 0, width: main, height: height(1, main))]
        }
        let first = height(0, width)
        return [CGRect(x: 0, y: 0, width: width, height: first),
                CGRect(x: 0, y: first + (isPhone ? Space.s5 : Space.s6), width: width, height: height(1, width))]
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 320, height: 0)).width
        return CGSize(width: width, height: frames(in: width, subviews).map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, frames(in: bounds.width, subviews)) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }
}

/// The level card and the badges: one over the other on a phone and in the
/// rail, side by side and equally tall where the page has room for both.
nonisolated struct YouCards: Layout {
    static let badgesMin: CGFloat = 260

    var isPhone: Bool

    private func frames(in width: CGFloat, _ subviews: Subviews) -> [CGRect] {
        func height(_ i: Int, _ width: CGFloat) -> CGFloat { subviews[i].sizeThatFits(ProposedViewSize(width: width, height: nil)).height }
        // What is over the two least widths is shared 3 to 2.
        let spare = width - Size.inspectorW - Space.s4 - Self.badgesMin
        if !isPhone, subviews.count == 2, spare >= 0 {
            let level = Size.inspectorW + spare * 3 / 5, badges = width - Space.s4 - level
            let tall = max(height(0, level), height(1, badges))
            return [CGRect(x: 0, y: 0, width: level, height: tall), CGRect(x: level + Space.s4, y: 0, width: badges, height: tall)]
        }
        let gap: CGFloat = isPhone || width <= Size.inspectorW ? 10 : Space.s4
        var y: CGFloat = 0
        return subviews.indices.map { i in
            let frame = CGRect(x: 0, y: y, width: width, height: height(i, width))
            y = frame.maxY + gap
            return frame
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions(by: CGSize(width: 320, height: 0)).width
        return CGSize(width: width, height: frames(in: width, subviews).map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (subview, frame) in zip(subviews, frames(in: bounds.width, subviews)) {
            subview.place(at: CGPoint(x: bounds.minX + frame.minX, y: bounds.minY + frame.minY), proposal: ProposedViewSize(frame.size))
        }
    }
}
