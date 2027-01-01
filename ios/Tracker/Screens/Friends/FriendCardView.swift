// One person's check-in (docs/ios/port/13-screens-social-you.md §2.6;
// `src/screens/friends/FriendCard.jsx`; D11, DD5): Friends' feed, a profile's
// Check-ins and the check-in's own page. What it says and offers is
// TrackerKit's `FriendsFeed.cardWords` and `FriendCard`; this draws it and
// carries out what is tapped.
//
//     FriendCardView(gated, now: now, moderation: moderation)

import SwiftUI
import TrackerKit

struct FriendCardView: View {
    /// Where its replies are.
    enum Replies {
        /// On the check-in's own page: a phone's feed.
        case page
        /// Under the card, once they are asked for: iPad's feed.
        case inline
        /// Under the card, always: the check-in's own page.
        case open
    }

    private let gated: GatedCard
    private let now: Date
    private let replies: Replies?
    private let headingLevel: Int
    private let countsReady: Bool
    private let metaInHeading: Bool
    private let moderation: ModerationController?
    private let onDeleted: () -> Void
    @Environment(\.social) private var social
    @Environment(\.layoutMode) private var layout

    /// - Parameters:
    ///   - replies: By the layout, where it isn't said.
    ///   - countsReady: The other entries' counts have been read: until they
    ///     have, a figure would be smaller than the feed's.
    ///   - metaInHeading: Its heading says the check-in and the time too, where
    ///     every card is the same person's.
    ///   - moderation: Offers Report and Block on someone else's; the screen
    ///     draws its question. nil, and signed out, there is no More on theirs.
    ///   - onDeleted: You deleted the entry the card stands for.
    init(
        _ gated: GatedCard, now: Date, replies: Replies? = nil, headingLevel: Int = 3, countsReady: Bool = true,
        metaInHeading: Bool = false, moderation: ModerationController?, onDeleted: @escaping () -> Void = {}
    ) {
        self.gated = gated
        self.now = now
        self.replies = replies
        self.headingLevel = headingLevel
        self.countsReady = countsReady
        self.metaInHeading = metaInHeading
        self.moderation = moderation
        self.onDeleted = onDeleted
    }

    var body: some View {
        if let social {
            CardBody(
                cx: social, gated: gated, now: now, replies: replies ?? (layout == .phone ? .page : .inline), headingLevel: headingLevel,
                countsReady: countsReady, metaInHeading: metaInHeading, moderation: moderation, onDeleted: onDeleted)
        }
    }
}

