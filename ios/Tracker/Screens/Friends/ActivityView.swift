// One check-in and its thread (docs/ios/port/13-screens-social-you.md §2.8;
// `src/screens/friends/Activity.jsx`): the feed's card with its replies open
// under it, reached from a phone's card, a notification or a link. What it
// shows, and what stands in its place, is `ActivityPage`'s.

import SwiftUI
import TrackerKit

struct ActivityView: View {
    let record: RecordUriState
    @Environment(\.social) private var social
    @Environment(AppRouter.self) private var router

    var body: some View {
        if let uri = record.uri, let social {
            ActivityScreen(cx: social, uri: uri, given: router.hints.takeActivity(uri)).id(uri)
        } else {
            ActivityFrame(title: "Check-in") {
                if let link = UnresolvedLink(record, what: ActivityPage.noun, action: { AboutTheApp() }) { link } else { ActivityLoading() }
            }
        }
    }
}

private struct ActivityScreen: View {
    @State private var model: ActivityPageModel
    @State private var moderation = ModerationController()
    @Environment(\.isSignedOut) private var isSignedOut
    @Environment(AppRouter.self) private var router

    init(cx: SocialContext, uri: String, given: FeedCardModel?) {
        _model = State(initialValue: ActivityPageModel(cx, uri: uri, given: given))
    }

    var body: some View {
        ActivityFrame(title: model.title) {
            switch model.state {
            case .loading: ActivityLoading()
            case .blockedByYou(let who):
                EmptyState(title: "You blocked \(who)", message: ActivityPage.blockedByYouLine, icon: .block) {
                    Button("Unblock") { model.unblock() }.buttonStyle(.concept(.secondary, size: .sm))
                }
            case .blockedByThem:
                EmptyState(title: ActivityPage.unavailable, message: ActivityPage.blockedByThemLine, icon: .block, live: true)
            case .missing(let why, let again):
                MissingRecordView(why, onRetry: again.map { again in { model.retry(again) } }, busy: again.map(model.isBusy) ?? false)
                    .id(why.title)
            case .card(let card):
                MinuteClock { now in
                    FriendCardView(
                        card, now: now, replies: .open, headingLevel: 2, countsReady: model.areCountsReady,
                        moderation: isSignedOut ? nil : moderation) { router.goBack(fallback: Paths.friendsPath) }
                }
            }
        }
        .moderation(moderation)
        .onAppear { model.start() }
        .onDisappear { model.stop() }
    }
}

/// The page's title over one narrow column.
private struct ActivityFrame<Content: View>: View {
    let title: String
    @ViewBuilder let content: Content
    @Environment(\.layoutMode) private var layout

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SubPageHeader(title)
                PageBody {
                    VStack(alignment: .leading, spacing: Space.s4) { content }.frame(maxWidth: 720, alignment: .leading)
                }
                .padding(.top, Space.s4)
                .padding(.bottom, Space.s10)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(layout == .phone ? Palette.page : Palette.canvas)
        .subPage(title)
    }
}

private struct ActivityLoading: View {
    var body: some View { LoadingRegion(label: ActivityPage.loadingLabel) { SkeletonText(lines: 3) } }
}

/// The way on for a visitor whose link names nobody, but where the bar over the
/// page has it already: a phone, on the first page of a shared link.
private struct AboutTheApp: View {
    @Environment(\.isSignedOut) private var isSignedOut
    @Environment(\.layoutMode) private var layout
    @Environment(AppRouter.self) private var router

    var body: some View {
        if isSignedOut, layout == .desktop || router.visitor.count > 1 {
            Button("What is \(AppInfo.name)?") { router.openLanding() }.buttonStyle(.concept(.secondary, size: .sm))
        }
    }
}
