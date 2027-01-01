// A challenge's page (docs/ios/port/13-screens-social-you.md §7, artboard D13;
// `src/screens/challenge/Challenge.jsx#Page`): your place in its colour, the
// standings under it, whom it invites, its notes, and at the foot Invite beside
// what logs for it, or Join. On iPad the head is a card, the foot stands under
// it, and what you count it with is in a rail. A visitor reads it and nothing
// more.

import SwiftUI
import TrackerKit

struct ChallengePageView: View {
    @Bindable var model: ChallengePageModel
    let challenge: ChallengeRef
    @TrackerPageModel private var trackers
    @SupportOffered private var canSupport
    /// The invite's post, which opens once its sheet has gone.
    @State private var invite: SharePayload?
    @State private var isLinkTaken = false
    @Environment(\.layoutMode) private var layout
    @Environment(\.isSignedOut) private var isSignedOut
    @Environment(\.storeClock) private var clock
    @Environment(AppRouter.self) private var router
    @Environment(TrackerStore.self) private var store

    var body: some View {
        MinuteClock { now in page(now) }
            .haptic(.success, trigger: model.joins)
    }

    private func page(_ now: Date) -> some View {
        let read = read(now), facts = read.facts, color = TrackerLabel(rawValue: model.color(challenge))
        let isPhone = layout == .phone
        let foot = ChallengePage.foot(facts, now: now, cal: clock.cal), notice = ChallengePage.notice(facts, now: now, cal: clock.cal)
        let actions = ChallengeFootView(model: model, foot: foot, main: read.main, tracker: facts.tracker, color: color,
                                        size: isPhone ? .lg : .md)
        return SolidPage(name, label: color) {
            ChallengeHead(facts: facts, name: name, color: color, now: now)
        } panel: {
            if let notice { ChallengeNotice(notice: notice) }
            if !isPhone, !foot.isEmpty {
                actions.frame(maxWidth: 560, alignment: .leading).padding(.top, Space.s4).padding(.bottom, Space.s6)
            }
            // One column of notes for both, so a window made narrower keeps the
            // one being written.
            PageColumns {
                MainColumn {
                    VStack(alignment: .leading, spacing: isPhone ? Space.s5 : Space.s4) {
                        ChallengeStandingsView(model: model, facts: facts, color: color, now: now)
                        if isPhone { ChallengeInvitedView(people: model.invited) }
                        ChallengeNotesView(model: model, facts: facts, now: now)
                    }
                }
                if !isPhone { ChallengeRail(facts: facts, people: model.invited) }
            }
            .padding(.top, isPhone && notice == nil ? -2 : 0)
            .padding(.bottom, isPhone ? Space.s8 : 0)
        }
        .toolbar { if !isSignedOut { ChallengeTools(model: model, challenge: challenge, facts: facts, now: now) } }
        .pageFootBar(isShown: isPhone && !foot.isEmpty) { actions }
        .saysLoadError(notice?.isFailure == true)
        .pullsToRefresh { await store.refresh() }
        .onChange(of: facts.placeUnknown, initial: true) { _, unknown in if !unknown { takeLink(facts, now) } }
        .sheet(item: $model.sheet, onDismiss: post) { sheet in
            switch sheet {
            case .join: JoinChallengeSheet(model: model, challenge: challenge)
            case .invite: InviteToChallengeSheet(model: model, challenge: challenge) { invite = $0 }
            case .edit: EditChallengeSheet(model: model, facts: facts, now: now)
            case .leave: LeaveChallengeSheet(model: model, facts: facts)
            case .delete: DeleteChallengeSheet(model: model, value: challenge.challenge)
            }
        }
    }

    private var name: String { ChallengeRowReading.name(challenge) }

    /// What the page says, and the tracker's own main action when it has one.
    private func read(_ now: Date) -> (facts: ChallengePage.Facts, main: FootAction?) {
        var main: FootAction?
        let facts = model.facts(challenge, now: now) { tracker in
            var foot = trackers.foot(tracker, now: now)
            // Said under the standings; the foot has it only where the app can
            // be supported from here.
            if foot.main?.kind == .support, !canSupport { foot = PageFoot() }
            main = foot.main
            return foot
        }
        return (facts, main)
    }

    /// A link that asks to join opens the sheet, once your place is known.
    private func takeLink(_ facts: ChallengePage.Facts, _ now: Date) {
        guard !isLinkTaken, !isSignedOut else { return }
        isLinkTaken = true
        if router.hints.takeJoin(model.uri) { model.joinFromLink(facts, now: now) }
#if DEBUG
        PreviewChallenge.open(model, facts, now: now)
#endif
    }

