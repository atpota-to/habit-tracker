// "Track this too": your own copy of someone's public tracker
// (docs/ios/port/13-screens-social-you.md §2.12; `src/screens/friends/
// trackToo.js`): a Discover tile, a profile's. The copy takes the setup and
// none of their entries, starts with your default visibility, and names where
// it came from (`source`), which is how the screens know you already have it.
// A health tracker, or a workout with heart rate, asks who can see your copy
// first (D-35).
//
//     @Environment(\.trackThisToo) private var trackThisToo
//     …
//     trackThisToo?.copy(row)

import SwiftUI
import TrackerKit

extension EnvironmentValues {
    /// Nil only outside the app: a preview, the gallery.
    @Entry var trackThisToo: TrackThisTooAction?
}

@MainActor struct TrackThisTooAction {
    let store: TrackerStore
    let toasts: ToastCenter
    let overlays: OverlayCenter
    /// Opens the copy, from the toast.
    let open: @MainActor @Sendable (String) -> Void

    /// Makes the copy and says so. Until your trackers are read whole, having
    /// no copy proves nothing, so it holds and says why instead of making a
    /// second one.
    /// - Returns: the copy; nil when there is none, or not yet: a health one's
    ///   is made once the sheet is answered.
    @discardableResult
    func copy(_ row: DiscoveryRow) -> RepoRecord? { copy(row, nil) }

    @discardableResult
    private func copy(_ row: DiscoveryRow, _ answer: WhoCanSeeAsk.Answer?) -> RepoRecord? {
        guard !row.uri.isEmpty, let record = row.record, let substrate = row.kind.flatMap(Substrate.init(rawValue:)) else { return nil }
        if let wait = TrackThisToo.waits(store.ownRecords) {
            toasts.push(wait.toast)
            return nil
        }
        // No room for another past the free limit (D-43), and the store says so.
        guard store.refuseFull() == nil else { return nil }
        let theirs = TrackerPage.foreignCopy(record), starts = store.defaultVisibility
        if answer == nil {
            let name = theirs["name"]?.stringValue ?? row.name ?? ""
            if let ask = WhoCanSeeAsk(theirs, name: name, starts: starts, action: RemoteTrackerWords.trackThisToo) {
                overlays.askWhoCanSee(ask) { self.copy(row, $0) }
                return nil
            }
        }
        let visibility = answer?.visibility ?? starts
        var source = TrackerSource(raw: [:])
        source.uri = row.uri
        source.did = row.did
        source.handle = row.handle
        guard let copy = store.copyTracker(substrate, record: theirs, source: source, visibility: visibility, heart: answer?.heart) else {
            toasts.push(TrackThisToo.failed, .error, ttl: TrackThisToo.failedTTL)
            return nil
        }
        Haptics.fire(.success)
        toasts.push(TrackThisToo.made(TrackerValue(raw: record), name: row.name ?? "", visibility: visibility), .success,
                    ttl: TrackThisToo.madeTTL, action: ToastAction(label: TrackThisToo.open) { open(copy.uri) })
        return copy
    }
}
