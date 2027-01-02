// Someone's profile (docs/ios/port/13-screens-social-you.md §5;
// `src/screens/profile/Profile.jsx`; artboard D15): who they are, then their
// public trackers, their check-ins or the badge they wear. A block between the
// two of you hides all of it but the head. What it draws is `ProfileModel`'s
// and what it says `ProfilePage`'s.

import SwiftUI
import TrackerKit

struct ProfileView: View {
    /// A DID or a handle.
    let actor: String
    /// Nil is Trackers.
    let tab: ProfileTab?

    var body: some View {
        AccountPage(actor: actor) { did in ProfileScreen(did: did, actor: actor, tab: tab ?? .trackers) }
            .environment(\.pageColumn, 800)
    }
}

/// A page about the account an address names, once it is known whose it is.
struct AccountPage<Content: View>: View {
    let actor: String
    @ViewBuilder let content: (_ did: String) -> Content
    @Environment(AppRouter.self) private var router

    var body: some View {
        // Your own handle needs no looking up: the session has your DID.
        let me = router.me()
        ActorReader(actor: RouteParser.isMe(actor, me) ? me?.did ?? actor : actor) { lookup, retry in
            if case .ready(let did) = lookup {
                content(did).id(did)
            } else {
                MissingAccount(actor: actor, lookup: lookup, retry: retry)
                    .preference(key: NamesNobody.self, value: lookup == .missing)
            }
        }
    }
}

private struct MissingAccount: View {
    let actor: String
    let lookup: ActorLookup
    let retry: () -> Void
    @Environment(SyncStatus.self) private var sync

    var body: some View {
        ScreenScaffold(ProfilePage.missingTitle(actor, resolving: lookup == .resolving || lookup == .failed), isRoot: false) {
            switch lookup {
            case .ready, .resolving:
                LoadingRegion(label: "Finding the account") { SkeletonText(lines: 3) }
            case .failed:
                MissingRecordView(ProfilePage.unanswered, onRetry: retry)
            case .missing, .offline:
                let words = ProfilePage.missing(actor, online: sync.online)
                EmptyState(title: words.title, message: words.text, icon: .people, live: true)
            }
        }
    }
}

private struct ProfileScreen: View {
    let did: String
    let actor: String
    @Environment(AppRouter.self) private var router
    @Environment(\.social) private var social
    @State private var page: ProfileModel?
    @State private var tab: ProfileTab

    init(did: String, actor: String, tab: ProfileTab) {
        self.did = did
        self.actor = actor
        _tab = State(initialValue: tab)
    }

    var body: some View {
        ProfileContent(page: page, actor: actor, tab: tab, onTab: show)
            .onAppear {
                if page == nil, let social {
                    let hint = ProfilePage.hint(did: did, actor: actor, person: router.hints.takeProfile(actor))
                    page = ProfileModel(social, did: did, tab: tab, hint: hint)
                }
                page?.start()
            }
            .onDisappear { page?.stop() }
    }

    /// In place, and never a page of its own to go back through.
    private func show(_ next: ProfileTab) {
        router.replaceTop(route(tab), with: route(next))
        tab = next
        page?.tab = next
    }

    private func route(_ tab: ProfileTab) -> AppRoute { .profile(actor: actor, tab: tab == .trackers ? nil : tab) }
}

private struct ProfileContent: View {
    let page: ProfileModel?
    let actor: String
    let tab: ProfileTab
    let onTab: (ProfileTab) -> Void
    @Environment(\.layoutMode) private var layout
    @State private var moderation = ModerationController()
    /// The name has scrolled up under the bar, which then says it.
    @State private var isNameUnder = false
    /// Where VoiceOver goes once the button it was on has gone.
    @AccessibilityFocusState private var focus: BlockFocus?

    private static let top = "top"

    var body: some View {
        ScrollView {
            if let page {
                PageBody {
                    ProfileHeader(page: page, actor: actor, focus: $focus, isNameUnder: $isNameUnder)
                        .padding(.top, layout == .phone ? 6 : Space.s2)
                        // Past the content's edge, where a phone's titles stand.
                        .padding(.leading, layout == .phone ? Space.gutterTitle - Space.gutter : 0)
                    if page.blocks.hidden {
                        BlockedProfile(page: page, focus: $focus).padding(.top, contentGap)
                    } else {
                        tabs.padding(.top, layout == .phone ? Space.s4 : Space.s6)
                        content(page).padding(.top, contentGap)
                    }
                }
                .padding(.bottom, layout == .phone ? Space.s10 : Space.s12)
            }
        }
        .background(layout == .phone ? Palette.page : Palette.canvas)
        .toolbar { if let page { ProfileTools(page: page, moderation: moderation, focus: $focus) } }
        .subPage(title, titleInBar: isNameUnder)
        .pullsToRefresh { await page?.refresh() }
        .moderation(moderation)
    }

