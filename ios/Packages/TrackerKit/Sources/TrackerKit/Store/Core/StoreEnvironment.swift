import Foundation
import Synchronization

// What the stores take from the world around them (00 §3.8, 02 §3.3): the
// clock, new ids, whether the device is online, and where their files are.
// trackerStore.js reads these as globals (`new Date()`, `generateRkey()`,
// `newOpId()`, `navigator.onLine`, localStorage); here each is handed in,
// so a test can hand in its own.
//
// For now this file holds everything but `StoreServices`, the protocol of
// every network call the store makes (00 §3.7): it names types of units
// that are not built yet, so unit 3k declares it here with the store.
//
// `SystemStoreClock`, `SystemIDSource` and `TIDGenerator.shared` are the
// only TrackerKit code that reads `Date()`, `TimeZone.current`,
// `Locale.current` or a random source (C-31). Everything else takes `now:`,
// `cal:` and `locale:`.

// MARK: - The clock

/// The moment, the device's time zone and its locale.
public protocol StoreClock: Sendable {
    /// `new Date()`.
    func now() -> Date
    /// The device's zone at the time of the call: every local day the store
    /// works out (an entry's `date`, "today") is a day there.
    var cal: JSCalendar { get }
    /// The device's locale. For formatting only: the app's words are English.
    var locale: Locale { get }
}

/// The device's own clock, zone and locale, read at each call.
public struct SystemStoreClock: StoreClock {
    public init() {}

    public func now() -> Date {
        Date()
    }

    public var cal: JSCalendar {
        .current
    }

    public var locale: Locale {
        .current
    }
}

/// A clock that stands still, in a zone and a locale of the caller's
/// choosing: tests and previews.
public struct FixedStoreClock: StoreClock {
    private let moment: Date
    public let cal: JSCalendar
    public let locale: Locale

    public init(now: Date, timeZone: TimeZone, locale: Locale) {
        moment = now
        cal = JSCalendar(timeZone: timeZone)
        self.locale = locale
    }

    public func now() -> Date {
        moment
    }
}

// MARK: - Ids

/// Where a new record key and a new outbox op id come from.
public protocol IDSource: Sendable {
    /// utils/tid.js#generateTid: a new record key, larger than every one
    /// before it.
    func tid() -> String
    /// trackerStore.js `newOpId`: an id no other queued op has, so the drain
    /// can tell the op it wrote from a newer one under the same key
    /// (02 §2.3). Only that it is unique matters.
    func opId() -> String
}

/// Ids from the process's TID generator, the clock and a random source.
public struct SystemIDSource: IDSource {
    public init() {}

    public func tid() -> String {
        TIDGenerator.shared.next()
    }

    /// `${Date.now().toString(36)}-${(++_opSeq).toString(36)}-${Math.random().toString(36).slice(2, 8)}`:
    /// the millisecond, how many ids this process has made, and six random
    /// characters, each in base 36.
    ///
    /// The JS cuts its random part from a fraction's digits, so it can be
    /// shorter than six; here it is always six.
    public func opId() -> String {
        let ms = Int64(JSTime.ms(Date()))
        let seq = OpSequence.shared.next()
        let draw = String(UInt32.random(in: 0..<OpSequence.draws), radix: 36)
        let padding = String(repeating: "0", count: 6 - draw.utf8.count)
        return "\(String(ms, radix: 36))-\(String(seq, radix: 36))-\(padding)\(draw)"
    }
}

/// trackerStore.js `_opSeq`: how many op ids this process has made. One for
/// the process, as the JS has one for the page.
private final class OpSequence: Sendable {
    static let shared = OpSequence()
    /// 36 to the 6th: one more than the largest six characters of base 36.
    static let draws: UInt32 = 2_176_782_336

    private let last = Mutex<UInt64>(0)

    func next() -> UInt64 {
        last.withLock { held in
            held &+= 1
            return held
        }
    }
}

// MARK: - Connectivity

/// `navigator.onLine`: whether the device has a network. True until known
/// otherwise.
///
/// The app's `NetworkMonitor` (over `NWPathMonitor`) is the one that knows
/// (02 §3.9); a test hands in its own.
@MainActor public protocol ConnectivityProvider: AnyObject {
    var isOnline: Bool { get }
}

