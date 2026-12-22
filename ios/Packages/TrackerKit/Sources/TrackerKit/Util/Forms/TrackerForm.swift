// The tracker form (docs/ios/port/05-utils-trackers.md §2.3, §3.2;
// `src/utils/trackerForm.js`): New tracker's steps, which the routes read. The
// kinds, the draft's rules and the locks join them with the form models.

import Foundation

/// `STEPS`: New tracker's steps, in order. The one-page form (`ONE_PAGE`,
/// `all`) is no step.
public enum FormStep: String, Sendable, CaseIterable { case kind, details, goal, who }

/// The words the form's controls share with other surfaces: so far a
/// workout's Routes, which the copy confirmation says too (25 §4.4).
public enum TrackerForm {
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
