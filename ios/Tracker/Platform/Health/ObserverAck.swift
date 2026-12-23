// The word HealthKit waits for after it says that something changed
// (docs/ios/port/20-healthkit.md §3, §5.4): after three it never hears, it
// stops starting the app.

import HealthKit

/// HealthKit's completion handler is a plain block, which the checker won't let
/// cross to another thread. Any thread may call it, once.
nonisolated struct ObserverAck: @unchecked Sendable {
    private let handler: () -> Void

    init(_ handler: @escaping () -> Void) { self.handler = handler }

    func callAsFunction() { handler() }
}
