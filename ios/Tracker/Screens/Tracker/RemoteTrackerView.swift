// Someone else's tracker at its address (docs/ios/port/12-screens-trackers.md
// §9; `src/screens/tracker/RemoteTracker.jsx`), in a public repo or in a group's
// space: read only, with Track this too to make your own. Its figures are its
// metrics', from what others may read. What it shows, and what stands in its
// place, is `RemoteTrackerModel`'s.

import SwiftUI
import TrackerKit

struct RemoteTrackerView: View {
    let uri: String
    @Environment(\.social) private var social

    var body: some View {
        if let social {
            RemoteTrackerScreen(cx: social, uri: uri).id(uri)
        } else {
            TrackerSkeleton(isRemote: true)
        }
    }
}

private struct RemoteTrackerScreen: View {
    @State private var model: RemoteTrackerModel
    @State private var moderation = ModerationController()

    init(cx: SocialContext, uri: String) {
        _model = State(initialValue: RemoteTrackerModel(cx, uri: uri))
    }

    var body: some View {
        content
            .moderation(moderation)
            .onAppear { model.start() }
            .onDisappear { model.stop() }
    }

    @ViewBuilder private var content: some View {
        switch model.state {
        case .loading: TrackerSkeleton(isRemote: true)
        case .blockedByYou(let who):
            InItsPlace {
                EmptyState(title: RemoteTrackerWords.youBlocked(who), message: RemoteTrackerWords.youBlockedLine, icon: .block) {
                    Button("Unblock") { model.unblock() }.buttonStyle(.concept(.secondary, size: .sm))
                }
            }
        case .blockedByThem:
            InItsPlace { EmptyState(title: RemoteTrackerWords.unavailable, message: RemoteTrackerWords.unavailableLine, icon: .block, live: true) }
        case .missing(let why, let again):
            InItsPlace {
                MissingRecordView(why, onRetry: again.map { again in { model.retry(again) } }, busy: again.map(model.isBusy) ?? false)
                    .id(why.title)
            }
        case .takenDown(let stopped):
            InItsPlace { TakenDownView(noun: "tracker", target: model.takenTarget, stopped: stopped) }
        case .page(let tracker): RemotePage(model: model, tracker: tracker, moderation: moderation)
        }
    }
}

/// The page there is when the tracker can't be shown.
private struct InItsPlace<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.layoutMode) private var layout

    var body: some View {
        ScreenScaffold("Tracker", isRoot: false) {
            content
                .frame(maxWidth: layout == .phone ? nil : 840, alignment: .leading)
                .environment(\.routeHole, layout == .phone ? .page : .canvas)
        }
    }
}

private struct RemotePage: View {
    let model: RemoteTrackerModel
    let tracker: TrackerRef
    let moderation: ModerationController
    @Environment(\.layoutMode) private var layout

    var body: some View {
        let color = TrackerLabels.colorIdOf(tracker)
        SolidPage(name, label: color) {
            SolidHero(
                color: color, eyebrow: model.eyebrow, emoji: TrackerGlyph.emoji(for: tracker), title: name,
                description: model.description(of: tracker)
            )
            .pageTitle()
        } panel: {
            MinuteClock { now in
                VStack(alignment: .leading, spacing: Space.s6) {
                    MetricTilesView(
                        tiles: model.tiles(of: tracker, now: now), tracker: tracker, hold: model.tilesHold.map(MetricHold.init),
                        busy: model.isRetryingTiles, onRetry: model.retryTiles)
                    RemoteAbout(model: model, tracker: tracker, now: now)
                    if model.space != nil {
                        PrivacyNote(kind: .space(notEncrypted: SpaceCopy.notEncrypted), size: .md) { Text(verbatim: RemoteTrackerWords.membersOnly(model.spaceKind ?? .circle)) }
                            .padding(.horizontal, 6)
                    }
                    TrackItToo(model: model, tracker: tracker, name: name)
                }
            }
            .padding(.bottom, layout == .phone ? Space.s6 : 0)
        }
        .toolbar {
            if let target = model.reportTarget(tracker) {
                ToolbarItem(placement: .topBarTrailing) { RemoteMore(target: target, staffTarget: model.staffTarget(tracker), person: model.person, name: name, moderation: moderation)
                }
            }
        }
    }