private struct CardBody: View {
    let cx: SocialContext
    let gated: GatedCard
    let now: Date
    let replies: FriendCardView.Replies
    let headingLevel: Int
    let countsReady: Bool
    let metaInHeading: Bool
    let moderation: ModerationController?
    let onDeleted: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.isSignedOut) private var isSignedOut
    @Environment(\.services) private var services
    @Environment(TrackerStore.self) private var store
    @Environment(ToastCenter.self) private var toasts
    @Environment(AppRouter.self) private var router
    @AsModerator private var staff
    @State private var isExpanded = false
    /// Kept once it has been open, so the card's figure stays what it showed.
    @State private var thread: OpenThread?
    @State private var question: PhotoQuestion?
    @FocusState private var isReplying: Bool

    private var card: FeedCardModel { gated.card }
    private var locale: Locale { cx.clock.locale }
    private var mode: CardThread {
        switch shownReplies {
        case .page: .link
        case .inline: .toggle(expanded: isExpanded)
        case .open: .open
        }
    }
    /// A thread opened in a wide window stays open as the window is made
    /// narrower, with what was being written.
    private var shownReplies: FriendCardView.Replies { replies == .page && isExpanded ? .inline : replies }
    private var isOpen: Bool { mode == .open || mode == .toggle(expanded: true) }

    var body: some View {
        let words = FriendsFeed.cardWords(card, now: now, cal: cx.clock.cal, locale: locale, viewer: store.unitsViewer)
        let foot = foot
        let owns = FriendCard.ownEntries(
            card, viewerDid: store.did, trackers: store.trackers, entriesByTracker: store.entriesByTracker, locale: locale,
            viewer: store.unitsViewer)
        let isSupporter = card.actorSupporter == true || cx.caches.supporters.isSupporter(card.actorDid)
        FeedCard(
            name: FriendCard.personName(card), avatarURL: card.actorAvatar.isEmpty ? nil : URL(string: card.actorAvatar),
            nameTarget: nameTarget, meta: words.meta,
            items: words.chips.map { FeedCardItem(id: $0.id, text: $0.text, color: TrackerLabel(rawValue: $0.color)) },
            notes: words.notes.map { FeedCardNote(id: $0.id, tracker: $0.tracker, color: TrackerLabel(rawValue: $0.color), text: $0.text) },
            likes: likes(foot), replies: replies(foot), more: more(owns), headingLevel: headingLevel, metaInHeading: metaInHeading,
            badgeName: isSupporter ? SupporterBadge.word : nil
        ) {
            if isSupporter { SupporterBadge(size: .xs) }
        } thread: {
            if let note = foot.note {
                Text(verbatim: note).type(.caption, weight: .semibold).foregroundStyle(Palette.dim)
                    .fixedSize(horizontal: false, vertical: true)
            } else if foot.showsThread, let thread {
                FeedThreadView(
                    thread: thread, replyTo: FriendCard.replyTo(card, viewerDid: store.did), privacy: FriendCard.privacy(card, owns: owns),
                    moderation: moderation, focus: $isReplying, cx: cx)
            }
        } media: {
            if let route = words.route {
                RouteFigureView(polyline: route.polyline, color: TrackerLabel(rawValue: route.color), label: route.label)
            }
        }
        .onChange(of: isOpen, initial: true) { _, open in setThread(open: open) }
        .onAppear { if isOpen { thread?.start() } }
        .onDisappear { thread?.stop() }
        .onChange(of: card.lead) { _, lead in thread?.model.item = lead }
        .onChange(of: card.actorDid, initial: true) { learnSupport() }
        .onChange(of: card.actorSupporter) { learnSupport() }
        .sheet(item: $question) { DeletePhotosSheet(question: $0) }
    }

    // MARK: The foot

    private var foot: FriendCard.Foot {
        FriendCard.foot(
            card, gate: gated.gate, thread: mode, signedOut: isSignedOut, word: thread?.model.word, likes: store.likes,
            known: cx.appView.live, own: store.ownRecords, unliked: cx.caches.unliked.uris, countsReady: countsReady,
            threadCount: thread?.model.replies.count ?? 0)
    }

    private func setThread(open: Bool) {
        guard open else {
            thread?.stop()
            return
        }
        if thread == nil { thread = OpenThread(cx, item: card.lead) }
        thread?.start()
    }

    private func likes(_ foot: FriendCard.Foot) -> FeedLikes? {
        switch foot.likes {
        case nil: nil
        case .figure(let count)?: .figure(count: count)
        case .button(let count, let isPressed)?:
            FeedLikes(count: count, pressed: isPressed) {
                if isPressed {
                    for uri in foot.likedUris { cx.caches.unliked.unlike(uri, in: store) }
                } else {
                    store.likeSubject(
                        subjectUri: card.lead.uri ?? "", subjectDid: card.actorDid, subjectCollection: FeedService.subjectCollection)
                }
            }
        }
    }

    private func replies(_ foot: FriendCard.Foot) -> FeedReplies? {
        switch foot.replies {
        case nil: nil
        case .figure(let count)?: .figure(count: count)
        case .button(let count)?:
            switch shownReplies {
            case .page: FeedReplies(count: count) { router.openActivity(card.lead.uri ?? "", card: card) }
            case .inline:
                FeedReplies(count: count, expanded: isExpanded) {
                    withAnimation(Motion.sheet.unless(reduceMotion)) { isExpanded.toggle() }
                }
            case .open: FeedReplies(count: count) { isReplying = true }
            }
        }
    }

    // MARK: Whose it is

    private var nameTarget: ActionTarget? {
        if FriendCard.isMine(card, viewerDid: store.did) { return .perform { router.openYou() } }
        guard let did = card.actorDid, !did.isEmpty else { return nil }
        return .perform { router.openProfile(did, hint: FriendCard.person(card)) }
    }

    /// The feed's yes teaches the cache. Its no may be a read that failed, so
    /// only a card that came with neither asks.
    private func learnSupport() {
        guard let did = card.actorDid, !did.isEmpty else { return }
        switch card.actorSupporter {
        case true?: cx.caches.supporters.prime([(did, true)])
        case false?: break
        case nil: cx.caches.supporters.request([did])
        }
    }

    // MARK: More

    private func more(_ owns: [FriendCard.OwnEntry]) -> MoreMenu? {
        if !owns.isEmpty { return MoreMenu(label: FriendCard.ownMenuLabel(owns), items: shown(owns) + deletes(owns)) }
        guard let moderation, !isSignedOut, let did = card.actorDid, !did.isEmpty,
              !FriendCard.isMine(card, viewerDid: store.did) else { return nil }
        let found = FriendCard.reports(card, locale: locale, viewer: store.unitsViewer)
        let reports = found.compactMap {
            ReportItems.item(target: $0.target, viewerDid: store.did, label: $0.label, services: services, router: router)
        }
        return MoreMenu(
            label: FriendCard.theirMenuLabel(card, canReport: !reports.isEmpty),
            items: reports + [moderation.blockItem(FriendCard.person(card), separated: reports.count > 1)] + staffItems(found, did))
    }

    /// A moderator's part of the menu (web D-64): each check-in on the card
    /// to hide, then the two that act on the account. Nothing for anyone else.
    private func staffItems(_ found: [FriendCard.Report], _ did: String) -> [MenuItem] {
        guard let staff else { return [] }
        let hides = found.enumerated().flatMap { n, report in
            staff.items(report.target, account: false, label: found.count == 1 ? "" : report.target.label ?? "", separated: n == 0)
        }
        let person = FriendCard.person(card)
        let account = ReportTarget(type: ReportType.account.rawValue, did: did, handle: person.handle, name: person.name)
        return hides + staff.items(account, named: true, separated: hides.isEmpty)
    }

    private func shown(_ owns: [FriendCard.OwnEntry]) -> [MenuItem] {
        FriendCard.choosable(owns).map { own in
            MenuItem(title: own.visibilityLabel(single: owns.count == 1), icon: own.isPublic ? .eyeOff : .globe) {
                let next: TrackerVisibility = own.isPublic ? .unlisted : .public
                guard store.setEntryVisibility(own.tracker, entry: own.entry, visibility: next).ok else { return }
                toasts.push(own.visibilityToast(public: next == .public), ttl: FriendCard.visibilityToastTTL)
            }
        }
    }

    private func deletes(_ owns: [FriendCard.OwnEntry]) -> [MenuItem] {
        let follows = !FriendCard.choosable(owns).isEmpty
        return owns.enumerated().map { at, own in
            MenuItem(title: own.deleteLabel, icon: .close, role: .destructive, separated: at == 0 && follows) { Task { await delete(own) } }
        }
    }

    private func delete(_ own: FriendCard.OwnEntry) async {
        let title = own.entry.value["title"]?.stringValue ?? ""
        let done = await EntryActions.deleteEntry(own.tracker, own.entry, actions: store, toast: { words, kind, ttl, action in
            if let ttl { toasts.push(words, kind, ttl: ttl, action: action) } else { toasts.push(words, kind, action: action) }
        }, confirm: { photos in await PhotoQuestion.ask(title: title, photos: photos) { question = $0 } })
        if done, own.item.uri == card.lead.uri { onDeleted() }
    }
}
