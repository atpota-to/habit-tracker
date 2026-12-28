// Blocked accounts (docs/ios/port/13-screens-social-you.md §17;
// `src/screens/settings/Blocked.jsx`): who you blocked, each with Unblock,
// which counts at once and offers Undo. With your Bluesky blocks counted here
// (D-36) the list has the ones who use the app, a line says how many more
// there are, and an Unblock says it changed only here.

import SwiftUI
import TrackerKit

struct BlockedAccountsView: View {
    @Environment(\.social) private var social
    @Environment(TrackerStore.self) private var store
    @Environment(LoadErrorCenter.self) private var loadErrors

    var body: some View {
        ScreenScaffold("Blocked accounts", isRoot: false) {
            if let social { Blocked(social: social, again: LoadRetry(center: loadErrors, store: store)) }
        }
        .environment(\.pageColumn, SettingsMeasure.column)
    }
}

private struct Blocked: View {
    private let social: SocialContext
    @State private var people: PeopleNamesModel
    @State private var again: LoadRetry
    @AccessibilityFocusState private var focused: String?
    @Environment(TrackerStore.self) private var store
    @Environment(SyncStatus.self) private var sync
    @Environment(AppRouter.self) private var router
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.pageOfPlace) private var page
    @Environment(\.storeClock) private var clock

    init(social: SocialContext, again: LoadRetry) {
        self.social = social
        let store = social.store
        _people = State(initialValue: PeopleNamesModel(social) { store.graph.blocks })
        _again = State(initialValue: again)
    }

    var body: some View {
        let people = store.graph, dids = people.blocks, own = store.ownGraph(.block)
        let elsewhere = BskyGraph.blockedElsewhere(people, locale: clock.locale)
        let isUnloaded = dids.isEmpty && (own == .failed || own == .offline)
        Group {
            if isUnloaded {
                EmptyState(
                    title: "Your blocks didn’t load",
                    message: sync.online ? "Check the connection and try again." : "They load when you’re back online.", icon: .alert, live: true
                ) {
                    if sync.online {
                        Button("Try again") { again.press() }
                            .buttonStyle(.concept(.secondary, busy: again.isBusy(storeRetrying: store.retrying), busyLabel: "Loading"))
                    }
                }
                // A second failure is said again.
                .id(again.attempt)
            } else if dids.isEmpty, own == .wait {
                LoadingRegion(label: "Loading your blocks") { SkeletonRow().settingsPanel() }
            } else if dids.isEmpty {
                EmptyState(
                    title: elsewhere == nil ? "No one is blocked" : "No one here is blocked",
                    message: elsewhere
                        ?? "Block someone from their profile. Neither of you then sees the other’s activity, likes or replies here.",
                    icon: .block)
            } else {
                VStack(alignment: .leading, spacing: Space.s4) {
                    ConceptList(label: dids.count == 1 ? "One blocked account" : "\(dids.count) blocked accounts") {
                        ForEach(dids, id: \.self, content: row)
                    }
                    .settingsPanel()
                    if let elsewhere { SheetNote(elsewhere) }
                    PrivacyNote(kind: .public) {
                        Text("Blocks are public records, as on Bluesky: anyone can see who you blocked.")
                    }
                }
            }
        }
        .onChange(of: [isUnloaded, again.pressing, store.retrying], initial: true) {
            again.cardShown(isUnloaded, on: page, storeRetrying: store.retrying)
        }
        // A Try again that landed took its button: VoiceOver waits on the title.
        .onChange(of: isUnloaded) { was, _ in if was, again.attempt > 0 { router.focus.focusTitle() } }
        .onAppear { people.start() }
        .onDisappear {
            people.stop()
            again.cardShown(false, storeRetrying: false)
        }
    }

    private func row(_ did: String) -> some View {
        let person = people.person(did)
        let words = YouSettings.blockedAccountWords(did, handle: person.handle, displayName: person.displayName)
        let actor = person.handle.isEmpty ? did : person.handle
        return ListRow(title: words.name, subtitle: words.sub, target: .perform { router.openProfile(actor) }) {
            Avatar(
                name: person.displayName.isEmpty ? person.handle : person.displayName, initials: words.initials, size: .s40,
                imageURL: URL(string: person.avatar))
        } trailing: {
            Button("Unblock") { unblock(did, words.who) }
                .buttonStyle(.concept(.secondary, size: .sm))
                .accessibilityLabel(Text(verbatim: "Unblock \(words.who)"))
                .accessibilityFocused($focused, equals: did)
        }
        .opens(.profile(actor: actor, tab: nil))
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            Button("Unblock") { unblock(did, words.who) }.swipeTint().accessibilityLabel(Text(verbatim: "Unblock \(words.who)"))
        }
    }

    private func unblock(_ did: String, _ who: String) {
        let at = store.graph.blocks.firstIndex(of: did) ?? 0
        // Asked before it goes.
        let toast = store.blueskyHas(.block, did) ? BskyGraph.still(.block, who) : "Unblocked \(who)."
        if let me = store.did { social.caches.blockEdges.forgetBlock(of: did, by: me) }
        store.unblockUser(did)
        // The row takes its button with it: VoiceOver goes on to the next
        // one's, else the last one's, else the title.
        let left = store.graph.blocks
        if left.isEmpty { router.focus.focusTitle() } else { focused = left[min(at, left.count - 1)] }
        toasts.push(toast, ttl: .milliseconds(6000), action: ToastAction(label: "Undo") {
            store.blockUser(did)
            focused = did
        })
    }
}
