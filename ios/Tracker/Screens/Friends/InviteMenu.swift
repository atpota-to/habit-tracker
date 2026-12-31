// Inviting someone from Bluesky (docs/ios/port/13-screens-social-you.md §2.2;
// `InviteMenu` in `src/screens/friends/Friends.jsx`): your invite link, copied
// or shared. The link credits you with who joins from it.

import SwiftUI
import TrackerKit

struct InviteMenu: View {
    var variant: IconButtonVariant = .fill
    @Environment(\.services) private var services
    @Environment(AuthSession.self) private var auth
    @Environment(ToastCenter.self) private var toasts

    var body: some View {
        if let services {
            let share = ShareActions(config: services.config, toasts: toasts)
            // A build that names no web app has nothing to link to.
            if let link = share.inviteLink(auth.session) {
                Menu {
                    Button { share.copyLink(link, what: "Invite link") } label: { words("Copy invite link", .share) }
                    ShareLink(item: link, subject: Text(verbatim: "Track with me"), message: Text(verbatim: "Track habits and goals with me.")) {
                        words("Share invite link", .invite)
                    }
                } label: {
                    IconButtonFace(.invite, variant: variant)
                }
                .menuOrder(.fixed)
                .menuStyle(.button)
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: "Invite someone from Bluesky"))
            }
        }
    }

    private func words(_ title: String, _ icon: ConceptIcon) -> some View {
        Label { Text(verbatim: title) } icon: { icon.image }
    }
}
