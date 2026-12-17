// The collection registry (docs/ios/port/01-model.md §3.1, §4.8; vectors
// §6.8, which lists these under Kinds): `TrackerCollection` against
// `TRACKER_COLLECTIONS` of src/services/trackerService.js and the scope
// lists of backend/lib/scopes.js, both printed by Node 22 at web HEAD.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct CollectionsTests {
    /// Node: Object.values(TRACKER_COLLECTIONS), in key order.
    static let registry = [
        "to.atpota.tracker.number", "to.atpota.tracker.time", "to.atpota.tracker.list", "to.atpota.tracker.dataset",
        "to.atpota.tracker.game", "to.atpota.tracker.project", "to.atpota.tracker.entry",
        "to.atpota.tracker.entryPart", "to.atpota.tracker.folder", "to.atpota.tracker.folderPart",
        "to.atpota.tracker.challenge", "to.atpota.tracker.challengeParticipant", "to.atpota.tracker.comment",
        "to.atpota.tracker.follow", "to.atpota.tracker.like", "to.atpota.tracker.block",
        "to.atpota.tracker.dashboard", "to.atpota.tracker.dashboard.widget", "to.atpota.tracker.preferences",
        "to.atpota.tracker.progress", "to.atpota.tracker.referral", "to.atpota.tracker.profile",
        "to.atpota.tracker.timer", "to.atpota.tracker.checkins", "to.atpota.tracker.checkin",
    ]

    /// Node: backend/lib/scopes.js APP_COLLECTIONS.
    static let appCollections = [
        "to.atpota.tracker.block", "to.atpota.tracker.challenge", "to.atpota.tracker.challengeParticipant",
        "to.atpota.tracker.checkin", "to.atpota.tracker.checkins", "to.atpota.tracker.comment",
        "to.atpota.tracker.dashboard", "to.atpota.tracker.dashboard.widget", "to.atpota.tracker.dataset",
        "to.atpota.tracker.entry", "to.atpota.tracker.folder", "to.atpota.tracker.follow", "to.atpota.tracker.game",
        "to.atpota.tracker.like", "to.atpota.tracker.list", "to.atpota.tracker.number",
        "to.atpota.tracker.preferences", "to.atpota.tracker.profile", "to.atpota.tracker.progress",
        "to.atpota.tracker.project", "to.atpota.tracker.referral", "to.atpota.tracker.time",
        "to.atpota.tracker.timer",
    ]

    @Test func theRegistry() {
        #expect(trackerNS == "to.atpota.tracker")
        #expect(singletonRkey == "self")
        #expect(TrackerCollection.allCases.count == 25)
        #expect(TrackerCollection.allCases.map(\.nsid) == Self.registry)
        #expect(TrackerCollection.dashboardWidget.nsid == "to.atpota.tracker.dashboard.widget")
    }

    @Test func fromNSID() {
        #expect(TrackerCollection(nsid: "to.atpota.tracker.checkin") == .checkin)
        #expect(TrackerCollection(nsid: "to.atpota.tracker.checkins") == .checkins)
        #expect(TrackerCollection(nsid: "to.atpota.tracker.entryPart") == .entryPart)
        #expect(TrackerCollection(nsid: "to.atpota.tracker.folderPart") == .folderPart)
        #expect(TrackerCollection(nsid: "to.atpota.tracker.dashboard.widget") == .dashboardWidget)
        for c in TrackerCollection.allCases { #expect(TrackerCollection(nsid: c.nsid) == c) }
        for bad in ["to.atpota.tracker.dashboardWidget", "to.atpota.tracker.", "to.atpota.tracker", "number",
                    "to.atpota.trackerx.number", "app.bsky.feed.post", "to.atpota.tracker.Number",
                    "to.atpota.tracker.personal", ""] {
            #expect(TrackerCollection(nsid: bad) == nil, "\(bad)")
        }
    }

    @Test func singletonsAndSpaceOnly() {
        #expect(TrackerCollection.allCases.filter(\.isSingleton)
            == [.preferences, .progress, .referral, .profile, .timer, .checkins])
        #expect(TrackerCollection.allCases.filter(\.isSpaceOnly) == [.entryPart, .folderPart])
        for part in [TrackerCollection.entryPart, .folderPart] {
            #expect(!part.isSingleton)
            #expect(part.substrate == nil)
        }
        // backend/lib/scopes.js: APP_COLLECTIONS and SPACE_ONLY_COLLECTIONS.
        #expect(TrackerCollection.appCollections == Self.appCollections)
        #expect(TrackerCollection.allCases.filter { !$0.isSpaceOnly }.map(\.nsid)
            .sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) } == Self.appCollections)
        #expect(TrackerCollection.allCases.filter(\.isSpaceOnly).map(\.nsid)
            == ["to.atpota.tracker.entryPart", "to.atpota.tracker.folderPart"])
    }

    @Test func substrates() {
        #expect(Substrate.order == [.number, .time, .list, .dataset, .game, .project])
        #expect(Substrate.allCases.map(\.collection.nsid) == Array(Self.registry.prefix(6)))
        #expect(TrackerCollection.allCases.compactMap(\.substrate) == Substrate.allCases)
        #expect(Substrate(collection: "to.atpota.tracker.game") == .game)
        #expect(Substrate(collection: "to.atpota.tracker.entry") == nil)
        #expect(Substrate(collection: "game") == nil)
        #expect(Substrate.allCases.map(\.lexiconDefaultInputMethod) == [nil, .clock, nil, .form, .scorecard, nil])
    }

    @Test func codable() throws {
        let data = try TrackerJSON.encoder.encode([TrackerCollection.dashboardWidget, .checkin])
        #expect(String(decoding: data, as: UTF8.self) == #"["dashboard.widget","checkin"]"#)
        #expect(try TrackerJSON.decoder.decode([TrackerCollection].self, from: data) == [.dashboardWidget, .checkin])
    }
}