// MARK: - Files

/// Where the store keeps its files, under one folder (02 §3.6).
///
/// In the app that folder is in the App Group's container, so a widget can
/// read a snapshot (00 §2 "App Group files", C-18): `inContainer(_:)`. A
/// test hands in a folder of its own. Nothing here touches the disk: the
/// snapshot cache and the outbox log make their folders when they write,
/// and whoever makes the root keeps it out of backups.
public struct StoreFiles: Sendable, Hashable {
    /// The folder everything is under.
    public let root: URL

    public init(root: URL) {
        self.root = root
    }

    /// The folder's place inside the App Group's container.
    public static let containerPath = "Library/Application Support/TrackerStore"

    /// The files under `Library/Application Support/TrackerStore/` of a
    /// container (the App Group's, from `SharedContainer`).
    public static func inContainer(_ container: URL) -> StoreFiles {
        StoreFiles(root: container.appendingPathComponent(containerPath, isDirectory: true))
    }

    /// `snapshots/`: one cold-paint snapshot for each account that has
    /// signed in here.
    public var snapshotsDirectory: URL {
        root.appendingPathComponent("snapshots", isDirectory: true)
    }

    /// `snapshots/<name>.json`: an account's snapshot, the web's
    /// `localStorage['tracker-cache-v2-<did>']`.
    ///
    /// A localStorage key can be any text; a file name cannot. So that no
    /// DID names a folder or another account's file, on any volume, the
    /// name is the DID as `encodeURIComponent` writes it, with capitals
    /// escaped too (`did%3Aplc%3Aabc.json`, `did%3Aplc%3A%41%42%43.json`):
    ///
    /// - A `/` becomes `%2F`, and a `%` that is already there (a did:web
    ///   with a port) becomes `%25`.
    /// - The name's only capitals are an escape's hex digits, so a volume
    ///   that ignores case (macOS's, the Simulator's) still tells
    ///   `did:web:A.com` from `did:web:a.com`. The name is ASCII, so a
    ///   volume that ignores Unicode normalization does too.
    /// - A name longer than a file name may be (255 bytes, on APFS as on
    ///   Linux: a did:web host past 238 characters) is
    ///   `sha256=<the SHA-256 of the DID's UTF-8, in hex>.json`. An escaped
    ///   DID never holds `=`, so the two kinds never meet.
    ///
    /// `URIComponent.decode` gives the DID back from an escaped name.
    public func snapshot(did: String) -> URL {
        snapshotsDirectory.appendingPathComponent(Self.snapshotName(did: did), isDirectory: false)
    }

    /// The longest file name APFS and Linux's file systems take, in bytes.
    private static let longestName = 255

    private static func snapshotName(did: String) -> String {
        let upper = Array("0123456789ABCDEF".utf8)
        var name: [UInt8] = []
        name.reserveCapacity(did.utf8.count + 5)
        for byte in did.utf8 {
            switch byte {
            case UInt8(ascii: "a")...UInt8(ascii: "z"), UInt8(ascii: "0")...UInt8(ascii: "9"):
                name.append(byte)
            case _ where "-_.!~*'()".utf8.contains(byte):
                name.append(byte)
            default:
                name += [UInt8(ascii: "%"), upper[Int(byte >> 4)], upper[Int(byte & 0x0F)]]
            }
        }
        name += ".json".utf8
        guard name.count > longestName else { return String(decoding: name, as: UTF8.self) }
        let lower = Array("0123456789abcdef".utf8)
        var hashed = Array("sha256=".utf8)
        for byte in SHA256.hash(Array(did.utf8)) {
            hashed += [lower[Int(byte >> 4)], lower[Int(byte & 0x0F)]]
        }
        hashed += ".json".utf8
        return String(decoding: hashed, as: UTF8.self)
    }

    /// `outbox/`.
    public var outboxDirectory: URL {
        root.appendingPathComponent("outbox", isDirectory: true)
    }

    /// `outbox/outbox.jsonl`: the queue of writes not yet on the PDS, for
    /// every account (the web's IndexedDB `tracker-outbox-v2`).
    public var outboxLog: URL {
        outboxDirectory.appendingPathComponent("outbox.jsonl", isDirectory: false)
    }
}

