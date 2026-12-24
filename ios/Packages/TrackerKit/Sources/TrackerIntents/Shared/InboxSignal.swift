// Words between the app and its extensions with nothing in them but that
// something changed (docs/ios/port/00-conventions.md §2, C-16): Darwin
// notifications, which reach a process that is running and wake none.

#if canImport(AppIntents)
import Foundation

/// A request was put in the intent inbox.
public enum InboxSignal {
    static let signal = DarwinSignal(name: "to.atpota.tracker.intent-inbox")

    public static func post() { signal.post() }

    /// - Returns: what to keep for as long as `handler` should be called.
    public static func observe(_ handler: @escaping @Sendable () -> Void) -> DarwinObservation { signal.observe(handler) }
}

struct DarwinSignal: Sendable {
    let name: String

    func post() {
        CFNotificationCenterPostNotification(CFNotificationCenterGetDarwinNotifyCenter(), CFNotificationName(name as CFString), nil, nil, true)
    }

    func observe(_ handler: @escaping @Sendable () -> Void) -> DarwinObservation { DarwinObservation(name: name, handler) }
}

/// Listens until it is let go of.
public final class DarwinObservation: Sendable {
    private let handler: @Sendable () -> Void

    init(name: String, _ handler: @escaping @Sendable () -> Void) {
        self.handler = handler
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(), Unmanaged.passUnretained(self).toOpaque(),
            { _, observer, _, _, _ in
                guard let observer else { return }
                Unmanaged<DarwinObservation>.fromOpaque(observer).takeUnretainedValue().handler()
            },
            name as CFString, nil, .deliverImmediately)
    }

    deinit {
        CFNotificationCenterRemoveEveryObserver(CFNotificationCenterGetDarwinNotifyCenter(), Unmanaged.passUnretained(self).toOpaque())
    }
}
#endif
