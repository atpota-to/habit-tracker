// Which board, and the sheets that name or delete one (docs/ios/port/
// 12-screens-trackers.md §5.2; `BoardControls.jsx`, `BoardSheets.jsx`). The
// Board screen has one of these, over its own board and yours alike, so a sheet
// can still close after the board under it changed.

import Observation
import TrackerKit

@MainActor @Observable final class BoardControlsViewModel {
    /// The sheet that is up, or closing.
    private(set) var sheet: BoardSheet?
    var isSheetUp = false
    /// A board was made or deleted, so focus goes to the picker once the sheet
    /// has gone.
    @ObservationIgnored private var endsAtPicker = false
    @ObservationIgnored private var store: TrackerStore?
    @ObservationIgnored private var router: AppRouter?
    @ObservationIgnored private var toasts: ToastCenter?

    func bind(store: TrackerStore, router: AppRouter, toasts: ToastCenter) {
        self.store = store
        self.router = router
        self.toasts = toasts
    }

    func open(_ sheet: BoardSheet) {
        dropUndo()
        endsAtPicker = false
        self.sheet = sheet
        isSheetUp = true
    }

    /// The board's figures, in the composer.
    func share(_ post: SharePayload) {
        dropUndo()
        router?.overlays.openCompose(post)
    }

    /// Make the board, or Save.
    func write(_ write: BoardNameState.Write) {
        switch write {
        case .create(let title):
            if let board = store?.createDashboard(["title": .string(title)]) {
                router?.trackersView.showBoard(board.rkey)
                endsAtPicker = true
            }
        case .rename(let board, let title): store?.updateDashboard(board, ["title": .set(.string(title))])
        }
        isSheetUp = false
    }

    func delete(_ board: DashboardRef) {
        store?.deleteDashboard(board)
        router?.trackersView.showBoard(nil)
        endsAtPicker = true
        isSheetUp = false
    }

    /// The sheet has gone: whether focus goes to the picker.
    func closed() -> Bool {
        defer { endsAtPicker = false }
        return endsAtPicker
    }

    private func dropUndo() {
        if let toasts { router?.boardUndo.drop(from: toasts) }
    }
}