// MARK: - Timers

/// `setTimeout` and `Date.now()` as the small stores use them: a toast's
/// life and how much of it is left when it is held, the wait before the
/// sync words say so (02 §3.7).
///
/// The stores take one so that a test can move time by hand and compare
/// with the JS step for step. It is not part of the package's API: the
/// public initializers make a `SystemStoreTimers`.
@MainActor protocol StoreTimers: AnyObject {
    /// Time since some fixed moment. Only a difference of two means
    /// anything.
    var now: Duration { get }
    /// `setTimeout(body, delay)`: runs `body` on the main actor once `delay`
    /// has passed, unless the timer is cancelled first. A delay of nothing
    /// or less runs it as soon as the caller has finished, never inside
    /// this call.
    func after(_ delay: Duration, _ body: @escaping @MainActor () -> Void) -> StoreTimer
}

/// One `setTimeout` that has not fired. `cancel()` is `clearTimeout`: after
/// it the body never runs, even when its time has already passed.
@MainActor final class StoreTimer {
    private var onCancel: (@MainActor () -> Void)?

    init(onCancel: @escaping @MainActor () -> Void) {
        self.onCancel = onCancel
    }

    func cancel() {
        onCancel?()
        onCancel = nil
    }
}

/// Timers that run in real time, on the main queue, which is where the main
/// actor runs.
///
/// 02 §3.7 has a `setTimeout` as a `Task` that sleeps and then runs the
/// body. That is late by however long Swift's shared threads are busy: a
/// sleeping task needs one of them to wake, and counts its sleep from when
/// it first ran. The main queue's own timer needs neither. Its time is
/// fixed when it is set, and it is put in the main queue's line at that
/// time, so of two timers, or of a timer and anything else that waits for
/// the main actor, the one whose time came first runs first, as on a
/// page's event loop.
///
/// Each is a strict timer with no leeway. `asyncAfter` lets a timer run up
/// to a tenth of its delay late (libdispatch's leeway), which Linux ignores
/// and an Apple device may use to group wake-ups: a 3.5 s toast could stay
/// 3.85 s. A strict timer is held to its time on both.
///
/// Time is the device's uptime, for the timers and for `now` alike: it
/// stands still while the device sleeps.
@MainActor final class SystemStoreTimers: StoreTimers {
    private let origin = SuspendingClock.now

    init() {}

    var now: Duration {
        origin.duration(to: .now)
    }

    func after(_ delay: Duration, _ body: @escaping @MainActor () -> Void) -> StoreTimer {
        // A time that never comes (more nanoseconds than can be counted,
        // or a moment past what dispatch can name, which it reads as
        // never): nothing to set and nothing to keep.
        guard let interval = Self.interval(delay) else { return StoreTimer {} }
        let deadline = DispatchTime.now() + interval
        guard deadline != .distantFuture else { return StoreTimer {} }
        let source = DispatchSource.makeTimerSource(flags: .strict, queue: .main)
        let timer = StoreTimer { source.cancel() }
        // The source keeps the handle and the handle the source, so a timer
        // runs whether or not its caller keeps the handle, on every platform.
        // Cancelling, which the timer does as it runs, lets both go. A
        // cancel on the main actor before the body has started holds, even
        // when its time has passed.
        source.setEventHandler {
            MainActor.assumeIsolated {
                timer.cancel()
                body()
            }
        }
        source.schedule(deadline: deadline, repeating: .never, leeway: .nanoseconds(0))
        source.resume()
        return timer
    }

    /// The delay in whole nanoseconds, rounded up so that a timer is never
    /// early. Nothing or less is no delay; more than can be counted is
    /// never (nil).
    private static func interval(_ delay: Duration) -> DispatchTimeInterval? {
        guard delay > .zero else { return .nanoseconds(0) }
        let (seconds, attoseconds) = delay.components
        let whole = seconds.multipliedReportingOverflow(by: 1_000_000_000)
        let part = (attoseconds + 999_999_999) / 1_000_000_000
        let sum = whole.partialValue.addingReportingOverflow(part)
        guard !whole.overflow, !sum.overflow, let nanoseconds = Int(exactly: sum.partialValue) else { return nil }
        return .nanoseconds(nanoseconds)
    }
}
