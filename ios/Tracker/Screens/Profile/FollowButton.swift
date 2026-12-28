// Follow or Following (docs/ios/port/13-screens-social-you.md §5.4;
// `src/screens/profile/FollowButton.jsx`): at once, through the store. What it
// says is `ProfilePage.Follow`'s: someone you blocked reads Blocked, and until
// your follows have loaded it never offers Follow, since not following them
// proves nothing then. Unfollowing someone your Bluesky follows still name
// (D-36) says that it changed only here. Signed out there is no button.

import SwiftUI
import TrackerKit

struct FollowButton: View {
    private let did: String
    private let name: String?
    private let size: ButtonSize
    private let full: Bool
    private let variant: ButtonVariant?
    @Environment(TrackerStore.self) private var store
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.isSignedOut) private var isSignedOut
    /// Counts presses, so a follow that comes in from another device isn't felt.
    @State private var changes = 0

    /// - Parameters:
    ///   - name: What VoiceOver calls them: their name or handle. Without one,
    ///     "this account".
    ///   - variant: In place of ink for Follow and the quiet fill for Following.
    init(did: String, name: String? = nil, size: ButtonSize = .lg, full: Bool = false, variant: ButtonVariant? = nil) {
        self.did = did
        self.name = name
        self.size = size
        self.full = full
        self.variant = variant
    }

    var body: some View {
        if let state {
            Button(state.text) { press(state) }
                .buttonStyle(.concept(look(state), size: size, full: full, busy: state == .waits(why: nil),
                                      busyLabel: ProfilePage.retryBusy, waits: waits(state)))
                .disabled(state == .blocked)
                .accessibilityLabel(Text(verbatim: state.label(name)))
                .haptic(.light, trigger: changes)
        }
    }

    private var state: ProfilePage.Follow? { .of(did, store: store, signedOut: isSignedOut) }

    private func look(_ state: ProfilePage.Follow) -> ButtonVariant {
        switch state {
        case .waits, .blocked: .secondary
        case .following: variant ?? .secondary
        case .follow: variant ?? .primary
        }
    }

    /// It is held, and a press says why.
    private func waits(_ state: ProfilePage.Follow) -> Bool {
        if case .waits(.some) = state { true } else { false }
    }

    private func press(_ state: ProfilePage.Follow) {
        switch state {
        case .waits(let why): if let why { toasts.push(why) }
        case .blocked: break
        case .following:
            store.unfollowHere(did, who: name)
            changes += 1
        case .follow:
            store.followUser(did)
            changes += 1
        }
    }
}

extension View {
    /// Follow or Unfollow under a swipe of someone's row, doing what the row's
    /// button does. No swipe while that button would do nothing, nor for `nil`,
    /// your own row.
    @ViewBuilder func followSwipe(_ did: String?, name: String? = nil) -> some View {
        if let did { modifier(FollowSwipe(did: did, name: name)) } else { self }
    }
}

private struct FollowSwipe: ViewModifier {
    let did: String
    let name: String?
    @Environment(TrackerStore.self) private var store
    @Environment(\.isSignedOut) private var isSignedOut

    func body(content: Content) -> some View {
        let state = ProfilePage.Follow.of(did, store: store, signedOut: isSignedOut)
        content.swipeActions(if: state == .follow || state == .following) {
            Button(state == .following ? "Unfollow" : "Follow") {
                if state == .following { store.unfollowHere(did, who: name) } else { store.followUser(did) }
                Haptics.fire(.light)
            }
            .swipeTint()
        }
    }
}

@MainActor private extension ProfilePage.Follow {
    /// Where the two of you stand; nil where there is nothing to press.
    static func of(_ did: String, store: TrackerStore, signedOut: Bool) -> Self? {
        ProfilePage.follow(blocked: store.isBlocked(did), following: store.isFollowing(did), own: store.ownGraph(.follow), signedOut: signedOut)
    }
}

#if DEBUG
#Preview("FollowButton") {
    VStack(spacing: Space.s3) {
        FollowButton(did: "did:plc:mira", name: "Mira", full: true)
        FollowButton(did: "did:plc:sam", name: "Sam", size: .sm)
    }
    .padding()
    .appEnvironment(.preview())
}
#endif
