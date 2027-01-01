// The top of someone's profile (docs/ios/port/13-screens-social-you.md §5.3;
// `Head` in `src/screens/profile/Profile.jsx`; artboard D15): their picture,
// name and handle, what they wrote, their level and streak, who follows whom,
// then Follow and Share. The bar over it has everything else in its More.

import SwiftUI
import TrackerKit

struct ProfileHeader: View {
    let page: ProfileModel
    /// As the address has it, which the lists of people keep.
    let actor: String
    let focus: AccessibilityFocusState<BlockFocus?>.Binding
    @Binding var isNameUnder: Bool
    @Environment(\.layoutMode) private var layout
    @Environment(\.isSignedOut) private var isSignedOut
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let isHidden = page.blocks.hidden
        VStack(alignment: .leading, spacing: 0) {
            // An account a moderator stopped showing has no face, name or
            // handle here for anyone but a moderator (web D-64).
            if !page.isNameless { ProfilePhoto(did: page.did, profile: page.profile, size: .s76) }
            name.padding(.top, page.isNameless ? 0 : Space.s3)
            handle
            standing
            if !page.profile.description.isEmpty, !isHidden {
                Text(verbatim: page.profile.description).type(.body).foregroundStyle(Palette.ink).padding(.top, Space.s2)
            }
            if !isHidden {
                facts.padding(.top, 10)
                if !isSignedOut { actions.padding(.top, Space.s2) }
            }
        }
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: Who

    @ViewBuilder private var name: some View {
        let role: TypeRole = layout == .phone ? .subtitle : .title
        if page.isLoading, page.profile.displayName.isEmpty, page.handle.isEmpty {
            SkeletonBlock(width: 180, height: 28)
                .frame(height: role.spec.line)
                .accessibilityElement()
                .accessibilityLabel(Text(verbatim: "Loading the profile"))
                .accessibilityAddTraits(.isHeader).accessibilityHeading(.h1)
                .pageTitle()
        } else {
            Text(verbatim: ProfilePage.title(displayName: page.profile.displayName, handle: page.handle))
                .type(role).foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader).accessibilityHeading(.h1)
                .pageTitle()
                // The picture over it, whose initials are the name again.
                .alsoCovers { name in
                    let side = AvatarSize.s76.diameter
                    return CGRect(x: name.minX, y: name.minY - Space.s3 - side, width: side, height: side)
                }
                .onScrollVisibilityChange(threshold: 0.2) { isNameUnder = !$0 }
        }
    }

    @ViewBuilder private var handle: some View {
        switch ProfilePage.handleLine(did: page.did, handle: page.handle, loading: page.isLoading, nameless: page.isNameless) {
        case .line(let line):
            Text(verbatim: HandleBreaks.text(line)).type(.secondary, weight: .medium).foregroundStyle(Palette.dim)
                .accessibilityLabel(Text(verbatim: line))
        case .waiting: SkeletonBlock(width: 150, height: 14).padding(.top, Space.s1).accessibilityHidden(true)
        case .none: EmptyView()
        }
    }

    /// For a moderator alone: what stands against an account whose page
    /// still opens, "Kept off feeds". The person isn't told, so nobody else,
    /// and never they, sees it.
    @ViewBuilder private var standing: some View {
        if let line = page.standingLine {
            HStack(spacing: Space.s1) {
                ConceptIconView(.eyeOff, size: 14).accessibilityHidden(true)
                Text(verbatim: line).type(.secondary, weight: .medium)
            }
            .foregroundStyle(Palette.dim)
            .padding(.top, Space.s1)
            .accessibilityElement(children: .combine)
        }
    }

    // MARK: What is known of them

    /// The chips, then the two counts: each group goes to a line whole, so a
    /// phone never leaves one count alone on its own.
    private var facts: some View {
        let level = FriendsProfile.levelChip(xp: page.level.map { Double($0.xp) })
        let streak = page.streak.map { FriendsProfile.streakWords(length: $0.length, unit: $0.unit) } ?? ""
        return FlowLayout(spacing: 14, lineSpacing: 2) {
            if page.isLevelLoading || !level.isEmpty || !streak.isEmpty || page.isSupporter {
                FlowLayout(spacing: 6) {
                    // Where the level goes, about as wide, so the counts hardly
                    // move when it lands.
                    if page.isLevelLoading { SkeletonBlock(width: 128, height: 28, radius: 14).accessibilityHidden(true) }
                    if !level.isEmpty { Chip(level, tone: .neutral, size: .sm) }
                    if !streak.isEmpty { Chip(streak, tone: .neutral, size: .sm) }
                    if page.isSupporter { SupporterBadge(size: .sm) }
                }
            }
            let counts = textSize.isAccessibilitySize
                ? AnyLayout(FlowLayout(spacing: 14, lineSpacing: 0)) : AnyLayout(HStackLayout(spacing: 14))
            counts {
                CountLink(page.followers, opens: .profile(actor: actor, tab: .followers))
                CountLink(page.following, opens: .profile(actor: actor, tab: .following))
            }
        }
    }

    private var actions: some View {
        let name = page.profile.displayName, said = name.isEmpty ? page.handle.isEmpty ? nil : "@\(page.handle)" : name
        return HStack(spacing: Space.s2) {
            FollowButton(did: page.did, name: said, size: .md, full: true).accessibilityFocused(focus, equals: .follow)
            ShareProfile(page: page, variant: .fill, size: .md)
        }
        .frame(maxWidth: layout == .phone ? .infinity : 420)
        // A row of boxes: on a phone it starts where the tabs and tiles do,
        // out from the words, which stand where a phone's titles do.
        .padding(.leading, layout == .phone ? Space.gutter - Space.gutterTitle : 0)
    }
}

