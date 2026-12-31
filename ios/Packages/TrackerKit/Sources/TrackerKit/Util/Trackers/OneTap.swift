// The one-tap action a tracker offers in a list row
// (docs/ios/port/05-utils-trackers.md §2.17; `src/utils/oneTap.js`; vectors
// §5.17): what the button says and what pressing it does. Check-ins are
// optional (D-15), so every tracker is logged from its row in one tap or one
// sheet.
//
// `now` and `cal` are for today's entry (C-31): the JS reads the clock.

import Foundation

public enum OneTapKind: String, Sendable, CaseIterable {
    case toggle, step, sheet, start, stop, open
    /// Books and Films, through their own sheet (D-31).
    case library
}

public struct OneTapAction: Sendable, Hashable {
    /// `action`.
    public var kind: OneTapKind
    /// The visible word: "Done", "+1", "Log", "Start", "Stop", "Open", "Add".
    public var label: String
    /// The whole name for VoiceOver. A toggle's never changes: `pressed`
    /// says whether it is done.
    public var ariaLabel: String
    /// Logged today.
    public var done: Bool
    /// A toggle's state; nil for anything else.
    public var pressed: Bool?
    /// A counter's step, as stored.
    public var step: Int?

    public init(kind: OneTapKind, label: String, ariaLabel: String, done: Bool = false, pressed: Bool? = nil, step: Int? = nil) {
        self.kind = kind
        self.label = label
        self.ariaLabel = ariaLabel
        self.done = done
        self.pressed = pressed
        self.step = step
    }
}

public enum OneTap {
    /// `oneTapFor(tracker, entries, running)`. nil for a tracker that takes
    /// no action from a row: archived, past the free limit, or filled in by
    /// another app or by Apple Health (C-8). `device` is the tracker's entry in this device's
    /// Health links, nil for none; it has no default, since leaving it out
    /// would offer a tap on a tracker that fills itself in.
    public static func action(for t: TrackerRef?, entries: [EntryRef], running: RunningClock?, device: HealthDeviceEntry?,
                              now: Date, cal: JSCalendar, locale: Locale) -> OneTapAction? {
        guard let t, !t.uri.isEmpty else { return nil }
        // Past the free limit a clock already running can still be stopped (D-43).
        let isRunning = t.substrate == .time && running?.trackerUri == t.uri
        guard !t.isReadOnly || (isRunning && !t.tracker.isArchived) else { return nil }
        let name = t.tracker.name.isEmpty ? "this tracker" : t.tracker.name
        // Books and Films are kept in their app and added from the row.
        switch t.substrate == .number ? Library.libraryOf(t) : nil {
        case .books?: return OneTapAction(kind: .library, label: "Add", ariaLabel: "Add a book to \(name)")
        case .films?: return OneTapAction(kind: .library, label: "Log", ariaLabel: "Log a film in \(name)")
        case nil: break
        }
        guard TrackerPage.filledBy(t, device: device) == nil else { return nil }
        switch t.substrate {
        case .number:
            return number(t, name, entries, now, cal, locale)
        case .time:
            return isRunning
                ? OneTapAction(kind: .stop, label: "Stop", ariaLabel: "Stop the clock on \(name)")
                : OneTapAction(kind: .start, label: "Start", ariaLabel: "Start the clock on \(name)")
        case .list, .dataset:
            return OneTapAction(kind: .sheet, label: "Log", ariaLabel: "Log \(name)")
        default:
            // Games keep score on their page; projects tick steps on theirs.
            return OneTapAction(kind: .open, label: "Open", ariaLabel: "Open \(name)")
        }
    }

    /// `TrackerListRow.jsx#sheetWord`: what a `.sheet` action's button says in a
    /// list, and its whole name for VoiceOver ("Rate", "Rate Mood"). `action`'s
    /// own label is always "Log".
    public static func sheetWord(for t: TrackerRef) -> (text: String, ariaLabel: String) {
        let name = t.nameWord(or: "Untitled")
        switch (t.substrate, t.tracker.inputMethod) {
        case (.list, .choice?): return ("Pick", "Pick one for \(name)")
        case (.list, _): return ("Note", "Add a note to \(name)")
        case (.number, .rating?): return ("Rate", "Rate \(name)")
        default: return ("Log", "Log \(name)")
        }
    }

    private static func number(_ t: TrackerRef, _ name: String, _ entries: [EntryRef], _ now: Date, _ cal: JSCalendar,
                               _ locale: Locale) -> OneTapAction {
        let logged = Metrics(cal: cal).todayValueScaled(entries.map(\.dayValue), now: now)
        let today = (logged ?? nil) ?? 0
        switch t.tracker.inputMethod {
        case .toggle?:
            return OneTapAction(kind: .toggle, label: "Done", ariaLabel: "\(name) done today", done: today >= 1, pressed: today >= 1)
        case .counter?:
            // A counter's step is a real figure; `stepCounter` takes the
            // scaled one.
            let typed = jsNumber(t.value["entry"]?.objectValue?["step"])
            let step = typed > 0 ? typed : 1
            let scaled = toStored(step, scale: t.tracker.effectiveScale) ?? 0
            let text = JSFormat.formatNum(step, locale: locale)
            return OneTapAction(kind: .step, label: "+\(text)", ariaLabel: "Add \(text) to \(name)", done: today > 0,
                                step: scaled == 0 ? 1 : scaled)
        default:
            return OneTapAction(kind: .sheet, label: "Log", ariaLabel: "Log \(name)", done: (logged ?? nil) != nil)
        }
    }
}
