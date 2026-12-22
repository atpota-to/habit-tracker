// The shelf of a Books tracker, or a Films tracker's watchlist and diary
// (docs/ios/port/14-books-and-films.md §6; `src/screens/library/
// LibraryParts.jsx`). Not built yet: the tracker's page places it where another
// tracker's month and history go, and its builder fills this file.

import SwiftUI
import TrackerKit

struct LibraryPartsView: View {
    let tracker: TrackerRef
    var headingLevel = 2

    var body: some View { EmptyView() }
}
