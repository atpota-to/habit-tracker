// Add a book, and edit one on the shelf (docs/ios/port/14-books-and-films.md
// §7; `src/screens/library/BookSheet.jsx`): find it in Bookhive's catalogue,
// say which shelf it is on, when, how far, and what you made of it.
// `BookSheetModel` holds the draft and writes it.

import SwiftUI
import TrackerKit

struct BookSheet: View {
    @State private var model: BookSheetModel
    private let color: TrackerLabel
    private let close: () -> Void
    @FocusState private var isSearching: Bool
    @AccessibilityFocusState private var isAtSave: Bool
    @Environment(AppRouter.self) private var router
    @Environment(\.services) private var services
    @Environment(\.storeClock) private var clock
    @Environment(\.openURL) private var openURL
    @Environment(\.dynamicTypeSize) private var textSize

    init(_ sheet: LibrarySheetViewModel, color: TrackerLabel, close: @escaping () -> Void) {
        _model = State(initialValue: BookSheetModel(sheet))
        self.color = color
        self.close = close
    }

    var body: some View {
        Group {
            switch model.face {
            case .search: search
            case .wait: LibraryWait(sheet: model.sheet, close: close)
            case .form: MinuteClock { now in form(now) }
            }
        }
        .librarySearch(model.sheet, model.face == .search ? model.query : "")
        .onChange(of: model.face, initial: true) { was, face in
            model.settle()
            // The sheet became another one: VoiceOver starts again at its
            // title. Back is on the field.
            if was != face, face != .search { AccessibilityNotification.ScreenChanged().post() }
        }
    }

    // MARK: The search

    private var search: some View {
        @Bindable var model = model
        let words = model.sheet.info.words, found = model.sheet.books
        return SheetScaffold(title: words.add, escapeCloses: false, onClose: close) {
            CatalogSearchView(
                label: words.find, prompt: words.findHint, query: $model.query, search: found,
                rows: found.results.map { hit in
                    CatalogRow(
                        id: hit.hiveId, title: hit.title, subtitle: model.line(hit),
                        cover: CoverView(url: hit.thumbnail ?? hit.cover, kind: .book)) { model.choose(hit) }
                },
                none: words.none, focus: $isSearching
            )
            .trackerLabel(color)
        } footer: {
            Button("Cancel", action: close).buttonStyle(.concept(.secondary)).keyboardShortcut(.cancelAction)
        }
    }

    // MARK: The form

    private func form(_ now: Date) -> some View {
        @Bindable var model = model
        let said = model.said(now: now), authors = model.authors
        return ScrollViewReader { scroll in
            SheetScaffold(
                title: model.title, description: authors.isEmpty ? nil : authors, leading: cover,
                closeDisabled: model.sheet.state.saving, onClose: close
            ) {
                VStack(alignment: .leading, spacing: Space.s5) {
                    fields(now)
                    if model.sheet.needsAccess { LibraryLine(model.sheet.state.accessLine) }
                    if !said.isEmpty { LibraryProblem(words: said) }
                    PrivacyNote(kind: .public) { Text(verbatim: model.sheet.info.words.kept) }
                }
                .trackerLabel(color)
            } footer: {
                foot(said) { scroll.scrollTo(LibraryProblem.id, anchor: .bottom) }
            }
        }
        .sheet(isPresented: $model.isConfirming) {
            ConfirmSheet(
                title: "Remove \(model.title) from your shelf?", message: "It goes from Bookhive too, with its stars and review.",
                keep: ConfirmAnswer("Keep it") { model.isConfirming = false },
                confirm: ConfirmAnswer("Remove") {
                    model.isConfirming = false
                    remove()
                })
        }
    }

    @ViewBuilder private var cover: some View {
        let url = model.book.flatMap { $0.thumbnail ?? $0.cover }
        if let record = model.record {
            CoverView(record: record.uri, blob: record.value["cover"], url: url, kind: .book)
        } else {
            CoverView(url: url, kind: .book)
        }
    }

