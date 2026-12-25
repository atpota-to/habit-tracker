// Where the app was, for when the system has ended it meanwhile (docs/ios/port/
// 00-conventions.md §3.14: the routes are `Codable` for this). The web's page is
// in its address, and a tab the browser let go opens at it again.
//
// The scene keeps it (`PlacesScene`), and forgets it when the person closes the
// app. A flow isn't kept: a check-in's answers are saved, and Home offers to go on.

import TrackerKit

nonisolated struct KeptPlaces: Codable, Equatable, Sendable {
    /// Whose: another account's pages are never opened.
    var did: String
    var place: Place
    var stacks: [Place: [AppRoute]]
}

extension AppRouter {
    /// What to keep; nil until the app is ready.
    var placesNow: KeptPlaces? {
        guard phase == .ready, let did = me()?.did else { return nil }
        let stacks = Place.allCases.map { ($0, path(of: $0)) }.filter { !$0.1.isEmpty }
        return KeptPlaces(did: did, place: selectedTab, stacks: Dictionary(uniqueKeysWithValues: stacks))
    }
}
