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
        "app.ethogram.number", "app.ethogram.time", "app.ethogram.list", "app.ethogram.dataset",
        "app.ethogram.game", "app.ethogram.project", "app.ethogram.entry",
        "app.ethogram.entryPart", "app.ethogram.folder", "app.ethogram.folderPart",
        "app.ethogram.challenge", "app.ethogram.challengeParticipant", "app.ethogram.comment",
        "app.ethogram.follow", "app.ethogram.like", "app.ethogram.block",
        "app.ethogram.dashboard", "app.ethogram.dashboard.widget", "app.ethogram.preferences",
        "app.ethogram.progress", "app.ethogram.referral", "app.ethogram.profile",
        "app.ethogram.timer", "app.ethogram.checkins", "app.ethogram.checkin",
        "app.ethogram.privateSettings",
    ]

    /// Node: backend/lib/scopes.js APP_COLLECTIONS.
    static let appCollections = [
        "app.ethogram.block", "app.ethogram.challenge", "app.ethogram.challengeParticipant",
        "app.ethogram.checkin", "app.ethogram.checkins", "app.ethogram.comment",
        "app.ethogram.dashboard", "app.ethogram.dashboard.widget", "app.ethogram.dataset",
        "app.ethogram.entry", "app.ethogram.folder", "app.ethogram.follow", "app.ethogram.game",
        "app.ethogram.like", "app.ethogram.list", "app.ethogram.number",
        "app.ethogram.preferences", "app.ethogram.profile", "app.ethogram.progress",
        "app.ethogram.project", "app.ethogram.referral", "app.ethogram.time",
        "app.ethogram.timer",
    ]

    @Test func theRegistry() {
        #expect(trackerNS == "app.ethogram")
        #expect(singletonRkey == "self")
        #expect(TrackerCollection.allCases.count == 26)
        #expect(TrackerCollection.allCases.map(\.nsid) == Self.registry)
        #expect(TrackerCollection.dashboardWidget.nsid == "app.ethogram.dashboard.widget")
    }

    @Test func fromNSID() {
        #expect(TrackerCollection(nsid: "app.ethogram.checkin") == .checkin)
        #expect(TrackerCollection(nsid: "app.ethogram.checkins") == .checkins)
        #expect(TrackerCollection(nsid: "app.ethogram.entryPart") == .entryPart)
        #expect(TrackerCollection(nsid: "app.ethogram.folderPart") == .folderPart)
        #expect(TrackerCollection(nsid: "app.ethogram.dashboard.widget") == .dashboardWidget)
        for c in TrackerCollection.allCases { #expect(TrackerCollection(nsid: c.nsid) == c) }
        for bad in ["app.ethogram.dashboardWidget", "app.ethogram.", "app.ethogram", "number",
                    "app.ethogramx.number", "app.bsky.feed.post", "app.ethogram.Number",
                    "app.ethogram.personal", ""] {
            #expect(TrackerCollection(nsid: bad) == nil, "\(bad)")
        }
    }

    @Test func singletonsAndSpaceOnly() {
        #expect(TrackerCollection.allCases.filter(\.isSingleton)
            == [.preferences, .progress, .referral, .profile, .timer, .checkins, .privateSettings])
        #expect(TrackerCollection.allCases.filter(\.isSpaceOnly) == [.entryPart, .folderPart, .privateSettings])
        for part in [TrackerCollection.entryPart, .folderPart] {
            #expect(!part.isSingleton)
            #expect(part.substrate == nil)
        }
        // backend/lib/scopes.js: APP_COLLECTIONS and SPACE_ONLY_COLLECTIONS.
        #expect(TrackerCollection.appCollections == Self.appCollections)
        #expect(TrackerCollection.allCases.filter { !$0.isSpaceOnly }.map(\.nsid)
            .sorted { $0.utf8.lexicographicallyPrecedes($1.utf8) } == Self.appCollections)
        #expect(TrackerCollection.allCases.filter(\.isSpaceOnly).map(\.nsid)
            == ["app.ethogram.entryPart", "app.ethogram.folderPart", "app.ethogram.privateSettings"])
    }

    @Test func substrates() {
        #expect(Substrate.order == [.number, .time, .list, .dataset, .game, .project])
        #expect(Substrate.allCases.map(\.collection.nsid) == Array(Self.registry.prefix(6)))
        #expect(TrackerCollection.allCases.compactMap(\.substrate) == Substrate.allCases)
        #expect(Substrate(collection: "app.ethogram.game") == .game)
        #expect(Substrate(collection: "app.ethogram.entry") == nil)
        #expect(Substrate(collection: "game") == nil)
        #expect(Substrate.allCases.map(\.lexiconDefaultInputMethod) == [nil, .clock, nil, .form, .scorecard, nil])
    }

    @Test func codable() throws {
        let data = try TrackerJSON.encoder.encode([TrackerCollection.dashboardWidget, .checkin])
        #expect(String(decoding: data, as: UTF8.self) == #"["dashboard.widget","checkin"]"#)
        #expect(try TrackerJSON.decoder.decode([TrackerCollection].self, from: data) == [.dashboardWidget, .checkin])
    }
}
