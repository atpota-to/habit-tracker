import Foundation

// utils/oneTap.js (05 §2.17, §5.17): the one-tap action a tracker offers in
// a list row (the Trackers list, Home when no check-in is due): what its
// button says and what pressing it does. The check-in is optional (D-15),
// so every tracker is loggable from a row in one tap or one sheet. Pure:
// the app's `OneTapModel` binds the answer to the store and the log sheet
// (12 §2.5).
//
// Also the word a `sheet` action shows, which the web keeps in the row
// itself (`screens/trackers/TrackerListRow.jsx#sheetWord`, 12 §13).

/// What pressing a row's one-tap button does (05 §3.4).
public enum OneTapKind: String, Sendable, CaseIterable {
    /// Mark a yes / no tracker done today, or not (`tapToggle`).
    case toggle
    /// Add the counter's step to today (`stepCounter`).
    case step
    /// Open the log sheet.
    case sheet
    /// Start the clock on a time tracker.
    case start
    /// Stop the clock running on this tracker.
    case stop
    /// Open the tracker's page (a game, a project).
    case open
}

/// oneTapFor's answer.
public struct OneTapAction: Sendable, Hashable {
    public var action: OneTapKind
    /// The visible word: `Done`, `+1`, `Log`, `Start`, `Stop`, `Open`.
    public var label: String
    /// The JS's `ariaLabel`: the button's full name for VoiceOver. A
    /// toggle's never changes with its state ("Stretch done today"); its
    /// `pressed` says whether it is done.
    public var accessibilityLabel: String
    /// Logged today: a toggle that is done, a counter above 0, an amount
    /// with a value today. Always false for the other substrates.
    public var done: Bool
    /// A toggle's pressed state, nil for every other action.
    public var pressed: Bool?
    /// A counter's step, scaled (what `stepCounter` adds), nil for every
    /// other action. An `Int`, as 02's `stepCounter(delta:)` takes it (00
    /// §5: record numbers are `Int`). A scaled step past `Int`'s range
    /// (`entry.step` 1e21, or 1e13 at six decimals), which the JS keeps as
    /// a double no record can store, is held at `Int.max`.
    public var step: Int?

    public init(action: OneTapKind, label: String, accessibilityLabel: String, done: Bool, pressed: Bool?, step: Int?) {
        self.action = action
        self.label = label
        self.accessibilityLabel = accessibilityLabel
        self.done = done
        self.pressed = pressed
        self.step = step
    }
}

public enum OneTap {
    /// oneTapFor: the action a row offers for `tracker`, or nil when it
    /// takes none from a row: no tracker or no `uri`, an archived tracker,
    /// and a number tracker that fills itself in.
    ///
    /// `entries` are the tracker's own; `running` is the store's running
    /// clock. `now` is the moment "today" is read at: the JS reads the real
    /// clock inside `todayValueScaled` (00 C-32). `healthDevice` is this
    /// device's Apple Health state: the JS's `hasConnection` here means
    /// "logs itself", which is `Connections.logsItself` (00 C-8), and a
    /// sensitive type's link is only on the device. Pass nil where there
    /// is none.
    public static func action(for tracker: TrackerRef?, entries: [EntryRef], running: RunningClock?, now: Date,
                              cal: JSCalendar, healthDevice: HealthDeviceState?) -> OneTapAction? {
        guard let tracker, !tracker.uri.isEmpty else { return nil }
        let v = tracker.value
        if jsTruthy(v["archivedAt"]) { return nil }
        let name = jsTruthyText(v["name"]) ?? "this tracker"

        switch tracker.substrate {
        case .number?:
            if Connections.logsItself(tracker, device: healthDevice?.trackers[tracker.uri]) { return nil }
            // `inputMethodOf(tracker) || 'value'`
            let input = jsTruthyText(v["inputMethod"]) ?? "value"
            // `todayValueScaled(entries)`: nil when today has no entry, or
            // its entry no value (`today != null`).
            let today = Metrics(cal: cal).todayValueScaled(entries.map(\.dayValue), now: now) ?? nil
            if JSText.utf8Equal(input, "toggle") {
                // One name whatever the state: a reader hears "Stretch done
                // today, toggle button, selected".
                let done = jsNumberOrZero(today) >= 1
                return OneTapAction(action: .toggle, label: "Done", accessibilityLabel: "\(name) done today",
                                    done: done, pressed: done, step: nil)
            }
            if JSText.utf8Equal(input, "counter") {
                // The step is a real number (`value.entry.step`), as
                // readings.pickerBounds reads it; stepCounter takes it scaled.
                // `${stepReal}` is the raw number (`+2.5`), never grouped.
                let entryStep = jsNumber(v["entry"]?.objectValue?["step"])
                let stepReal = entryStep > 0 ? entryStep : 1
                // `toStored(stepReal, v.scale || 0) || 1`, held to `Int`'s
                // range (`step`).
                let stored = jsRound(stepReal * Scale.pow10[Scale.clamp(v["scale"])])
                let step = stored == 0 || stored.isNaN ? 1 : jsInt(saturating: stored)
                let figure = jsNumberString(stepReal)
                return OneTapAction(action: .step, label: "+\(figure)", accessibilityLabel: "Add \(figure) to \(name)",
                                    done: jsNumberOrZero(today) > 0, pressed: nil, step: step)
            }
            return OneTapAction(action: .sheet, label: "Log", accessibilityLabel: "Log \(name)",
                                done: today != nil, pressed: nil, step: nil)
        case .time?:
            let mine = running.map { JSText.utf8Equal($0.trackerUri, tracker.uri) } ?? false
            return mine
                ? OneTapAction(action: .stop, label: "Stop", accessibilityLabel: "Stop the clock on \(name)",
                               done: false, pressed: nil, step: nil)
                : OneTapAction(action: .start, label: "Start", accessibilityLabel: "Start the clock on \(name)",
                               done: false, pressed: nil, step: nil)
        case .list?, .dataset?:
            return OneTapAction(action: .sheet, label: "Log", accessibilityLabel: "Log \(name)",
                                done: false, pressed: nil, step: nil)
        default:
            // Games keep score on their page; projects tick steps on theirs.
            return OneTapAction(action: .open, label: "Open", accessibilityLabel: "Open \(name)",
                                done: false, pressed: nil, step: nil)
        }
    }

    // MARK: A sheet action's words (TrackerListRow.jsx)

    /// sheetWord: the word on a `sheet` action in the Trackers list: `Pick`
    /// for a choice list, `Note` for another list, `Rate` for a rating,
    /// else `Log`.
    public static func sheetWord(_ tracker: TrackerRef) -> String {
        let input = tracker.value["inputMethod"]?.stringValue
        func inputIs(_ word: String) -> Bool { input.map { JSText.utf8Equal($0, word) } ?? false }
        switch tracker.substrate {
        case .list?: return inputIs("choice") ? "Pick" : "Note"
        case .number? where inputIs("rating"): return "Rate"
        default: return "Log"
        }
    }

    /// The accessibility label of a `sheet` action in the Trackers list,
    /// which says what the word does: `Pick one for {name}`, `Add a note to
    /// {name}`, `Rate {name}`, `Log {name}`. The row names a tracker with
    /// no name `Untitled`, where `action(for:)`'s words say `this tracker`.
    public static func sheetAccessibilityLabel(_ tracker: TrackerRef) -> String {
        let name = jsTruthyText(tracker.value["name"]) ?? "Untitled"
        switch sheetWord(tracker) {
        case "Note": return "Add a note to \(name)"
        case "Pick": return "Pick one for \(name)"
        case let word: return "\(word) \(name)"
        }
    }
}
