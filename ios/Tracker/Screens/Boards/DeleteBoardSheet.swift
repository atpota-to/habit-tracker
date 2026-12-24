// Delete the board (docs/ios/port/12-screens-trackers.md §5.2;
// `BoardSheets.jsx#DeleteBoardSheet`): asked first, with what goes with it.

import SwiftUI
import TrackerKit

struct DeleteBoardSheet: View {
    /// The board and its charts as they were when the sheet opened.
    let board: DashboardRef
    let charts: Int
    let controls: BoardControlsViewModel

    var body: some View {
        let words = Dashboard.deleteBoardWords(board, count: charts)
        ConfirmSheet(
            title: words.title, message: words.text, keep: ConfirmAnswer("Cancel") { controls.isSheetUp = false },
            confirm: ConfirmAnswer("Delete the board") { controls.delete(board) }, busyLabel: "Deleting")
    }
}
