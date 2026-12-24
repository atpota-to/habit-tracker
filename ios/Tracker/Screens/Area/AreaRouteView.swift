// An area's address, your own folder's permalink (docs/ios/port/
// 12-screens-trackers.md §3.3; `src/screens/area/Area.jsx`): its page, or why
// it isn't here. A load that failed is never read as gone. Someone else's area
// has no page yet (D-27), so it opens their profile.

import SwiftUI
import TrackerKit

struct AreaRouteView: View {
    let record: RecordUriState
    /// The skeleton was up first, so what replaces it is said aloud.
    @State private var hasWaited = false
    /// It was deleted here, and its page is on the way out.
    @State private var isLeaving = false
    @Environment(TrackerStore.self) private var store
    @Environment(SyncStatus.self) private var sync
    @Environment(\.social) private var social

    var body: some View {
        content.saysLoadError(AreaRouteState.saysLoadError(record.uri, store: store))
    }

    private var state: AreaRouteState {
        if isLeaving, let uri = record.uri { return .page(uri: uri) }
        return AreaRouteState(record, store: store, online: sync.online)
    }

    @ViewBuilder private var content: some View {
        switch state {
        case .loading: AreaWaiting().onAppear { hasWaited = true }
        case .unresolved(let missing): AreaNotHere(record: missing, live: true, onRetry: missing.why == .failed ? { record.retry() } : nil)
        case .missing(let missing): AreaNotHere(record: missing, live: missing.announced || hasWaited)
        case .remote(let did): AreaWaiting().modifier(OpensProfile(did: did))
        case .page(let uri): if let social { AreaView(social, uri: uri, isLeaving: $isLeaving).id(uri) }
        }
    }
}

/// Their profile, in this page's place, by the name the link used.
private struct OpensProfile: ViewModifier {
    let did: String
    @Environment(AppRouter.self) private var router
    @Environment(\.appRoute) private var route

    func body(content: Content) -> some View {
        content.task {
            guard let route else { return }
            let actor = route.recordURI.flatMap { Permalinks.splitAtUri($0)?.did }
            router.replaceTop(route, with: .profile(actor: actor ?? did, tab: nil))
        }
    }
}

// MARK: - The page's frame

/// The head, then the list's column at its measure: 8 under the head on a
/// phone and 16 on iPad, as the web has it.
struct AreaFrame<Head: View, Content: View>: View {
    @ViewBuilder let head: Head
    @ViewBuilder let content: Content
    @Environment(\.layoutMode) private var layout

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                head
                PageBody {
                    VStack(alignment: .leading, spacing: 0) { content }
                        .frame(maxWidth: layout == .phone ? nil : TrackersListView.measure, alignment: .leading)
                }
                .padding(.top, layout == .phone ? Space.s2 : Space.s4)
                .padding(.bottom, Space.s10)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        // A row's `.swipeActions` work in it, as they do in a list.
        .swipeActionsContainer()
        .background(layout == .phone ? Palette.page : Palette.canvas)
    }
}

/// While the area, or the handle in its link, loads.
private struct AreaWaiting: View {
    @Environment(\.layoutMode) private var layout

    var body: some View {
        AreaFrame {
            // `SubPageHeader`'s place.
            if layout == .phone {
                title.padding(.top, 6).padding(.horizontal, Space.gutterTitle)
            } else {
                PageBody { title }.padding(.top, Space.s2)
            }
        } content: {
            LoadingRegion(label: "Loading the area") {
                VStack(spacing: Space.s2) {
                    SkeletonRow()
                    SkeletonRow()
                    SkeletonRow()
                }
            }
            .padding(.top, Space.s2)
        }
        .subPage(AreaWords.one)
    }

    private var title: some View {
        SkeletonBlock(width: 180, height: 26, radius: 10)
            .frame(minHeight: (layout == .phone ? TypeRole.subtitle : .title).spec.line)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: AreaWords.one))
            .accessibilityAddTraits(.isHeader)
            .accessibilityHeading(.h1)
            .pageTitle()
    }
}

/// An area that isn't here, or a link whose handle didn't lead to an account.
private struct AreaNotHere: View {
    let record: MissingRecord
    let live: Bool
    var onRetry: (() -> Void)?
    @Environment(AppRouter.self) private var router

    var body: some View {
        AreaFrame {
            SubPageHeader(AreaWords.one)
        } content: {
            MissingRecordView(why: record.why, title: record.title, message: record.line, onRetry: onRetry, live: live) {
                if record.why == .gone {
                    Button("All trackers") { router.openAreas() }.buttonStyle(.concept(.secondary, size: .sm))
                }
            }
        }
        .subPage(AreaWords.one)
    }
}

#if DEBUG
#Preview("Its page") { AppRootView(container: .preview("areas", route: "area:Body")) }
#Preview("It isn't here") {
    AreaNotHere(record: MissingRecord(.gone, "This area is gone", MissingRecord.goneLine), live: false).appEnvironment(.preview())
}
#Preview("Loading, dark") { AreaWaiting().appEnvironment(.preview()).preferredColorScheme(.dark) }
#endif
