// The clock's toast words (12 §1.4, §13): what `hooks/useTrackerClock.js`'s
// `stopClockWithToast` and `startClockWithToast` say once the store's clock
// has stopped or started, and what `hooks/useArmedClock.js`'s `stop` says.
// The app's `ClockActions` makes the store calls and pushes these.
//
// Only the words are here (00 §4.1, 12's cross-spec note): how long the clock
// ran is `Clocks.elapsedSeconds` (04's `ClockMemory.swift`), and the figure
// is `DurationText.formatDurationPadded`, so each function takes the whole
// seconds the clock ran, as the JS takes `elapsedSeconds(startedAt)`.
//
// A name is a tracker's `name` as the record holds it, nil when the tracker
// is not in the store (or names none). It is printed as it is, not trimmed:
// the JS's `name || fallback` takes any text but `""`.

/// A toast as words: what `ToastCenter.push` is handed (00 §3.12), less the
/// closure of its button, which the caller makes.
public struct ToastWords: Sendable, Hashable {
    public var message: String
    public var kind: ToastKind
    public var ttl: Duration
    /// The label of the toast's button (`Undo`), when it has one.
    public var action: String?

    public init(_ message: String, _ kind: ToastKind, ttl: Duration, action: String? = nil) {
        self.message = message
        self.kind = kind
        self.ttl = ttl
        self.action = action
    }
}

public enum ClockWords {
    /// `stopClockWithToast`: `Logged 1h 06m of Reading` (success, 2.5 s).
    /// `name` is the stopped clock's tracker's, else `the other tracker`.
    public static func stopped(seconds: Int, name: String?) -> ToastWords {
        ToastWords("Logged \(figure(seconds)) of \(or(name, "the other tracker"))", .success, ttl: .milliseconds(2500))
    }

    /// `startClockWithToast`, when it stopped another tracker's clock to
    /// start this one: `Logged 1h 06m of Reading. Run is running now.`
    /// (success, 3.5 s). `seconds` and `other` are the clock that stopped
    /// (`other` falls back to `the other tracker`), `name` the tracker
    /// started (`This tracker`). A start with no other clock running says
    /// nothing.
    public static func startedOver(seconds: Int, other: String?, name: String?) -> ToastWords {
        ToastWords("Logged \(figure(seconds)) of \(or(other, "the other tracker")). \(or(name, "This tracker")) is running now.",
                   .success, ttl: .milliseconds(3500))
    }

    /// `useArmedClock`'s `stop`: `Logged 1h 06m` (info, 2.5 s), with no
    /// name. The armed clock is what the App Intents and the Control Center
    /// control start (C-27); no screen uses it.
    public static func armedStopped(seconds: Int) -> ToastWords {
        ToastWords("Logged \(figure(seconds))", .info, ttl: .milliseconds(2500))
    }

    /// `formatDurationPadded(secs)`.
    private static func figure(_ seconds: Int) -> String {
        DurationText.formatDurationPadded(Double(seconds))
    }

    /// `name || fallback`.
    private static func or(_ name: String?, _ fallback: String) -> String {
        guard let name, !name.isEmpty else { return fallback }
        return name
    }
}
