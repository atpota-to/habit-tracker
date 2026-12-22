// A tracker's address (docs/ios/port/12-screens-trackers.md §7.1;
// `src/screens/tracker/Tracker.jsx`): its page, all of its history, someone
// else's read only, or why it isn't here. `…/log` is its page with the log
// sheet open. Signed out nothing is yours (`PublicTracker`), so every address,
// a history's too, is the page a visitor reads.

import SwiftUI
import TrackerKit

struct TrackerRouteView: View {
    let record: RecordUriState
    let suffix: TrackerSuffix?
    @TrackerPageModel private var page
    @Environment(\.isSignedOut) private var isSignedOut
    /// The skeleton was up first, so what replaces it is said aloud.
    @State private var hasWaited = false

    var body: some View {
        content
            .saysLoadError(!isSignedOut && page.saysLoadError(record.uri))
            .refusedCard(uri: record.uri, active: isRefused)
    }

    @ViewBuilder private var content: some View {
        switch state {
        case .loading: TrackerSkeleton(isRemote: isSignedOut).onAppear { hasWaited = true }
        case .unresolved(let missing):
            MissingTrackerView(record: missing, onRetry: missing.why == .failed ? { record.retry() } : nil,
                               wayOn: missing.why != .gone ? nil : isSignedOut ? .landing : .trackers)
        case .missing(let missing):
            MissingTrackerView(record: missing, live: missing.announced || hasWaited, wayOn: missing.why == .refused ? .newTracker : .trackers)
        case .remote(let uri): RemoteTrackerView(uri: uri)
        case .history(let tracker): TrackerHistoryPage(tracker: tracker)
        case .page(let tracker): TrackerPageView(tracker: tracker).modifier(OpensLog(uri: tracker.uri, isAsked: suffix == .log))
        }
    }

    /// A visitor never reads the store, whatever it may still hold.
    private var state: TrackerRouteState {
        if isSignedOut, let uri = record.uri { .remote(uri) } else { page.state(of: record, suffix: suffix) }
    }

    private var isRefused: Bool {
        if case .missing(let missing) = state { missing.why == .refused } else { false }
    }
}

/// `…/log`: the log sheet over the page, once, and the address becomes the
/// page's.
private struct OpensLog: ViewModifier {
    let uri: String
    let isAsked: Bool
    @Environment(AppRouter.self) private var router
    @Environment(\.appRoute) private var route

    func body(content: Content) -> some View {
        content.task(id: isAsked) {
            guard isAsked, router.openLogSheet(trackerUri: uri), let route else { return }
            router.replaceTop(route, with: .tracker(uri: uri, suffix: nil))
        }
    }
}

/// Why it isn't here, and the way on.
private struct MissingTrackerView: View {
    enum WayOn { case trackers, newTracker, landing }

    let record: MissingRecord
    var live = true
    var onRetry: (() -> Void)?
    var wayOn: WayOn?
    @Environment(AppRouter.self) private var router

    var body: some View {
        ScreenScaffold("Tracker", isRoot: false) {
            StateColumn {
                MissingRecordView(why: record.why, title: record.title, message: record.line, onRetry: onRetry, live: live) {
                    switch wayOn {
                    case .trackers: Button("All trackers") { router.openTrackers() }.buttonStyle(.concept(.secondary, size: .sm))
                    case .newTracker: Button("New tracker") { router.openCreate() }.buttonStyle(.concept(.secondary, size: .sm))
                    case .landing: LandingLink()
                    case nil: EmptyView()
                    }
                }
            }
        }
    }
}

/// All of one tracker's history, at …/history.
private struct TrackerHistoryPage: View {
    let tracker: TrackerRef
    @TrackerPageModel private var page

    var body: some View {
        let name = page.name(of: tracker, or: "Tracker")
        ScreenScaffold("History", isRoot: false, sceneTitle: "History, \(name)", spoken: "History, \(name)") {
            StateColumn {
                if let notice = page.loadNotice(stale: "This history may be out of date.") {
                    LoadNoticeView(notice: notice).padding(EdgeInsets(top: 0, leading: 6, bottom: Space.s5, trailing: -4))
                }
                MinuteClock { now in FullHistoryView(tracker: tracker, now: now) }
            }
        }
    }
}

/// A readable measure inside the page's.
private struct StateColumn<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.layoutMode) private var layout

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .frame(maxWidth: layout == .phone ? nil : 840, alignment: .leading)
            .environment(\.routeHole, layout == .phone ? .page : .canvas)
    }
}
