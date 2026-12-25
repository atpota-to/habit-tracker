// When the widgets' file is worked out again (docs/ios/port/
// 21-appintents-siri.md §3.5): once for a change of what it says, and never
// for one of anything else. How much a time costs is TrackerKitTests'
// `WidgetSnapshotCostTests`.

import Foundation
import Testing
import TrackerKit

@testable import Tracker

@MainActor struct WidgetSnapshotWriterTests {
    @Test func aChangeIsReadOnce() async throws {
        let arguments = try #require(try PreviewArguments(launch: ["Tracker", "-fixture", "default"]))
        let world = try PreviewFixture.world(arguments, timeZone: try #require(TimeZone(identifier: "Europe/London")))
        let container = AppContainer.preview(world), store = container.store
        await container.start()
        try await wait { store.loadedAt != nil }

        // One of its own, which waits for hardly anything between two.
        let file = world.files.widgetSnapshot.deletingLastPathComponent().appending(path: "again.json")
        var readings = 0, written = 0
        let writer = WidgetSnapshotWriter(store: store, clock: container.clock, file: file, pause: .milliseconds(1),
                                          challenge: { readings += 1; return $0 }, didWrite: { _, _ in written += 1 })
        writer.follow()
        try await wait { written == 1 }
        // Whatever start left to be done is done.
        try await settle()
        (readings, written) = (0, 0)

        let run = try #require(store.trackers.first { $0.tracker.name == "Run" }), entry = try #require(store.entriesByTracker[run.uri]?.last)
        store.followUser("did:plc:someone")
        _ = store.likeSubject(subjectUri: entry.uri)
        await store.savePreferences(["haptics": .set(false)])
        try await settle()
        #expect(readings == 0, "nothing of the file's")

        // The same account, read again and found as it was.
        await store.load()
        try await settle()
        #expect(readings == 0, "a load that brought nothing new")

        let stretch = try #require(store.trackers.first { $0.tracker.name == "Stretch" })
        store.logNumber(stretch, value: 1, date: container.clock.cal.dayKey(container.clock.now()))
        try await wait { written == 1 }
        try await settle()
        #expect(readings == 1 && written == 1)
    }

    /// Long enough for the writer to have heard of a change.
    private func settle() async throws {
        for _ in 0..<20 { try await Task.sleep(for: .milliseconds(10)) }
    }

    private func wait(_ isDone: () -> Bool, at place: SourceLocation = #_sourceLocation) async throws {
        for _ in 0..<1000 where !isDone() { try await Task.sleep(for: .milliseconds(10)) }
        #expect(isDone(), sourceLocation: place)
    }
}
