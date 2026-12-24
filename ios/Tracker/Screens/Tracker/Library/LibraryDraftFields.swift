// A new Books or Films tracker's own fields, after its name and colour
// (docs/ios/port/14-books-and-films.md §9.7; `src/screens/library/
// LibraryDraftFields.jsx`): whether what is already there counts, and that all
// of it is public.

import SwiftUI
import TrackerKit

struct LibraryDraftFields: View {
    let library: LibraryID
    /// The draft's `connectionBackfill`.
    @Binding var backfill: Bool

    var body: some View {
        let words = Library.info(library).words
        FormStack {
            Toggle(isOn: $backfill) { CheckboxLabel(words.importLabel, description: words.importNote) }.toggleStyle(.conceptCheckbox)
            PrivacyNote(kind: .public) { Text(verbatim: words.kept) }
        }
    }
}

#Preview("LibraryDraftFields") {
    @Previewable @State var books = true
    @Previewable @State var films = false
    VStack(spacing: Space.s8) {
        LibraryDraftFields(library: .books, backfill: $books)
        LibraryDraftFields(library: .films, backfill: $films)
    }
    .padding()
    .background(Palette.page)
}
