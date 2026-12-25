// The Live Activity a clock intent leaves (docs/ios/port/21-appintents-siri.md
// §11.2; 00-conventions.md C-73), with the system's own activities: one for the
// clock that runs, its account's and no other's, and none once none does.

import ActivityKit
import Foundation
import os
import Testing
import TrackerKit

@testable import Tracker
@testable import TrackerIntents

@MainActor @Suite(.serialized, .enabled(if: ActivityAuthorizationInfo().areActivitiesEnabled)) struct TimerActivityTests {
    private static let me = "did:plc:activityme", other = "did:plc:activityother"
    private let controller = TimerActivityController.shared

    /// The activities on show.
    private var shown: [Activity<TimerActivityAttributes>] {
        Activity<TimerActivityAttributes>.activities.filter { [.active, .stale].contains($0.activityState) }
    }

    private func clock(_ name: String, of did: String, minutes: Double) -> RunningClockSnapshot {
        RunningClockSnapshot(trackerID: "at://\(did)/to.atpota.tracker.time/\(name)", trackerName: name, category: nil,
                             startedAt: Date(timeIntervalSince1970: 1_790_000_000 - minutes * 60), labelID: .moss)
    }

    /// An account's, where `running` is what runs.
    private func service(of did: String?, _ running: RunningClockSnapshot?) throws -> InboxIntentService {
        let folder = URL.temporaryDirectory.appending(path: "activity-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: "snapshot.json")
        try WidgetSnapshot(did: did, writtenAt: "2026-10-18T19:20:00.000Z").write(to: file)
        return InboxIntentService(reader: WidgetSnapshotReader(url: file), inbox: CoordinatedInboxFile(url: folder.appending(path: "inbox")),
                                  clock: .init(read: { running }, write: { _ in }, asked: {}), now: { Date() }, cal: { .current },
                                  locale: { .current })
    }

    private func wait(_ isTrue: () -> Bool) async throws {
        for _ in 0..<500 where !isTrue() { try await Task.sleep(for: .milliseconds(20)) }
        #expect(isTrue(), "\(shown.map { "\($0.attributes.accountDID) \($0.content.state.trackerName)" })")
    }

    @Test func itFollowsTheClock() async throws {
        await controller.end()
        try await wait { shown.isEmpty }
        let reading = clock("Reading", of: Self.me, minutes: 10), piano = clock("Piano", of: Self.me, minutes: 2)
        // Two at once make one.
        let first = try service(of: Self.me, reading)
        async let one: Void = controller.follow(first)
        async let two: Void = controller.follow(first)
        _ = await (one, two)
        try await wait { shown.map(\.content.state) == [.init(reading)] }
        let made = try #require(shown.first)
        #expect(made.attributes.accountDID == Self.me)
        // Another clock is said by the same activity.
        await controller.follow(try service(of: Self.me, piano))
        try await wait { shown.first?.content.state == .init(piano) }
        #expect(shown.map(\.id) == [made.id])
        // Another account's clock is never given it.
        await controller.follow(try service(of: Self.other, clock("Reading", of: Self.other, minutes: 1)))
        try await wait { shown.map(\.attributes.accountDID) == [Self.other] }
        #expect(shown.first?.id != made.id)
        // Nothing runs, or nobody is in.
        await controller.follow(try service(of: Self.other, nil))
        try await wait { shown.isEmpty }
        await controller.follow(first)
        try await wait { shown.count == 1 }
        await controller.follow(try service(of: nil, reading))
        try await wait { shown.isEmpty }
    }
}
