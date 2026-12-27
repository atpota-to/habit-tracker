// The app's part in a Focus (docs/ios/port/21-appintents-siri.md §12), set up in
// Settings under Focus and run by the system at every change of one.

#if canImport(AppIntents)
import AppIntents
import Foundation

public struct TrackerFocusFilter: SetFocusFilterIntent {
    public static let title: LocalizedStringResource = "Set Area and Notifications"
    public static let description = IntentDescription("Shows one area on Home and quiets social notifications.")

    @Parameter(title: "Area")
    public var folder: FolderEntity?

    @Parameter(title: "Quiet social notifications", default: true)
    public var quietSocial: Bool

    public init() {}

    public var displayRepresentation: DisplayRepresentation {
        DisplayRepresentation(title: "\(folder?.name ?? "All trackers")", subtitle: quietSocial ? "Social quiet" : nil, image: nil)
    }

    /// Against each notification's `filterCriteria`.
    public var appContext: FocusFilterAppContext {
        let allowed = quietSocial ? [NotificationKind.checkin, .timer] : [.checkin, .timer, .social]
        return FocusFilterAppContext(notificationFilterPredicate: NSPredicate(format: "SELF IN %@", allowed.map(\.rawValue)))
    }

    public func perform() async throws -> some IntentResult {
        if await Self.isOff() {
            FocusMirror.write(nil)
        } else {
            FocusMirror.write(FocusMirror(folderURI: folder?.id, quietSocial: quietSocial))
        }
        return .result()
    }

    /// For the app to call at launch: a Focus may have changed while nothing
    /// ran.
    public static func refresh() async {
        if let on = try? await current {
            FocusMirror.write(FocusMirror(folderURI: on.folder?.id, quietSocial: on.quietSocial))
        } else if await isOff() {
            FocusMirror.write(nil)
        }
    }

    /// The system also runs the filter, with nothing but its defaults, when the
    /// Focus it was for ends.
    private static func isOff() async -> Bool {
        do {
            _ = try await current
            return false
        } catch SetFocusFilterIntentError.notFound {
            return true
        } catch {
            return false
        }
    }
}

/// What a notification is about, as its `filterCriteria`.
public enum NotificationKind: String, Sendable {
    case checkin, timer, social
}
#endif