    private func post() {
        guard let invite else { return }
        self.invite = nil
        router.overlays.openCompose(invite)
    }
}

extension ChallengePage.Notice {
    fileprivate var isFailure: Bool { if case .failed = self { true } else { false } }
}

// MARK: - The head

private struct ChallengeHead: View {
    let facts: ChallengePage.Facts
    let name: String
    let color: TrackerLabel?
    let now: Date
    @Environment(\.storeClock) private var clock
    @Environment(TrackerStore.self) private var store

    var body: some View {
        let words = DateWords(locale: clock.locale, cal: clock.cal), viewer = store.unitsViewer, v = facts.value
        let figure = ChallengePage.figure(facts, now: now, cal: clock.cal, locale: clock.locale, viewer: viewer)
        let pace = ChallengePage.pace(facts, now: now, words: words, locale: clock.locale, viewer: viewer)
        SolidHero(
            color: color,
            eyebrow: Groups.eyebrowFor(
                space: facts.inSpace, atGroup: facts.inAtGroup, visibility: v.raw["visibility"]?.stringValue, count: facts.peopleIn),
            // No lock on a group anyone may be able to join, as on Friends' strip.
            eyebrowIcon: facts.inAtGroup ? nil : facts.inSpace ? .lock : .globe, title: name, size: .challenge,
            description: Groups.ruleSentence(v, now: now, words: words, cal: clock.cal, viewer: viewer),
            value: figure.value, unit: figure.unit, aside: figure.aside, loading: figure == .loading ? "Loading your place" : nil,
            note: pace.isEmpty ? nil : pace
        )
        // Its first words are the title.
        .pageTitle()
    }
}

extension ChallengePage.Figure {
    fileprivate var value: String? {
        switch self {
        case .nothing, .loading: nil
        case .place(let rank, _, _): rank
        case .own(let strong, _): strong
        }
    }

    fileprivate var unit: String? { if case .own(_, let rest) = self, !rest.isEmpty { rest } else { nil } }

    fileprivate var aside: SolidHeroAside? {
        if case .place(_, let current, let gap) = self { SolidHeroAside(strong: current, text: gap.isEmpty ? nil : gap) } else { nil }
    }
}

/// Why there is nothing to do here, or that what you count it with isn't known.
private struct ChallengeNotice: View {
    let notice: ChallengePage.Notice
    @Environment(\.layoutMode) private var layout

    var body: some View {
        Group {
            switch notice {
            case .line(let words):
                Text(verbatim: words).type(.secondary, weight: .semibold).foregroundStyle(Palette.ink2)
                    .fixedSize(horizontal: false, vertical: true)
            // The foot has the Try again.
            case .failed(let failure): ReadFailed(failure.online, offline: failure.offline)
            }
        }
        .padding(.horizontal, layout == .phone ? 6 : 0)
        .padding(.bottom, Space.s4)
    }
}

// MARK: - The foot

struct ChallengeFootView: View {
    let model: ChallengePageModel
    let foot: ChallengePage.Foot
    let main: FootAction?
    let tracker: TrackerRef?
    let color: TrackerLabel?
    let size: ButtonSize
    @TrackerPageModel private var page
    @State private var again = StoreRetry()
    @AccessibilityFocusState private var isOnMain: Bool
    @Environment(TrackerStore.self) private var store

    var body: some View {
        ButtonRow(spacing: Space.s2) {
            if foot.invite {
                Button("Invite") { model.openInvite() }.buttonStyle(.concept(.secondary, size: size, full: foot.inviteFull))
            }
            if foot.retry {
                Button("Try again") { again.retry(store) }
                    .buttonStyle(.concept(.secondary, size: size, full: true, busy: again.isBusy(store), busyLabel: "Loading again"))
            }
            if foot.main, main?.kind == .support {
                SupportButton(size: size, full: true)
            } else if foot.main, let main, let tracker {
                Button(Groups.actionWords(ActionMain(kind: main.kind.rawValue, label: main.label), name: tracker.value["name"]?.stringValue)) {
                    page.act(main, on: tracker)
                }
                .buttonStyle(.concept(.label, size: size, full: true))
                .keyboardShortcut(.defaultAction)
                .accessibilityFocused($isOnMain)
            }
            if let join = foot.join {
                Button(join.label) { model.openJoin() }
                    .buttonStyle(.concept(.label, size: size, full: true))
                    .keyboardShortcut(.defaultAction)
            }
        }
        .frame(maxWidth: .infinity)
        .trackerLabel(color)
        // Join has gone: focus goes to what took its place.
        .onChange(of: model.joins) { isOnMain = true }
    }
}

// MARK: - Share and More

