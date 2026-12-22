// The reads "From another app" makes while it is set up (docs/ios/port/
// 12-screens-trackers.md §10.9; the web's `useConnectionForm.js`). TrackerKit's
// `ConnectionFormState` says which to make and which answer is still wanted;
// this makes them.

import SwiftUI
import TrackerKit

@Observable final class ConnectionFormViewModel {
    private(set) var state = ConnectionFormState()
    @ObservationIgnored private let store: TrackerStore
    @ObservationIgnored private let clock: any StoreClock
    @ObservationIgnored private var previewing: Task<Void, Never>?

    init(store: TrackerStore, clock: any StoreClock) {
        self.store = store
        self.clock = clock
    }

    /// The form as it stands; a preview waits for it to rest.
    func show(_ connection: ConnectionDraft?, scale: Int, connectedAt: String?, online: Bool) {
        make(state.show(connection, scale: scale, connectedAt: connectedAt, online: online))
    }

    /// The form left the screen: nothing more is read for it.
    func stop() {
        previewing?.cancel()
        previewing = nil
    }

    /// It is back, from another tab: a preview left half read is read again.
    func resume() {
        if previewing == nil, state.preview.status == .loading { retryPreview() }
    }

    func retryRepo() { make(state.retryRepo()) }
    func suggest() { make(state.suggest()) }
    func retryPreview() { make(state.retryPreview()) }

    private func make(_ reads: [ConnectionFormState.Read]) {
        for read in reads {
            switch read {
            case .repo(let id):
                Task { state.repoAnswered(id, await store.fetchRepoCollections()) }
            case .sample(let collection):
                Task { state.sampleAnswered(collection, await store.fetchSampleFields(collection)) }
            case .preview(let wanted):
                previewing?.cancel()
                previewing = Task {
                    try? await Task.sleep(for: ConnectionFormState.previewDelay)
                    guard !Task.isCancelled, state.isWanted(wanted) else { return }
                    let found = await store.previewConnection(wanted.connection, scale: wanted.scale)
                    guard !Task.isCancelled else { return }
                    state.previewAnswered(wanted, found, now: clock.now(), cal: clock.cal)
                }
            }
        }
    }
}
