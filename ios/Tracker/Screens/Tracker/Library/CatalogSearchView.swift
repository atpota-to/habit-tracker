// Finding a book or a film to add (docs/ios/port/14-books-and-films.md §9.3;
// `LibrarySheet.jsx`'s `CatalogSearch`): the field, and what the catalogue
// answers, each a row to choose.

import SwiftUI
import TrackerKit

/// One found, as its sheet draws it.
struct CatalogRow: Identifiable {
    /// The catalogue's own name for it.
    let id: String
    let title: String
    let subtitle: String
    let cover: CoverView
    let choose: () -> Void
}

struct CatalogSearchView<Hit: Sendable & Hashable>: View {
    let label: String
    let prompt: String
    @Binding var query: String
    let search: CatalogSearchState<Hit>
    let rows: [CatalogRow]
    /// "No books match."
    let none: String
    let focus: FocusState<Bool>.Binding
    @Environment(\.hardwareKeyboard) private var hasKeyboard

    var body: some View {
        let words = search.statusWords(none: none), isCount = search.status == .done && !rows.isEmpty
        VStack(alignment: .leading, spacing: Space.s5) {
            ConceptSearchField(label: label, text: $query, prompt: prompt, hint: words, focus: focus) { query = "" }
                .autocorrectionDisabled()
            VStack(alignment: .leading, spacing: 0) {
                if !words.isEmpty, !isCount { LibraryLine(words, isSaid: false) }
                if search.status == .searching, rows.isEmpty {
                    LoadingRegion(label: "Searching") {
                        SkeletonRow()
                        SkeletonRow()
                        SkeletonRow()
                    }
                } else if !rows.isEmpty {
                    ConceptList(label: label) {
                        ForEach(rows) { row in
                            ListRow(title: row.title, subtitle: row.subtitle, target: .perform(row.choose), size: .lg) { row.cover }
                        }
                    }
                }
            }
        }
        // "3 found." is only said.
        .saysOnAppear(words.isEmpty ? nil : words)
        // With no keyboard to type on, the page is read before the field is
        // pressed.
        .onAppear { if hasKeyboard { focus.wrappedValue = true } }
    }
}
