// The words on someone else's tracker, signed in and out
// (docs/ios/port/12-screens-trackers.md §9.3, §9.4, §13.1;
// `src/screens/tracker/RemoteTracker.jsx`). Its metric tiles' own hold words
// are here too (§7.11; `MetricTiles.jsx`). The states that stand in for the
// page are `MissingRecord.someoneElses`, what holds Track this too is
// `TrackThisToo.waits`.

import Foundation

public enum RemoteTrackerWords {
    /// `Whose it is` in the head: signed out it names them, once their profile
    /// answers.
    public static func eyebrow(_ person: PersonRef, signedOut: Bool) -> String {
        guard signedOut else { return "Someone else's tracker" }
        let known = !JSText.trim(person.name ?? "").isEmpty || !(person.handle ?? "").isEmpty
        return known ? "\(Moderation.personWords(person))’s tracker" : "Tracker"
    }

    /// `What it tracks`: "An amount", "A timer", a workout's "Runs"; nil for a
    /// kind this app doesn't know.
    public static func whatItTracks(_ t: TrackerRef) -> String? {
        let what: String = switch t.substrate {
        case .number?: Analytics.truthyString(t.value["inputMethod"]).flatMap { GoalText.inputWords[$0] } ?? "an amount"
        case .time?: "a timer"
        case .list?: "notes"
        case .dataset?: Workout.sportOf(t)?.plural ?? "rows of fields"
        case .game?: "games and matches"
        case .project?: "steps"
        case nil: ""
        }
        return what.isEmpty ? nil : what.prefix(1).uppercased() + what.dropFirst()
    }

    /// The More menu's name.
    public static func more(_ name: String, _ person: PersonRef, canReport: Bool) -> String {
        "More: \(canReport ? "report \(name) or " : "")block \(Moderation.personWords(person))"
    }

    public static let report = "Report this tracker"
    public static let theirProfile = "See their profile"

    // MARK: A block either way

    public static func youBlocked(_ who: String) -> String { "You blocked \(who)" }
    public static let youBlockedLine = "You won’t see each other’s check-ins, likes or replies here."
    public static let unavailable = "This tracker isn’t available"
    public static let unavailableLine = "You and this account can’t see each other’s check-ins, likes or replies here."

    // MARK: In a space, and your own copy

    /// In a space, over `SpaceCopy.notEncrypted`.
    public static func membersOnly(_ kind: GroupKind) -> String { "Only the \(kind.word)’s members can ask for it." }

    public static let trackingIt = "Tracking it"
    public static func openYourCopy(_ name: String) -> String { "Tracking it. Open your copy of \(name)" }

    public static let trackThisToo = "Track this too"
    /// Over the button: what it makes, or why it holds.
    /// `kind`: which space it is in; nil for none.
    public static func copyNote(in kind: GroupKind? = nil, waits: TrackThisToo.Wait?, own: OwnRecordsState) -> String {
        if let waits, own != .wait { return waits.toast }
        return "Track this too makes your own copy\(kind.map { " in this \($0.word)" } ?? ""): the same setup, none of their entries."
    }

    public static let copying = "Copying"
    public static let loadingYours = "Loading your trackers"
    public static func made(_ name: String) -> String { "\(name) is in your trackers now." }

    // MARK: - Its tiles

    /// Their entries' read, as the tiles hold for it.
    public enum TilesHold: Sendable, Hashable { case loading, failed, partial, offline }

    /// `HOLD_WORDS`: the line drawn instead of the tiles; nil while they only
    /// wait. Try again is offered unless it is offline.
    public static func hold(_ hold: TilesHold) -> String? {
        switch hold {
        case .loading: nil
        case .failed, .partial: "These figures didn’t load."
        case .offline: "These figures load once you’re back online."
        }
    }
}
