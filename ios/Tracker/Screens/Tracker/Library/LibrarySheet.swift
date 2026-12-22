// A Books or Films tracker's sheet (docs/ios/port/14-books-and-films.md §9;
// `src/screens/library/LibrarySheet.jsx`): the search, the form and the wait
// are one sheet, and so is the word that the tracker can't have it any more.

import SwiftUI
import TrackerKit

struct LibrarySheet: View {
    let trackerURI: String
    /// The book or the film log to edit.
    let uri: String?
    /// A watchlist row's work.
    let film: FilmWork?
    let close: () -> Void
    @Environment(TrackerStore.self) private var store

    var body: some View {
        // Read here, so a tracker archived or deleted meanwhile says so.
        let tracker = store.tracker(byUri: trackerURI)
        switch LibrarySheetState.route(tracker: tracker) {
        case .gone(let title, let line): gone(title, line)
        case .book: LibrarySheetFace(library: .books, uri: uri, film: nil, color: TrackerLabels.colorIdOf(tracker), close: close)
        case .film: LibrarySheetFace(library: .films, uri: uri, film: film, color: TrackerLabels.colorIdOf(tracker), close: close)
        }
    }

    private func gone(_ title: String, _ line: String) -> some View {
        SheetScaffold(title: title, escapeCloses: false, onClose: close) {
            LibraryLine(line, isSaid: false)
        } footer: {
            Button("Close", action: close).buttonStyle(.concept(.secondary)).keyboardShortcut(.cancelAction)
        }
    }
}

private struct LibrarySheetFace: View {
    let library: LibraryID
    let uri: String?
    let film: FilmWork?
    let color: TrackerLabel
    let close: () -> Void
    @State private var model: LibrarySheetViewModel?
    @Environment(TrackerStore.self) private var store
    @Environment(LibraryStore.self) private var libraries
    @Environment(AuthSession.self) private var auth
    @Environment(SyncStatus.self) private var sync
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.services) private var services
    @Environment(\.storeClock) private var clock

    var body: some View {
        ZStack {
            if let model {
                Group {
                    switch library {
                    case .books: BookSheet(model, color: color, close: close)
                    case .films: FilmSheet(model, color: color, close: close)
                    }
                }
                .task { await model.open() }
                .onChange(of: sync.online) { _, online in if online { Task { await model.reconnected() } } }
            }
        }
        .onAppear {
            guard model == nil, let services else { return }
            model = LibrarySheetViewModel(
                library, uri: uri, film: film, store: store, libraries: libraries, auth: auth, sync: sync,
                transport: services.transport, catalog: services.catalog, toasts: toasts, ids: services.ids, clock: clock)
        }
    }
}
