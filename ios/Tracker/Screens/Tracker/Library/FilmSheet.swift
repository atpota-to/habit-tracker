// Log a film, and edit one in the diary (docs/ios/port/
// 14-books-and-films.md §8; `src/screens/library/FilmSheet.jsx`): find it, say
// when you watched it and what you made of it, or keep it for later.
// `FilmSheetModel` holds the draft and writes it.

import SwiftUI
import TrackerKit

struct FilmSheet: View {
    let model: FilmSheetModel
    let color: TrackerLabel
    let close: () -> Void
    @FocusState private var isSearching: Bool
    @AccessibilityFocusState private var isAtSave: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppRouter.self) private var router
    @Environment(\.storeClock) private var clock

    private static let dayWatched = "The day you watched it"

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
            if was != face, face != .search { AccessibilityNotification.ScreenChanged().post() }
        }
    }

    // MARK: The search

    private var search: some View {
        @Bindable var model = model
        let words = model.sheet.info.words, found = model.sheet.films
        return SheetScaffold(title: words.add, escapeCloses: false, onClose: close) {
            CatalogSearchView(
                label: words.find, prompt: words.findHint, query: $model.query, search: found,
                rows: found.results.map { hit in
                    CatalogRow(id: hit.tmdbId, title: hit.title, subtitle: model.line(hit), cover: CoverView(kind: .film)) {
                        model.choose(hit)
                    }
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
        let said = model.said(now: now), line = Library.catalogFilmLine(model.work), title = model.work?.title ?? ""
        return ScrollViewReader { scroll in
            SheetScaffold(
                title: title, description: line.isEmpty ? nil : line, leading: cover, closeDisabled: model.sheet.state.saving,
                onClose: close
            ) {
                VStack(alignment: .leading, spacing: Space.s5) {
                    fields(now)
                    if model.sheet.needsAccess { LibraryLine(model.sheet.state.accessLine) }
                    if !said.isEmpty { LibraryProblem(words: said) }
                    PrivacyNote(kind: .public) { Text(verbatim: model.sheet.info.words.kept) }
                }
                .trackerLabel(color)
            } footer: {
                foot(said) { LibraryProblem.show(in: scroll, reduceMotion: reduceMotion) }
            }
        }
        .background {
            // Behind it, as the book's is.
            Color.clear.sheet(isPresented: $model.isConfirming) {
                ConfirmSheet(
                    title: "Delete \(title) from your diary?", message: "It goes from Popfeed too, with its stars and review.",
                    keep: ConfirmAnswer("Keep it") { model.isConfirming = false },
                    confirm: ConfirmAnswer("Delete") {
                        model.isConfirming = false
                        delete()
                    })
            }
        }
    }

    @ViewBuilder private var cover: some View {
        if let log = model.log {
            CoverView(record: log.uri, blob: log.value["poster"], kind: .film)
        } else {
            CoverView(kind: .film)
        }
    }

    @ViewBuilder private func fields(_ now: Date) -> some View {
        @Bindable var model = model
        if !model.isEditing {
            ChipRadioGroup(
                legend: "Watched or want to watch", hideLegend: true,
                options: [ChipOption(value: Optional(FilmStatus.watched), title: "Watched"),
                          ChipOption(value: Optional(FilmStatus.watchlist), title: "Want to watch")],
                selection: $model.form.status)
        }
        if model.isQueuedOnly { LibraryLine("It’s on your watchlist.") }
        if model.form.status == .watched {
            DayPicker(
                day: Binding { model.day(now: now) } set: { model.pick($0, now: now) }, date: $model.date, range: ...now,
                legend: Self.dayWatched,
                labels: (today: DesignStrings.today, yesterday: DesignStrings.yesterday, pick: DesignStrings.pickADay,
                         field: Self.dayWatched)
            )
            .environment(\.calendar, clock.cal.gregorian)
            .environment(\.timeZone, clock.cal.timeZone)
            LibraryStars(stars: $model.form.stars)
            ConceptTextArea(
                label: "Review", note: "optional", text: $model.form.review, minLines: 3, maxLength: Library.filmReviewMax)
            VStack(alignment: .leading, spacing: Space.s1) {
                if model.isReviewed { Toggle(isOn: $model.form.spoilers) { CheckboxLabel("It has spoilers") } }
                Toggle(isOn: $model.form.revisit) { CheckboxLabel("I’d seen it before") }
                if model.isOnWatchlist { Toggle(isOn: $model.form.unwatchlist) { CheckboxLabel("Take it off your watchlist") } }
            }
            .toggleStyle(.conceptCheckbox)
        }
    }

    // MARK: The foot

    @ViewBuilder private func foot(_ said: String, showProblem: @escaping () -> Void) -> some View {
        let sheet = model.sheet, isSaving = sheet.state.saving
        if model.isEditing {
            Button("Delete") { model.isConfirming = true }
                .buttonStyle(.concept(.secondary))
                .disabled(isSaving || sheet.needsAccess)
        } else if model.canGoBack {
            Button("Back") {
                model.back()
                Task { isSearching = true }
            }
            .buttonStyle(.concept(.secondary))
            .disabled(isSaving)
        }
        if sheet.needsAccess {
            LibraryAccessButton(sheet: sheet) { isAtSave = true }
        } else if model.isQueuedOnly {
            Button("Take it off your watchlist") {
                Task {
                    guard await model.takeOffWatchlist() else { return showProblem() }
                    // Found by searching, the button that opened the sheet is still there.
                    if model.canGoBack { close() } else { leave() }
                }
            }
            .buttonStyle(.concept(.primary, full: true, busy: isSaving, busyLabel: "Saving"))
            .disabled(!model.blocked.isEmpty)
            .accessibilityFocused($isAtSave)
        } else {
            Button(model.saveLabel) {
                let takesRow = model.takesRow
                Task {
                    guard await model.save() else { return showProblem() }
                    if takesRow { leave() } else { close() }
                }
            }
            .buttonStyle(.concept(.primary, full: true, busy: isSaving, busyLabel: "Saving"))
            .accessibilityHint(Text(verbatim: said))
            .accessibilityFocused($isAtSave)
        }
    }

    private func delete() {
        Task { if await model.delete() { leave() } }
    }

    /// Closes it, on to the page's title: the row that opened it is gone.
    private func leave() {
        close()
        router.focus.focusTitle()
    }
}
