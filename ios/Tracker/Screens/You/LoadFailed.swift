// In place of the level card when the account's first load failed with nothing
// on this device (docs/ios/port/13-screens-social-you.md §1.4;
// `src/screens/you/LoadFailed.jsx`): shapes that will never fill say so
// instead. You and Achievements.

import SwiftUI
import TrackerKit

struct LoadFailedView: View {
    /// The screen's, which outlives the card.
    let again: LoadRetry
    /// Takes the focus Try again had, once the account loads: the page's title
    /// unless said.
    var onLoaded: (() -> Void)?

    var body: some View {
        LoadFailedCard(
            title: "Your trackers didn’t load", message: "Your level and badges come from them. Check the connection and try again.",
            offlineMessage: "Your level and badges show once they load, when you’re back online.", retry: again, onLoaded: onLoaded)
    }
}
