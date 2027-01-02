// What the screens read and write other people's things through
// (docs/ios/port/13-screens-social-you.md §1.3, §20): one `SocialContext` over
// the app's stores and services, in every screen's environment. Home, Friends,
// the challenges, someone's profile and You each make their models from it.
//
//     @Environment(\.social) private var social

import SwiftUI
import TrackerKit

extension EnvironmentValues {
    /// Nil only outside the app: a preview, the gallery.
    @Entry var social: SocialContext?
}

extension SocialServices {
    init(_ app: AppServices) {
        let client = app.client
        self.init(feed: app.feed, levels: app.levels, levelCache: app.levelCache, challenges: app.challenges, discovery: app.discovery,
                  friends: app.friends, bsky: app.bsky, referrals: app.referrals, supporters: app.supporters, moderation: app.moderation,
                  spaces: app.spaces, identity: app.identity, images: app.images, groupPictures: app.groupPictures,
                  agent: { client.agent(as: $0) })
    }
}

/// The hub's last place: nothing read for the account left is shown to the
/// next, and nothing is kept here of one signed out of.
@MainActor final class SocialAccountHandler: AccountChangeHandler {
    private let social: SocialContext

    init(_ social: SocialContext) { self.social = social }

    func leaving(_ did: String, _ why: StoreSignOut.Leaving) async {
        // One that is forgotten was never on screen.
        if why.isInUse { social.accountLeft() }
        if why != .switched { social.forget(did) }
        await social.services.groupPictures.clear(did: did)
    }
}
