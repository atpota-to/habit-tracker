// What `AuthSession` is handed besides its client (docs/ios/port/
// 03-services.md §5.2 rows 31 and 35): a web auth sheet that comes back as it
// is told to, and 02's sign-out coordinator, recorded. Helpers, not a suite.

import Foundation
import Synchronization
@testable import TrackerKit

/// `WebAuthenticator` with each trip's end scripted.
@MainActor final class FakeWebAuthenticator: WebAuthenticator {
    enum End {
        case address(String)
        case error(any Error)
    }

    private var ends: [End]
    private(set) var opened: [String] = []
    private(set) var callbacks: [NativeCallback] = []

    nonisolated init(_ ends: End...) {
        self.ends = ends
    }

    func then(_ end: End) {
        ends.append(end)
    }

    func authenticate(url: URL, callback: NativeCallback) async throws -> URL {
        opened.append(url.absoluteString)
        callbacks.append(callback)
        guard !ends.isEmpty else { throw WebAuthError.failed("no sheet was expected") }
        switch ends.removeFirst() {
        case .address(let address): return URL(string: address)!
        case .error(let error): throw error
        }
    }
}

/// `SignOutCoordinator` that writes down what it is asked, in order.
@MainActor final class FakeCoordinator: SignOutCoordinator {
    private(set) var calls: [String] = []
    /// What `settleLocalClock` answers.
    var clockSettles = true
    /// What `flushPending` finds left.
    var left = ChangesLeft()
    /// Accounts whose snapshot holds a clock running only here.
    var clocks: Set<String> = []
    /// Runs inside `switchStores`, before it returns.
    var onSwitch: (@MainActor (String) async -> Void)?

    nonisolated init() {}

    func settleLocalClock() -> Bool {
        calls.append("settleLocalClock")
        return clockSettles
    }

    func resetAfterSignOut(carryOn: Bool) async { calls.append("resetAfterSignOut(\(carryOn))") }
    func spacesNeedRefresh() { calls.append("spacesNeedRefresh") }

    func flushPending() async -> ChangesLeft {
        calls.append("flushPending")
        return left
    }

    func unkeptChanges() async -> Int { left.unkept }

    func switchStores(to did: String) async {
        calls.append("switchStores(\(did))")
        await onSwitch?(did)
    }

    func deviceClock(of did: String) -> Bool { clocks.contains(did) }
    /// What this device's copy of each account says; none has one.
    var copies: [String: OnboardingFacts] = [:]
    func copyAhead(of did: String) async -> OnboardingFacts? { copies[did] }
    func forgetAccountOnDevice(_ did: String) async { calls.append("forgetAccountOnDevice(\(did))") }

    /// Accounts this device can't let go of whole.
    var stuck: Set<String> = []
    /// Runs inside `eraseAccountOnDevice`, before it answers.
    var onErase: (@MainActor (String) async -> Void)?
    /// How many changes of each account were never sent.
    var unsent: [String: Int] = [:]

    func eraseAccountOnDevice(_ did: String, inUse: Bool) async -> Bool {
        calls.append("erase(\(did)\(inUse ? ", in use" : ""))")
        await onErase?(did)
        return !stuck.contains(did)
    }

    func unsent(of did: String) -> Int { unsent[did, default: 0] }
    func closeForDeletion(_ did: String) async { calls.append("closeForDeletion(\(did))") }
    func reopen(_ did: String) async { calls.append("reopen(\(did))") }
    func signedIn(_ did: String) { calls.append("signedIn(\(did))") }
    func sayErased(_ handle: String?, unsent: Int) { calls.append("sayErased(\(handle ?? "nobody"), \(unsent))") }

    func takeCalls() -> [String] {
        defer { calls = [] }
        return calls
    }
}
