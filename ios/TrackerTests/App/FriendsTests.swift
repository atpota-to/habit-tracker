// What Friends does in the app itself (docs/ios/port/13-screens-social-you.md
// §2): "Track this too", and the colour and mark of a challenge in its strip,
// over the sample account.

import Foundation
import Testing
import TrackerKit

@testable import Tracker

@MainActor struct FriendsTests {
    private static let london = TimeZone(identifier: "Europe/London") ?? .gmt

    private func launch(_ words: String, loaded: Bool = true) async throws -> AppContainer {
        let arguments = try #require(try PreviewArguments(launch: ["Tracker"] + words.split(separator: " ").map(String.init)))
        let container = AppContainer.preview(try PreviewFixture.world(arguments, timeZone: Self.london))
        guard loaded else { return container }
        await container.start()
        for _ in 0..<1000 where container.store.loadedAt == nil { try await Task.sleep(for: .milliseconds(10)) }
        try #require(container.store.loadedAt != nil)
        return container
    }

    private static let swim = DiscoveryRow(
        uri: "at://did:plc:jonas/app.ethogram.number/swim", did: "did:plc:jonas", handle: "jonasberg.test", kind: "number", name: "Swim",
        record: ["name": "Swim", "inputMethod": "toggle", "share": ["enabled": true], "engagement": "nobody", "visibility": "public",
                 "createdAt": "2026-01-01T12:00:00.000Z"])

    // MARK: Track this too

    @Test func aCopyIsYours() async throws {
        let app = try await launch("-fixture default"), before = app.store.trackers.count
        let copy = try #require(app.trackThisToo.copy(Self.swim))
        #expect(app.store.trackers.count == before + 1 && copy.uri.contains(app.store.did ?? "none"))
        #expect(copy.value["name"] == "Swim" && copy.value["share"] == nil)
        // Who can like and reply is what this account asks of its own, not what Jonas asks of his.
        #expect(copy.value["engagement"] == "following")
        #expect(copy.value["source"]?.objectValue?["uri"] == .string(Self.swim.uri))
        #expect(copy.value["visibility"] == .string(app.store.defaultVisibility.rawValue))
        #expect(app.store.savedCopy(of: Self.swim.uri)?.uri == copy.uri)

        let toast = try #require(app.toasts.toasts.last)
        #expect(toast.message == TrackThisToo.made(TrackerValue(raw: copy.value), visibility: app.store.defaultVisibility))
        #expect(toast.action?.label == TrackThisToo.open)
    }

    /// A health one has no default: who can see it is asked, and nothing is
    /// copied until it is answered (D-35).
    @Test func aHealthOneAsksFirst() async throws {
        let app = try await launch("-fixture default"), before = app.store.trackers.count, overlays = app.router.overlays
        var sleep = Self.swim
        sleep.uri = "at://did:plc:jonas/app.ethogram.number/sleep"
        sleep.name = "Sleep"
        sleep.record?["name"] = "Sleep"
        #expect(app.trackThisToo.copy(sleep) == nil && app.store.trackers.count == before)
        let asked = try #require(overlays.open.last)
        guard case .who(var ask, let answer) = asked.payload else {
            Issue.record("It didn’t ask")
            return
        }
        #expect(ask.title == "Who can see Sleep?" && ask.answer == nil && ask.action == "Track this too")
        ask.visibility = .public
        overlays.close(asked.id)
        answer(try #require(ask.answer))
        let copy = try #require(app.store.savedCopy(of: sleep.uri))
        #expect(copy.value["visibility"] == "public" && app.store.trackers.count == before + 1)
        // Put away, nothing is copied.
        #expect(app.trackThisToo.copy({ var nap = sleep; nap.uri += "-2"; return nap }()) == nil)
        overlays.close(try #require(overlays.open.last).id)
        #expect(app.store.trackers.count == before + 1 && overlays.open.isEmpty)
    }

    /// Until your trackers are read, having no copy here proves nothing.
    @Test func itHoldsUntilYoursAreRead() async throws {
        let app = try await launch("-fixture default", loaded: false)
        #expect(app.trackThisToo.copy(Self.swim) == nil && app.store.trackers.isEmpty)
        #expect(app.toasts.toasts.last?.message == TrackThisToo.waits(app.store.ownRecords)?.toast)
    }

    /// A row the AppView sent without its record can't be copied, and says nothing.
    @Test func aRowWithNothingToCopy() async throws {
        let app = try await launch("-fixture default"), before = app.store.trackers.count
        var bare = Self.swim
        bare.record = nil
        var odd = Self.swim
        odd.kind = "unheard-of"
        #expect(app.trackThisToo.copy(bare) == nil && app.trackThisToo.copy(odd) == nil)
        #expect(app.store.trackers.count == before && app.toasts.toasts.isEmpty)
    }

    // MARK: The strip

    @Test func aChallengeWearsItsTrackersColour() async throws {
        let app = try await launch("-fixture default"), now = app.clock.now()
        let entries = FriendsGroups.challengeEntries(
            challenges: app.store.challenges, participations: app.store.participations, now: now, cal: app.clock.cal)
        let running = try #require(entries.first { $0.joined })
        let tracker = try #require(running.tracker(in: app.store))
        #expect(running.color(in: app.store).rawValue == Groups.challengeColor(running.challenge, tracker: tracker))
    }
}
