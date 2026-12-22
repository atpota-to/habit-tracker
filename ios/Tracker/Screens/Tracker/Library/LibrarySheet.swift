// A Books or Films tracker's sheet (docs/ios/port/14-books-and-films.md §9). Not built yet: this stands
// in its place in the frame until its builder replaces the file.

import SwiftUI
import TrackerKit

struct LibrarySheet: View {
    let trackerURI: String
    /// The book or the film log to edit.
    let uri: String?
    /// A watchlist row's work.
    let film: FilmWork?
    let close: () -> Void

    var body: some View {
        SheetPlaceholder(title: "Library", detail: trackerURI, close: close)
    }
}
