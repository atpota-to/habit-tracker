// What a tracker's page says, the pure model (`src/utils/trackerPage.js`;
// docs/ios/port/05-utils-trackers.md). So far what a connected tracker counts,
// which a check-in's setup names when it says why it won't ask it.

import Foundation

public enum TrackerPage {
    /// `sourceName(collection)`: what a connected tracker counts, "your Bluesky
    /// posts", or "another app" for a collection the app can't name.
    public static func sourceName(_ collection: String?) -> String {
        Connections.knownSource(collection).map { "your \($0.name)" } ?? "another app"
    }
}
