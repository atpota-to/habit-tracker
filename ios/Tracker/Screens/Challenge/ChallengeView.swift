// A challenge, by its link (docs/ios/port/13-screens-social-you.md §7;
// `src/screens/challenge/Challenge.jsx`): its page once it is read, and what
// stands in its place while it isn't or where it can't be shown.

import SwiftUI
import TrackerKit

struct ChallengeView: View {
    let record: RecordUriState
    @Environment(\.social) private var social
    @Environment(AppRouter.self) private var router

    var body: some View {
        if let uri = record.uri, let social {
            ChallengeScreen(social, uri: uri, given: router.hints.takeChallenge(uri)).id(uri)
        } else {
            ChallengeFrame {
                if let link = UnresolvedLink(record, what: "challenge", action: { ChallengeWayOn(size: .sm) }) {
                    link
                } else {
                    ChallengeLoading()
                }
            }
        }
    }
}

private struct ChallengeScreen: View {
    @State private var model: ChallengePageModel

    init(_ social: SocialContext, uri: String, given: ChallengeValue?) {
        _model = State(initialValue: ChallengePageModel(social, uri: uri, given: given?.raw))
    }

    var body: some View {
        Group {
            switch model.state {
            case .loading: ChallengeFrame { ChallengeLoading() }
            case .unavailable(let why): ChallengeFrame { ChallengeUnavailable(model: model, why: why) }
            case .takenDown(let stopped):
                ChallengeFrame {
                    TakenDownView(noun: "challenge", target: model.takenTarget, stopped: stopped) { OffYourList(model: model) }
                }
            case .page(let challenge): ChallengePageView(model: model, challenge: challenge)
            }
        }
        .onAppear { model.start() }
        .onDisappear { model.stop() }
    }
}

/// The page's title over one column, with no challenge to name.
private struct ChallengeFrame<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.layoutMode) private var layout

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SubPageHeader("Challenge")
                PageBody { content }
                    .padding(.top, Space.s6)
                    .padding(.bottom, Space.s10)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(layout == .phone ? Palette.page : Palette.canvas)
        .subPage("Challenge")
    }
}

private struct ChallengeLoading: View {
    var body: some View { LoadingRegion(label: "Loading the challenge") { SkeletonText(lines: 3) } }
}

/// A challenge a moderator hid, for someone who joined it (web D-64): the way
/// to take it off their list, as a challenge that is gone has. Nothing for
/// anyone else.
private struct OffYourList: View {
    let model: ChallengePageModel
    @Environment(AppRouter.self) private var router

    var body: some View {
        if model.hasPlace {
            Button(ChallengePage.removeLabel) {
                if model.removeTakenDown() { router.goBack(fallback: Paths.groupsPath) }
            }
            .buttonStyle(.concept(.secondary, size: .sm, busy: model.isRemoving, busyLabel: ChallengePage.removeBusy))
        }
    }
}

/// Why it can't be shown: gone, out of reach, or for its group alone.
private struct ChallengeUnavailable: View {
    let model: ChallengePageModel
    let why: ChallengePage.Unavailable
    @Environment(AppRouter.self) private var router

    var body: some View {
        EmptyState(title: why.title, message: why.line, live: true) {
            ForEach(why.actions, id: \.self) { action in
                switch action {
                case .retry: TryAgainButton { model.retry() }
                case .remove:
                    Button(ChallengePage.removeLabel) {
                        if model.remove(why) { router.goBack(fallback: Paths.groupsPath) }
                    }
                    .buttonStyle(.concept(.secondary, busy: model.isRemoving, busyLabel: ChallengePage.removeBusy))
                case .groups, .home: ChallengeWayOn()
                }
            }
        }
        // Each reason is a new card, said as it comes.
        .id(why.title)
    }
}

/// On from a challenge that isn't there: to yours, or for a visitor to the
/// landing, but where the bar over the page has it already.
private struct ChallengeWayOn: View {
    var size: ButtonSize = .lg
    @Environment(\.isSignedOut) private var isSignedOut
    @Environment(AppRouter.self) private var router

    var body: some View {
        if isSignedOut {
            LandingLink(size: size)
        } else {
            Button("Groups and challenges") { router.openGroups(replace: true) }.buttonStyle(.concept(.secondary, size: size))
        }
    }
}

#if DEBUG
#Preview("ChallengeView, loading") {
    ChallengeFrame { ChallengeLoading() }.appEnvironment(.preview())
}
#endif