private struct ChallengeTools: ToolbarContent {
    let model: ChallengePageModel
    let challenge: ChallengeRef
    let facts: ChallengePage.Facts
    let now: Date

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarTrailing) {
            if !facts.inSpace { ShareChallenge(challenge: challenge) }
            ChallengeMenu(model: model, challenge: challenge, facts: facts, now: now)
        }
    }
}

/// Writes its invite, for you to post.
private struct ShareChallenge: View {
    let challenge: ChallengeRef
    @ChallengePost private var post
    @Environment(AppRouter.self) private var router
    @Environment(SyncStatus.self) private var sync
    @Environment(ToastCenter.self) private var toasts

    var body: some View {
        IconButton(label: sync.online ? "Share this challenge" : "Share this challenge (needs a connection)", icon: .share, variant: .bare) {
            if !sync.online {
                toasts.push("Sharing to Bluesky needs a connection.", .info)
            } else if let payload = post.payload(challenge) {
                router.overlays.openCompose(payload)
            }
        }
        .opacity(sync.online ? 1 : 0.5)
    }
}

private struct ChallengeMenu: View {
    let model: ChallengePageModel
    let challenge: ChallengeRef
    let facts: ChallengePage.Facts
    let now: Date
    @Environment(TrackerStore.self) private var store
    @Environment(AppRouter.self) private var router
    @Environment(\.services) private var services
    @Environment(\.isSignedOut) private var isSignedOut
    @AsModerator private var staff

    var body: some View {
        let report = report, owner = facts.owner, joined = facts.joined
        let items = [
            owner ? MenuItem(title: "Edit the challenge", icon: .edit) { model.openEdit(facts, now: now) } : nil,
            joined ? MenuItem(title: "Leave the challenge", icon: .leave) { model.openLeave() } : nil,
            owner ? MenuItem(title: "Delete the challenge", icon: .close, separated: true) { model.openDelete() } : nil,
            report,
        ].compactMap(\.self) + staffItems
        if !items.isEmpty {
            MoreMenu(label: ChallengePage.menuLabel(owner: owner, joined: joined, report: report != nil), items: items)
        }
    }

    /// A moderator's items (web D-64), on someone else's public challenge.
    private var staffItems: [MenuItem] {
        guard !isSignedOut, let staff, let target = model.reportTarget(challenge) else { return [] }
        return staff.items(target)
    }

    private var report: MenuItem? {
        model.reportTarget(challenge).flatMap {
            ReportItems.item(target: $0, viewerDid: store.did, label: "Report this challenge", separated: facts.joined, services: services,
                             router: router)
        }
    }
}

/// Builds a challenge's invite as it would be posted from this account.
@MainActor @propertyWrapper struct ChallengePost: DynamicProperty {
    @Environment(TrackerStore.self) private var store
    @Environment(AuthSession.self) private var auth
    @Environment(\.services) private var services

    var wrappedValue: ChallengePost { self }

    func payload(_ challenge: ChallengeRef, mentions: [Mention] = []) -> SharePayload? {
        ShareText.challengeInvitePayload(
            challenge: challenge, mentions: mentions.map { ComposeMention(did: $0.did, handle: $0.handle) },
            session: ShareSession(did: auth.session?.did, handle: auth.session?.handle),
            links: AppLinks(origin: services?.config.webAppURL?.absoluteString), viewer: store.unitsViewer)
    }
}

// MARK: - The rail

/// iPad's: what you count it with, and whom it invites.
private struct ChallengeRail: View {
    let facts: ChallengePage.Facts
    let people: [BskyProfile]

    var body: some View {
        if facts.tracker != nil || !facts.inSpace && facts.value.raw["allowlist"]?.arrayValue?.isEmpty == false {
            Rail(label: facts.tracker != nil ? "About your place in it" : "The people it invites") {
                if let tracker = facts.tracker { CountedWith(tracker: tracker, name: facts.trackerName, isStopped: !facts.stopped.isEmpty) }
                ChallengeInvitedView(people: people)
            }
        }
    }
}

private struct CountedWith: View {
    let tracker: TrackerRef
    let name: String
    let isStopped: Bool
    @Environment(AppRouter.self) private var router

    var body: some View {
        ConceptCard(title: isStopped ? "Joined with" : "Counted with", pad: .list) {
            ListRow(title: name, subtitle: who, target: .perform { router.openTracker(tracker.uri) }) {
                RowIcon(emoji: TrackerGlyph.emoji(for: tracker), color: TrackerLabels.colorIdOf(tracker))
            }
            .opens(.tracker(uri: tracker.uri, suffix: nil))
        }
    }

    private var who: String {
        tracker.spaceURI != nil ? "A private space" : tracker.value["visibility"]?.stringValue == "public" ? "Public" : "Off your profile"
    }
}
