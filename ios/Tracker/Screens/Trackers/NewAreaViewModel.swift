// New area's writes (docs/ios/port/12-screens-trackers.md §3.2; `NewArea.jsx`):
// `NewAreaDraft` decides, this runs what it decided. It goes through the outbox,
// so an area can be made offline.

import SwiftUI
import TrackerKit

@MainActor @Observable final class NewAreaViewModel {
    /// Where focus goes, counted, so a second press on a nameless area moves it
    /// again.
    struct Focus: Equatable {
        var on: NewAreaDraft.Focus
        var turn: Int
    }

    var draft = NewAreaDraft()
    private(set) var focus: Focus?
    @ObservationIgnored private var store: TrackerStore?
    @ObservationIgnored private var onMade: (FolderRef) -> Void = { _ in }

    func bind(store: TrackerStore, onMade: @escaping (FolderRef) -> Void) {
        self.store = store
        self.onMade = onMade
    }

    /// The name's example shows only while there is no area yet.
    var hasAreas: Bool { !Areas.areaFolders(store?.folders ?? []).isEmpty }

    /// Next, or Make the area.
    func press() {
        guard let store else { return }
        switch draft.press(trackers: store.trackers, starts: store.defaultVisibility, room: store.room) {
        case .busy: break
        case .moved(let next): send(next)
        case .stopped(let missing): send(missing)
        case .make(let plan): make(plan, in: store)
        }
    }

    func back() {
        if let next = draft.back() { send(next) }
    }

    private func send(_ next: NewAreaDraft.Focus) { focus = Focus(on: next, turn: (focus?.turn ?? 0) + 1) }

    private func make(_ plan: NewAreaDraft.Plan, in store: TrackerStore) {
        let folder: FolderRef? = switch plan {
        case .seed(let name, let rows): store.seedArea(name: name, draft: rows).folder
        case .create(let name): store.createArea(name: name)
        }
        draft.finished()
        // None made: no account to make it in, or it was turned away and said so.
        if let folder { onMade(folder) }
    }
}
