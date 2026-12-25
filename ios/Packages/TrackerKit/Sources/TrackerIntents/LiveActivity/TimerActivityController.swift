// Starting, changing and ending the clock's Live Activity
// (docs/ios/port/21-appintents-siri.md §11.2; 00-conventions.md C-73), and the
// only code that touches ActivityKit. An activity is its account's: another
// account's is ended, never given this one's clock.

#if canImport(AppIntents) && os(iOS)
import ActivityKit
import Foundation
import TrackerKit

@MainActor
public final class TimerActivityController {
    public static let shared = TimerActivityController()

    private typealias Clock = Activity<TimerActivityAttributes>

    private var last: Task<Void, Never>?

    private init() {}

    /// Shows a clock, in the activity already there when it is this account's.
    /// With the app in the background it can only start one from inside a
    /// `LiveActivityIntent`.
    public func show(_ clock: RunningClockSnapshot, accountDID: String) async {
        await inTurn { await self.present(clock, accountDID) }
    }

    /// Ends every activity, or only `accountDID`'s.
    public func end(accountDID: String? = nil) async {
        await inTurn { await self.end { accountDID == nil || $0 == accountDID } }
    }

    /// Has the activity say what the store does: at launch, after a load and
    /// at every account change, with the account you're in. Its clock may have
    /// been started or stopped on another device.
    public func reconcile(with clock: RunningClockSnapshot?, accountDID: String?) async {
        if let clock, let accountDID {
            await show(clock, accountDID: accountDID)
        } else {
            await end()
        }
    }

    /// The same from inside a clock intent's `perform()`, with what `service`
    /// says when this one's turn comes: the clock it started may have been
    /// stopped in the app by then.
    public func follow(_ service: any TrackerIntentService) async {
        await inTurn {
            guard let accountDID = await service.accountDID() else { return await self.end { _ in true } }
            // Not known, it stays as it is.
            guard case .success(let clock) = await Self.clock(of: service) else { return }
            if let clock { await self.present(clock, accountDID) } else { await self.end { _ in true } }
        }
    }

    private static func clock(of service: any TrackerIntentService) async -> Result<RunningClockSnapshot?, any Error> {
        do { return .success(try await service.runningClock()) } catch { return .failure(error) }
    }

    /// One at a time: two at once would each find no activity and start one.
    private func inTurn(_ work: @escaping @MainActor () async -> Void) async {
        let before = last
        let task = Task {
            await before?.value
            await work()
        }
        last = task
        await task.value
    }

    private func present(_ clock: RunningClockSnapshot, _ accountDID: String) async {
        await end { $0 != accountDID }
        let content = ActivityContent(state: TimerActivityAttributes.ContentState(clock), staleDate: nil)
        if await Self.update(accountDID, to: content) { return }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        // Refused, the clock runs all the same.
        _ = try? Clock.request(attributes: TimerActivityAttributes(accountDID: accountDID), content: content, pushType: nil)
    }

    /// Whether the account has one to give the content to.
    @concurrent private nonisolated static func update(_ accountDID: String, to content: ActivityContent<Clock.ContentState>) async -> Bool {
        for activity in Clock.activities where activity.attributes.accountDID == accountDID && [.active, .stale].contains(activity.activityState) {
            if activity.content.state != content.state { await activity.update(content) }
            return true
        }
        return false
    }

    private func end(_ isTheirs: (_ accountDID: String) -> Bool) async {
        for activity in Clock.activities where isTheirs(activity.attributes.accountDID) {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
#endif
