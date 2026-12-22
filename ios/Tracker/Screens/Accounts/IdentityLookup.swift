// Looking up the account behind a typed handle, before the trip to its host
// (docs/ios/port/11-screens-home-checkin.md §11.3; `src/screens/accounts/
// useIdentityLookup.js`): for Sign in and the Accounts sheet. One lookup at a
// time, and never so quick that the button's spinner only flashes.

import Observation
import TrackerKit

@MainActor @Observable final class IdentityLookup {
    @ObservationIgnored private var running: Task<IdentityLookupResult, Never>?

    /// Looks `value` up (`SignInIdentity.normalize`'s answer) and drops the
    /// lookup before it.
    func lookup(_ value: String, in identity: IdentityService) async -> IdentityLookupResult {
        cancel()
        let task = Task { await Self.ask(identity, value) }
        running = task
        defer { if running == task { running = nil } }
        let result = await withTaskCancellationHandler { await task.value } onCancel: { task.cancel() }
        return task.isCancelled ? .aborted : result
    }

    /// Drops the lookup under way, which then answers `.aborted`.
    func cancel() {
        running?.cancel()
        running = nil
    }

    private static func ask(_ identity: IdentityService, _ value: String) async -> IdentityLookupResult {
        let clock = ContinuousClock(), least = clock.now + SignInFlow.findingLeast
        let result: IdentityLookupResult
        do {
            result = .identity(try await identity.resolveSignInIdentity(value))
        } catch is CancellationError {
            return .aborted
        } catch is IdentityNotFound {
            result = .notFound
        } catch {
            result = .failed
        }
        do { try await clock.sleep(until: least) } catch { return .aborted }
        return result
    }
}