    @ViewBuilder private func fields(_ now: Date) -> some View {
        @Bindable var model = model
        ChipRadioGroup(
            legend: "Shelf", options: BookStatus.allCases.map { ChipOption(value: Optional($0), title: $0.label) },
            selection: Binding { model.form.status } set: { if let status = $0 { model.shelve(status, now: now) } })
        switch model.form.status {
        case .reading:
            started(now)
            pair {
                pages("On page", $model.form.page)
                pages("Pages", $model.form.pages)
            }
        case .finished:
            pair {
                started(now)
                // One that says no day finishes today, which is what is saved.
                OptionalDateField(
                    label: "Finished", day: Binding { model.form.finished.isEmpty ? clock.cal.dayKey(now) : model.form.finished }
                        set: { model.form.finished = $0 },
                    start: now, range: .distantPast ... now, canClear: false)
            }
        case .abandoned: started(now)
        case .wantToRead, nil: EmptyView()
        }
        LibraryStars(stars: $model.form.stars)
        ConceptTextArea(
            label: "Review", note: "optional", text: $model.form.review, minLines: 3, maxLength: Library.bookReviewMax)
        Toggle(isOn: $model.form.owned) { CheckboxLabel("I own a copy") }.toggleStyle(.conceptCheckbox)
        if let page = services.flatMap({ model.page(on: $0.config.bookhiveURL) }) {
            Button("Open in Bookhive") { openURL(page) }
                .buttonStyle(.concept(.text, size: .sm))
                .accessibilityRemoveTraits(.isButton)
                .accessibilityAddTraits(.isLink)
                .padding(.leading, -Space.s2)
        }
    }

    private func started(_ now: Date) -> some View {
        @Bindable var model = model
        return OptionalDateField(
            label: "Started", note: "optional", day: $model.form.started, start: now, range: .distantPast ... now)
    }

    private func pages(_ label: String, _ text: Binding<String>) -> some View {
        ConceptField(label: label, note: "optional", text: text)
            .keyboardType(.numberPad)
            .onChange(of: text.wrappedValue) { _, typed in
                let digits = BookSheetModel.digits(typed)
                if digits != typed { text.wrappedValue = digits }
            }
    }

    /// Two side by side, each half of the row, or one over the other at the
    /// largest text.
    private func pair(@ViewBuilder _ fields: () -> some View) -> some View {
        let layout = textSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: Space.s5))
            : AnyLayout(HStackLayout(alignment: .top, spacing: Space.s3))
        return layout {
            Group(subviews: fields()) { fields in
                ForEach(fields) { $0.frame(maxWidth: .infinity, alignment: .leading) }
            }
        }
    }

    // MARK: The foot

    @ViewBuilder private func foot(_ said: String, showProblem: @escaping () -> Void) -> some View {
        let sheet = model.sheet, isSaving = sheet.state.saving
        if model.isEditing {
            Button("Remove") { model.isConfirming = true }
                .buttonStyle(.concept(.secondary))
                .disabled(isSaving || sheet.needsAccess)
        } else {
            Button("Back") {
                model.back()
                // Once the field is there to take it.
                Task { isSearching = true }
            }
            .buttonStyle(.concept(.secondary))
            .disabled(isSaving)
        }
        if sheet.needsAccess {
            LibraryAccessButton(sheet: sheet) { isAtSave = true }
        } else {
            Button(model.isEditing ? "Save" : "Add to your shelf") {
                Task { if await model.save() { close() } else { showProblem() } }
            }
            .buttonStyle(.concept(.primary, full: true, busy: isSaving, busyLabel: "Saving"))
            .accessibilityHint(Text(verbatim: said))
            .accessibilityFocused($isAtSave)
        }
    }

    private func remove() {
        Task {
            guard await model.remove() else { return }
            close()
            // The row that opened it went with the book.
            router.focus.focusTitle()
        }
    }
}
