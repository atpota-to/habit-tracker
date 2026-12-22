// Follow or Following (docs/ios/port/13-screens-social-you.md §5.4;
// `src/screens/profile/FollowButton.jsx`): at once, through the store. What it
// says is `ProfilePage.Follow`'s: someone you blocked reads Blocked, and until
// your follows have loaded it never offers Follow, since not following them
// proves nothing then. Signed out there is no button.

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

    private var state: ProfilePage.Follow? {
        ProfilePage.follow(
            blocked: store.isBlocked(did), following: store.isFollowing(did), own: store.ownRecords, signedOut: isSignedOut)
    }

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
            store.unfollowUser(did)
            changes += 1
        case .follow:
            store.followUser(did)
            changes += 1
        }
    }
}

#Preview("FollowButton") {
    VStack(spacing: Space.s3) {
        FollowButton(did: "did:plc:mira", name: "Mira", full: true)
        FollowButton(did: "did:plc:sam", name: "Sam", size: .sm)
    }
    .padding()
    .appEnvironment(.preview())
}