/// Someone's picture: their app profile's, which is on their own server, else
/// their Bluesky one, else their initials.
struct ProfilePhoto: View {
    let did: String
    let profile: EffectiveProfile
    var size: AvatarSize = .s40
    @Environment(\.services) private var services
    @State private var own: URL?

    var body: some View {
        Avatar(name: profile.displayName, size: size, imageURL: profile.avatarBlob == nil ? profile.bskyAvatarUrl.flatMap(URL.init) : own)
            .task(id: profile.avatarBlob?.cid) {
                guard let blob = profile.avatarBlob, let services else {
                    own = nil
                    return
                }
                var image = EntryImage()
                image.image = blob
                let found = await services.images.resolveImageUrl(did: did, image: image)
                if !Task.isCancelled { own = found }
            }
    }
}

/// The system's share sheet with their page, which is credited to you when
/// someone joins from it. Nothing where the build has no web app to link to.
private struct ShareProfile: View {
    let page: ProfileModel
    let variant: IconButtonVariant
    let size: IconButtonSize
    @Environment(AuthSession.self) private var auth
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.services) private var services

    var body: some View {
        if let url {
            ShareLink(item: url, preview: SharePreview(title)) { IconButtonFace(.share, variant: variant, size: size, iconSize: 20) }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: "Share profile"))
        }
    }

    private var title: String { ProfilePage.shareTitle(displayName: page.profile.displayName, handle: page.handle) }

    private var url: URL? {
        services.flatMap { ShareActions(config: $0.config, toasts: toasts).profileLink(page.person, auth.session) }
    }
}

// MARK: - The bar

/// What the bar offers: More, and signed out Share too, since there is no
/// Follow to stand beside.
struct ProfileTools: ToolbarContent {
    let page: ProfileModel
    let moderation: ModerationController
    let focus: AccessibilityFocusState<BlockFocus?>.Binding

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) { ProfileToolButtons(page: page, moderation: moderation, focus: focus) }
    }
}

private struct ProfileToolButtons: View {
    let page: ProfileModel
    let moderation: ModerationController
    let focus: AccessibilityFocusState<BlockFocus?>.Binding
    @Environment(AppRouter.self) private var router
    @Environment(TrackerStore.self) private var store
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.services) private var services
    @Environment(\.isSignedOut) private var isSignedOut
    @Environment(\.openURL) private var openURL
    @AsModerator private var staff

    var body: some View {
        let report = reportItem, blocks = page.blocks
        if isSignedOut, !blocks.hidden { ShareProfile(page: page, variant: .bare, size: .sm) }
        MoreMenu(
            label: ProfilePage.menuLabel(page.person, signedOut: isSignedOut, report: report != nil, blocks: blocks),
            items: isSignedOut ? [bluesky(separated: false)]
                : [report, block(blocks), invite(blocks)].compactMap(\.self) + staffItems + [bluesky(separated: true)])
    }

    /// A moderator's items (web D-64), before the way out to Bluesky.
    private var staffItems: [MenuItem] {
        let person = page.person
        return staff?.items(ReportTarget(type: ReportType.account.rawValue, did: person.did, handle: person.handle, name: person.name)) ?? []
    }

    private var reportItem: MenuItem? {
        let person = page.person
        return ReportItems.item(
            target: ReportTarget(type: ReportType.account.rawValue, did: person.did, handle: person.handle, name: person.name), viewerDid: store.did,
            label: "Report \(Moderation.personWords(person))", services: services, router: router)
    }

    private func block(_ blocks: ProfilePage.Blocks) -> MenuItem {
        let person = page.person
        guard blocks.iBlocked else { return moderation.blockItem(person, staying: true) }
        return MenuItem(title: "Unblock \(Moderation.personWords(person))", icon: .block) {
            page.unblockWithUndo(store: store, toasts: toasts) { focus.wrappedValue = .unblock }
        }
    }

    private func invite(_ blocks: ProfilePage.Blocks) -> MenuItem? {
        guard !blocks.hidden else { return nil }
        var person = page.person
        person.avatar = page.profile.bskyAvatarUrl
        return MenuItem(title: "Invite to a challenge", icon: .trophy) { router.openNewChallenge(invite: [person]) }
    }

    private func bluesky(separated: Bool) -> MenuItem {
        MenuItem(title: "Open on Bluesky", icon: .globe, separated: separated) {
            if let url = URL(string: ProfilePage.blueskyURL(did: page.did, handle: page.handle)) { openURL(url) }
        }
    }
}
