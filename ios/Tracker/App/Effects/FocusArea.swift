// The area a Focus has Home show (docs/ios/port/21-appintents-siri.md §12).
// It is set in the system's Settings, and is the device's: with an account it
// isn't an area of, Home shows everything.

import Observation
import TrackerIntents
import TrackerKit

@MainActor @Observable final class FocusArea {
    private(set) var folderURI: String?
    @ObservationIgnored private let read: () -> FocusMirror?
    @ObservationIgnored private var watch: DarwinObservation?

    init(read: @escaping () -> FocusMirror? = { FocusMirror.read() }) { self.read = read }

    /// Reads it, and again whenever a Focus begins or ends.
    func follow() {
        refresh()
        guard watch == nil else { return }
        watch = FocusMirror.observe { [weak self] in Task { @MainActor in self?.refresh() } }
        // One may have changed while nothing of the app ran.
        Task {
            await TrackerFocusFilter.refresh()
            refresh()
        }
    }

    func refresh() {
        let next = read()?.folderURI
        if next != folderURI { folderURI = next }
    }

    /// The trackers Home shows; nil for every one.
    func trackers(of store: TrackerStore) -> Set<String>? { store.trackers(inFocusArea: folderURI) }
}
