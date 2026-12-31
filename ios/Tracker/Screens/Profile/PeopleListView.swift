// Who follows someone, or whom they follow (docs/ios/port/
// 13-screens-social-you.md §5.8; `PeopleList` in
// `src/screens/profile/Profile.jsx`; not drawn): a row each, opening their
// profile, with Follow at its end and under a swipe. Your own following is your
// follow records, so it is there offline.

import SwiftUI
import TrackerKit

struct PeopleListView: View {
    /// A DID or a handle.
    let actor: String
    /// `.followers` or `.following`.
    let list: ProfileTab

    var body: some View {
        AccountPage(actor: actor) { did in PeopleScreen(did: did, actor: actor, isFollowing: list == .following) }
    }
}

private struct PeopleScreen: View {
    let did: String
    let actor: String
    let isFollowing: Bool
    @Environment(AppRouter.self) private var router
    @Environment(\.social) private var social
    @State private var page: PeopleListModel?
    /// Where VoiceOver goes when a block is undone, and undone again.
    @AccessibilityFocusState private var focus: BlockFocus?

    var body: some View {
        let list = ProfilePage.People(following: isFollowing, mine: page?.list.mine ?? false)
        ScreenScaffold(list.title, description: list.mine ? nil : page?.whose, isRoot: false, bodyTop: Space.s4) {
            if let page { PeopleRows(page: page, focus: $focus) }
        }
        .environment(\.pageColumn, 720)
        .pullsToRefresh { await page?.profile.refresh() }
        .onAppear {
            if page == nil, let social {
                let hint = ProfilePage.hint(did: did, actor: actor, person: router.hints.takeProfile(actor))
                page = PeopleListModel(social, did: did, following: isFollowing, hint: hint)
            }
            page?.start()
        }
        .onDisappear { page?.stop() }
    }
}

private extension PeopleListModel {
    /// Under the title: whose list it is, once that is known.
    var whose: String? {
        let name = profile.profile.displayName
        return !name.isEmpty ? name : profile.handle.isEmpty ? nil : "@\(profile.handle)"
    }
}

private struct PeopleRows: View {
    let page: PeopleListModel
    let focus: AccessibilityFocusState<BlockFocus?>.Binding

    var body: some View {
        if !page.list.mine, page.profile.blocks.hidden {
            BlockedProfile(page: page.profile, focus: focus)
        } else {
            switch page.state {
            case .loading: LoadingRegion(label: page.list.loadingLabel) { ForEach(0..<3, id: \.self) { _ in SkeletonRow() } }
            case .empty(let empty):
                ProfileEmptyState(empty, icon: .people, busy: page.profile.isLoading || page.profile.blocks.busy, retry: page.retry)
            case .nobody(let words): EmptyState(title: words.title, message: words.text, icon: .people)
            case .people:
                ConceptList(label: page.list.title) { ForEach(page.rows) { PersonRow(person: $0) } }
            }
        }
    }
}

private struct PersonRow: View {
    let person: PeopleListModel.Row
    @Environment(AppRouter.self) private var router
    @Environment(\.isSignedOut) private var isSignedOut

    var body: some View {
        let words = ProfilePage.personRow(did: person.did, displayName: person.displayName, handle: person.handle)
        ListRow(
            title: words.title, subtitle: words.subtitle.isEmpty ? nil : words.subtitle, chevron: false, target: target,
            leading: {
                Avatar(name: person.displayName.isEmpty ? person.handle : person.displayName, imageURL: URL(string: person.avatar))
            },
            trailing: {
                if !person.you, !isSignedOut {
                    FollowButton(did: person.did, name: words.named.isEmpty ? nil : words.named, size: .sm, variant: .secondary)
                }
            }
        )
        .opens(.profile(actor: person.did, tab: nil))
        .followSwipe(person.you ? nil : person.did, name: words.named.isEmpty ? nil : words.named)
    }

    private var target: ActionTarget {
        .perform {
            if person.you { return _ = router.openYou() }
            router.openProfile(person.did, hint: PersonRef(did: person.did, handle: person.handle, name: person.displayName, avatar: person.avatar))
        }
    }
}

#if DEBUG
#Preview("PeopleListView") {
    NavigationStack { PeopleListView(actor: "did:plc:mira", list: .followers) }.appEnvironment(.preview())
}
#endif