    private var title: String { page.map { ProfilePage.title(displayName: $0.profile.displayName, handle: $0.handle) } ?? "" }
    private var contentGap: CGFloat { layout == .phone ? Space.s3 : Space.s4 }

    private var tabs: some View {
        Segmented(
            kind: .nav, items: Self.items, selection: tab, onChange: onTab, label: "Profile"
        )
        .frame(maxWidth: layout == .phone ? .infinity : 420)
    }

    private static let items: [SegmentItem<ProfileTab>] = FriendsProfile.profileTabs.map { SegmentItem(value: $0.value, title: $0.label) }

    @ViewBuilder private func content(_ page: ProfileModel) -> some View {
        switch tab {
        case .checkIns: ProfileCheckinsTab(page: page, moderation: moderation)
        case .badges: ProfileBadgesTab(page: page)
        case .trackers, .followers, .following: ProfileTrackersTab(page: page)
        }
    }
}

// MARK: - A block

/// What VoiceOver moves to when a block comes or goes.
enum BlockFocus: Hashable { case follow, unblock }

/// A blocked pair's page: yours to undo, or theirs, which says only that it
/// isn't there.
struct BlockedProfile: View {
    let page: ProfileModel
    let focus: AccessibilityFocusState<BlockFocus?>.Binding
    @Environment(ToastCenter.self) private var toasts
    @Environment(TrackerStore.self) private var store

    var body: some View {
        if page.blocks.down {
            // A moderator stopped showing the account (web D-66).
            TakenDownView(noun: "profile", target: page.takenTarget, stopped: true)
        } else {
            pair
        }
    }

    @ViewBuilder private var pair: some View {
        let blocked = ProfilePage.blocked(page.blocks, page.person)
        EmptyState(title: blocked.words.title, message: blocked.words.text, icon: .block, live: !blocked.unblock) {
            if blocked.unblock {
                Button("Unblock") {
                    page.unblockWithUndo(store: store, toasts: toasts) { focus.wrappedValue = .unblock }
                    focus.wrappedValue = .follow
                }
                .buttonStyle(.concept(.secondary, size: .sm))
                .accessibilityFocused(focus, equals: .unblock)
            }
        }
    }
}

extension ProfileModel {
    /// Pull to refresh: reads them again, until that has answered.
    func refresh() async {
        retry()
        for await isBusy in Observations({ [weak self] in self?.isLoading ?? false }) where !isBusy { return }
    }

    /// Unblocks them and says so with Undo. The page comes back under the toast.
    ///
    /// - Parameter undone: Undo has blocked them again.
    func unblockWithUndo(store: TrackerStore, toasts: ToastCenter, undone: @escaping @MainActor @Sendable () -> Void = {}) {
        let did = did
        BlockWithUndo.unblock(person, store: store, toasts: toasts, unblock: unblock) {
            store.blockUser(did)
            undone()
        }
    }
}

// MARK: - Nothing to show

/// A tab or a list with nothing in it, in the words what is known allows, and
/// Try again after a read that failed.
struct ProfileEmptyState: View {
    private let empty: ProfilePage.Empty
    private let icon: ConceptIcon
    private let busy: Bool
    private let retry: () -> Void

    /// - Parameter icon: For when nothing went wrong.
    init(_ empty: ProfilePage.Empty, icon: ConceptIcon, busy: Bool, retry: @escaping () -> Void) {
        self.empty = empty
        self.icon = icon
        self.busy = busy
        self.retry = retry
    }

    var body: some View {
        EmptyState(
            title: empty.words.title, message: empty.words.text, icon: empty.retry ? .alert : empty.offline ? .offline : icon,
            live: empty.live) {
            if empty.retry { TryAgainButton(size: .sm, onRetry: retry, busy: busy, busyLabel: ProfilePage.retryBusy) }
        }
    }
}

#if DEBUG
#Preview("ProfileView") {
    NavigationStack { ProfileView(actor: "did:plc:mira", tab: nil) }.appEnvironment(.preview())
}
#endif
