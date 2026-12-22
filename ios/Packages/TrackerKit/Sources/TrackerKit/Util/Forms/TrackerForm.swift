// The tracker form (docs/ios/port/05-utils-trackers.md §2.3, §3.2;
// `src/utils/trackerForm.js`): New tracker's steps, which the routes read. The
// kinds, the draft's rules and the locks join them with the form models.

import Foundation

/// What New tracker makes: `KINDS` in order, then `AUTO_KIND` (From another
/// app) and the app's own From Apple Health (25 §3.2). It rides New tracker's
/// route (`?kind=auto`, `books`, `films`, `health`; 00 §3.14), so it is
/// `Codable` here.
public enum KindID: String, Sendable, Hashable, Codable, CaseIterable {
    case yesno, count, amount, rating, time, notes, form, workout, project, game, books, films, auto
    case health
}

/// `STEPS`: New tracker's steps, in order. The one-page form (`ONE_PAGE`,
/// `all`) is no step.
public enum FormStep: String, Sendable, CaseIterable { case kind, details, goal, who }

/// What one of Who can see it's three choices is called, and what it means for
/// a tracker. (A form column's choice is 08's `VisibilityChoice`; C-143.)
public struct TrackerVisibilityWords: Sendable, Hashable {
    public var title: String
    public var description: String

    public static let `public` = TrackerVisibilityWords(
        title: "Public",
        description: "On your profile and in the feed. Like a Bluesky post, anyone can read it.")
    public static let unlisted = TrackerVisibilityWords(
        title: "Off your profile",
        description: "Kept out of the feed and off your profile. Still public data, like an unlisted link.")
    /// The web's own words, its straight apostrophe too.
    public static let space = TrackerVisibilityWords(
        title: "A private space",
        description: "Only you, or a group you pick. It can't be moved out later.")
}

/// The words the form's controls share with other surfaces: the three
/// visibility choices, and a workout's Routes, which the copy confirmation
/// says too (25 §4.4).
public enum TrackerForm {
    /// `VISIBILITY`, by the draft's `public`, `unlisted` or `space`.
    public static let visibility: [String: TrackerVisibilityWords] = [
        "public": .public, "unlisted": .unlisted, "space": .space,
    ]

    /// `routeTrimWords(system)`: what a public route has cut off each end, in
    /// the reader's units: "500 m", or "0.3 mi". One place at most, rounded
    /// down, so the words never say more is cut than is.
    public static func routeTrimWords(system: UnitSystem) -> String {
        let unit: MeasureUnit = system == .imperial ? .mi : .m
        let real = Units.toDisplay(Double(WorkoutRoute.trimMetres), unit.rawValue) ?? 0
        let shown = (real * 10 + 1e-9).rounded(.down) / 10
        return "\(Units.formatNumberIn(shown, unit.rawValue, trim: true)) \(unit.rawValue)"
    }

    /// `routePublicWords(system)`: what Public means for a route, which the
    /// choice itself can't show.
    public static func routePublicWords(system: UnitSystem) -> String {
        "Routes are public for good once saved. The first and last \(routeTrimWords(system: system)) are cut off before saving."
    }

    /// `ROUTE_PRIVATE_WORDS`: what A private space means for a route (the card
    /// adds `SpaceCopy.notEncrypted`).
    public static let routePrivateWords = "Kept in your private space."

    /// `ROUTES_UNAVAILABLE_NOTE`: under Routes kept in a private space where
    /// spaces don't work.
    public static let routesUnavailableNote =
        "Private spaces aren’t available here, so no route is saved on this device."
}