    private var name: String { model.name(of: tracker) }
}

/// Report it, or block whoever it belongs to. A view of its own, so the page
/// drawing again leaves an open menu, and the finger on it, alone.
private struct RemoteMore: View {
    let target: ReportTarget
    /// What a moderator's items act on; nil where there are none.
    let staffTarget: ReportTarget?
    let person: PersonRef
    let name: String
    let moderation: ModerationController
    @AsModerator private var staff
    @Environment(AppRouter.self) private var router
    @Environment(TrackerStore.self) private var store
    @Environment(\.services) private var services

    var body: some View {
        let report = ReportItems.item(target: target, viewerDid: store.did, label: RemoteTrackerWords.report, services: services, router: router)
        MoreMenu(
            label: RemoteTrackerWords.more(name, person, canReport: report != nil),
            items: [report, moderation.blockItem(person)].compactMap(\.self) + (staffTarget.flatMap { staff?.items($0) } ?? []))
    }
}

/// What it tracks, its goal, who can see it and whose it is.
private struct RemoteAbout: View {
    let model: RemoteTrackerModel
    let tracker: TrackerRef
    let now: Date
    @Environment(AppRouter.self) private var router

    var body: some View {
        ConceptList(label: "About this tracker") {
            if let what = RemoteTrackerWords.whatItTracks(tracker) { ListRow(title: "What it tracks", value: ListRowValue(what), size: .md) }
            if let goal = model.goal(of: tracker, now: now) { ListRow(title: "Goal", value: ListRowValue(goal), size: .md) }
            if let space = model.space {
                ListRow(
                    title: "Who can see it", subtitle: model.groupName, value: "A private space",
                    target: model.group.map { group in .perform { router.openGroup(group) } }, size: .md
                )
                .opens(.group(uri: space))
            }
            ListRow(
                title: "Whose it is", value: ListRowValue(RemoteTrackerWords.theirProfile),
                target: .perform { router.openProfile(model.did, hint: model.person) }, size: .md
            )
            .opens(.profile(actor: model.did, tab: nil))
        }
    }
}

/// Track this too, or the way to your copy of it.
private struct TrackItToo: View {
    let model: RemoteTrackerModel
    let tracker: TrackerRef
    let name: String
    @Environment(AppRouter.self) private var router

    var body: some View {
        switch model.copying(tracker) {
        case .notOffered: EmptyView()
        case .have(let copy):
            Button(RemoteTrackerWords.trackingIt) { router.openTracker(copy.uri) }
                .buttonStyle(.concept(.secondary, icon: .check))
                .accessibilityLabel(Text(verbatim: RemoteTrackerWords.openYourCopy(name)))
                .opens(.tracker(uri: copy.uri, suffix: nil))
        case .offer(let note, let waits, let isLoading):
            Text(verbatim: note).type(.secondary, weight: .semibold).foregroundStyle(Palette.dim).padding(.horizontal, 6)
            Button(RemoteTrackerWords.trackThisToo) {
                // A health one has no default: who can see your copy is asked.
                if let ask = model.asking(tracker) { router.overlays.askWhoCanSee(ask) { copy($0) } } else { copy() }
            }
            .buttonStyle(.concept(.primary, busy: isLoading, busyLabel: RemoteTrackerWords.loadingYours, waits: waits != nil))
        }
    }

    private func copy(_ answer: WhoCanSeeAsk.Answer? = nil) {
        guard let made = model.trackThisToo(tracker, answer) else { return }
        Haptics.fire(.success)
        router.openTracker(made.uri, madeToast: made.toast)
    }
}

extension MetricHold {
    fileprivate init(_ hold: RemoteTrackerWords.TilesHold) {
        self = switch hold {
        case .loading: .loading
        case .failed: .failed
        case .partial: .partial
        case .offline: .offline
        }
    }
}
