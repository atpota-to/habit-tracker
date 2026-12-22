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
    /// How many changes `flushPending` finds left.
    var pending = 0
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

    func flushPending() async -> Int {
        calls.append("flushPending")
        return pending
    }

    func switchStores(to did: String) async {
        calls.append("switchStores(\(did))")
        await onSwitch?(did)
    }

    func deviceClock(of did: String) -> Bool { clocks.contains(did) }
    func forgetAccountOnDevice(_ did: String) async { calls.append("forgetAccountOnDevice(\(did))") }

    func takeCalls() -> [String] {
        defer { calls = [] }
        return calls
    }
}
