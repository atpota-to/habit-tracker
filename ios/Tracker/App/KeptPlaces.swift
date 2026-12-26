// Where the app was, for when the system ends it while it is away (docs/ios/
// port/00-conventions.md §3.14: the routes are `Codable` for this). The web's
// page is in its address, and a tab the browser let go opens at it again.
//
// It is kept as the app leaves the screen and taken as it comes back, so a page
// that ends the app is never the one it opens at next. Not by the scene: an iPad
// may hand nothing back. A flow isn't kept: a check-in's answers are saved, and
// Home offers to go on.

import Foundation
import TrackerKit

nonisolated struct KeptPlaces: Codable, Equatable, Sendable {
    /// Whose: another account's pages are never opened.
    var did: String
    var place: Place
    var stacks: [Place: [AppRoute]]

    private static let key = "tracker-places"

    /// nil forgets it.
    static func keep(_ places: KeptPlaces?, in kv: any KeyValueStore) {
        kv.setData(places.flatMap { try? JSONEncoder().encode($0) }, forKey: key)
    }

    /// Forgets those of an account whose data was deleted; what can't be read
    /// may be its own.
    static func forget(_ did: String, in kv: any KeyValueStore) {
        if areKept(of: did, in: kv) { keep(nil, in: kv) }
    }

    static func areKept(of did: String, in kv: any KeyValueStore) -> Bool {
        guard let kept = kv.data(forKey: key) else { return false }
        return (try? JSONDecoder().decode(KeptPlaces.self, from: kept)).map { $0.did == did } ?? true
    }

    /// What was kept, once.
    static func take(from kv: any KeyValueStore) -> KeptPlaces? {
        guard let kept = kv.data(forKey: key) else { return nil }
        kv.setData(nil, forKey: key)
        return try? JSONDecoder().decode(KeptPlaces.self, from: kept)
    }
}

extension AppRouter {
    /// What to keep; nil until the app is ready.
    var placesNow: KeptPlaces? {
        guard phase == .ready, let did = me()?.did else { return nil }
        let stacks = Place.allCases.map { ($0, path(of: $0)) }.filter { !$0.1.isEmpty }
        return KeptPlaces(did: did, place: selectedTab, stacks: Dictionary(uniqueKeysWithValues: stacks))
    }
}
