// What the Focus that is on asks of the app (docs/ios/port/21-appintents-siri.md
// §12; 00-conventions.md §3.9): the App Group's `focus-filter`, which the app
// and the Today widget read. A setting of the device, not of an account.

#if canImport(AppIntents)
import Foundation
import TrackerKit
import WidgetKit

public struct FocusMirror: Sendable, Hashable, Codable {
    /// The area to show; nil for every tracker.
    public var folderURI: String?
    public var quietSocial: Bool

    public init(folderURI: String?, quietSocial: Bool) {
        self.folderURI = folderURI
        self.quietSocial = quietSocial
    }

    static let key = "focus-filter"
    static let signal = DarwinSignal(name: "to.atpota.tracker.focus-filter")

    private static var defaults: UserDefaults? { UserDefaults(suiteName: SharedContainer.groupID) }

    /// nil with no Focus on that filters the app.
    public static func read() -> FocusMirror? {
        defaults?.data(forKey: key).flatMap { try? JSONDecoder().decode(FocusMirror.self, from: $0) }
    }

    /// Writes it, tells the app where it is open, and has the Today widget draw
    /// again; nil when no Focus filters the app any more.
    public static func write(_ next: FocusMirror?) {
        guard next != read() else { return }
        if let next, let data = try? JSONEncoder().encode(next) {
            defaults?.set(data, forKey: key)
        } else {
            defaults?.removeObject(forKey: key)
        }
        signal.post()
        WidgetCenter.shared.reloadTimelines(ofKind: WidgetKinds.today)
    }

    /// - Returns: what to keep for as long as `handler` should be called.
    public static func observe(_ handler: @escaping @Sendable () -> Void) -> DarwinObservation { signal.observe(handler) }
}
#endif
