// The shelf of a Books tracker, or a Films tracker's watchlist and diary
// (docs/ios/port/14-books-and-films.md §6; `src/screens/library/
// LibraryParts.jsx`), where another tracker's month and history go. The records
// are Bookhive's and Popfeed's own, read from your account; a row opens the
// sheet on its own.

import SwiftUI
import TrackerKit

struct LibraryPartsView: View {
    let tracker: TrackerRef
    var headingLevel = 2

    var body: some View {
        if let library = Library.libraryOf(tracker) {
            LibraryParts(library: library, tracker: tracker, headingLevel: headingLevel)
        }
    }
}

private struct LibraryParts: View {
    let library: LibraryID
    let tracker: TrackerRef
    let headingLevel: Int
    /// Try again was pressed, and its read hasn't answered: the card stays.
    @State private var isRetrying = false
    /// VoiceOver goes to the first section, which Try again has just brought.
    @State private var isArriving = false
    @Environment(TrackerStore.self) private var store
    @Environment(LibraryStore.self) private var libraries
    @Environment(SyncStatus.self) private var sync
    @Environment(\.storeClock) private var clock

    var body: some View {
        let entry = libraries.entry(library)
        VStack(alignment: .leading, spacing: Space.s6) {
            if entry.records != nil {
                MinuteClock { now in ready(entry, now) }
            } else {
                SectionBlock(title: LibraryWords.section(library), headingLevel: headingLevel) { unread(entry.status) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .task(id: "\(store.did ?? "")::\(library.rawValue)") { await libraries.load(library) }
        .onChange(of: sync.online) { _, online in
            if online, libraries.entry(library).status == .offline { Task { await libraries.load(library) } }
        }
    }

    // MARK: Not read yet

    @ViewBuilder private func unread(_ status: LibraryStatus) -> some View {
        if isRetrying || status == .error || status == .offline {
            let isOffline = status == .offline
            EmptyState(
                title: isOffline ? LibraryPartsWords.offline : LibraryPartsWords.didNotLoad(library),
                message: isOffline ? LibraryPartsWords.offlineLine(library) : LibraryPartsWords.notLoadedLine(library),
                icon: isOffline ? .offline : .alert, headingLevel: headingLevel + 1, live: true
            ) {
                if !isOffline {
                    Button(MissingRecord.tryAgain, action: retry)
                        .buttonStyle(.concept(.secondary, size: .sm, busy: isRetrying, busyLabel: "Loading again"))
                }
            }
        } else {
            LoadingRegion(label: LibraryPartsWords.loading(library)) {
                SkeletonRow()
                SkeletonRow()
                SkeletonRow()
            }
        }
    }

    private func retry() {
        isRetrying = true
        Task {
            let entry = await libraries.load(library, force: true)
            isRetrying = false
            switch entry?.status {
            case .ready: isArriving = true
            case .error:
                // The same card, whose words haven't changed: said again.
                AccessibilityNotification.Announcement(A11yText.emptyAnnouncement(
                    title: LibraryPartsWords.didNotLoad(library), message: LibraryPartsWords.notLoadedLine(library)
                )).post()
            default: break
            }
        }
    }

    // MARK: Read

    @ViewBuilder private func ready(_ entry: LibraryEntry, _ now: Date) -> some View {
        let cal = clock.cal
        VStack(alignment: .leading, spacing: Space.s6) {
            switch library {
            case .books:
                let shelf = Library.bookShelf(entry.records(Library.bookhiveBook) ?? [], now: now, cal: cal)
                if shelf.total == 0 {
                    nothing("Nothing on your shelf yet", "Add a book you’re reading, or one you want to read.", .book)
                } else {
                    ShelfView(shelf: shelf, trackerURI: tracker.uri, headingLevel: headingLevel, isArriving: $isArriving)
                }
            case .films:
                let watchlist = Library.filmWatchlist(
                    items: entry.records(Library.Popfeed.listItem) ?? [], lists: entry.records(Library.Popfeed.list) ?? [])
                let diary = Library.filmDiary(
                    logs: entry.records(Library.Popfeed.log) ?? [], reviews: entry.records(Library.Popfeed.review) ?? [],
                    now: now, cal: cal)
                if diary.total == 0, watchlist.isEmpty {
                    nothing("Nothing in your diary yet", "Log a film you’ve watched, or one you want to watch.", .film)
                } else {
                    DiaryView(
                        watchlist: watchlist, months: diary.months, trackerURI: tracker.uri, headingLevel: headingLevel,
                        isArriving: $isArriving)
                }
            }
            if entry.capped {
                Text(verbatim: LibraryPartsWords.capped()).type(.secondary, weight: .regular).foregroundStyle(Palette.dim)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 6)
            }
        }
        .trackerLabel(TrackerLabels.colorIdOf(tracker))
    }

    private func nothing(_ title: String, _ message: String, _ icon: ConceptIcon) -> some View {
        SectionBlock(title: LibraryWords.section(library), headingLevel: headingLevel) {
            EmptyState(title: title, message: message, icon: icon, headingLevel: headingLevel + 1)
        }
        .takesArrival($isArriving)
    }
}

extension LibraryWords {
    /// What the page calls it before there is anything on it.
    fileprivate static func section(_ library: LibraryID) -> String { library == .books ? "Your shelf" : "Your diary" }
}

// MARK: - The shelf

private struct ShelfView: View {
    let shelf: BookShelf
    let trackerURI: String
    let headingLevel: Int
    let isArriving: Binding<Bool>

    var body: some View {
        let parts = parts
        VStack(alignment: .leading, spacing: Space.s6) {
            ForEach(parts, id: \.title) { part in
                SectionBlock(title: part.title, headingLevel: headingLevel, meta: part.isCounted ? "\(part.rows.count)" : nil) {
                    FirstRows(label: part.title, rows: part.rows, id: \.uri) { BookShelfRow(row: $0, trackerURI: trackerURI) }
                }
                .takesArrival(part.title == parts.first?.title ? isArriving : nil)
            }
        }
    }

    private var parts: [(title: String, rows: [BookRow], isCounted: Bool)] {
        [
            (BookStatus.reading.heading, shelf.reading, false),
            (BookStatus.wantToRead.heading, shelf.wantToRead, true),
            (BookStatus.finished.heading, shelf.finished, true),
            (BookStatus.abandoned.heading, shelf.abandoned, true),
            ("On your shelf", shelf.other, true),
        ].filter { !$0.1.isEmpty }
    }
}

private struct BookShelfRow: View {
    let row: BookRow
    let trackerURI: String
    @Environment(AppRouter.self) private var router

    var body: some View {
        let lines = [row.authors, row.line].filter { !$0.isEmpty }
        ListRow(
            title: row.title, a11yValue: lines.joined(separator: ", "),
            target: .perform { router.overlays.openLibrarySheet(trackerURI, uri: row.uri) }, size: .lg
        ) {
            CoverView(record: row.uri, blob: row.cover, kind: .book)
        } subtitle: {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(lines.indices, id: \.self) { Text(verbatim: lines[$0]) }
                if let progress = row.progress {
                    ProgressBar(value: Double(progress.value), max: Double(progress.max), size: .sm)
                        .frame(maxWidth: 220)
                        .padding(.top, 6)
                }
            }
        }
    }
}

// MARK: - The watchlist and the diary

private struct DiaryView: View {
    let watchlist: [WatchlistRow]
    /// Newest first.
    let months: [FilmMonth]
    let trackerURI: String
    let headingLevel: Int
    let isArriving: Binding<Bool>
    @State private var shown = LibraryPartsWords.firstMonths
    /// The month a press on the button brought first, once it took the button's
    /// place.
    @AccessibilityFocusState private var month: String?

    var body: some View {
        let left = months.count - shown
        VStack(alignment: .leading, spacing: Space.s6) {
            if !watchlist.isEmpty {
                SectionBlock(title: "Want to watch", headingLevel: headingLevel, meta: "\(watchlist.count)") {
                    FirstRows(label: "Want to watch", rows: watchlist, id: \.uri) { WatchlistFilmRow(row: $0, trackerURI: trackerURI) }
                }
                .takesArrival(isArriving)
            }
            ForEach(months.prefix(shown), id: \.month) { item in
                SectionBlock(title: item.label, headingLevel: headingLevel, meta: "\(item.rows.count)") {
                    ConceptList(label: "Watched in \(item.label)") {
                        ForEach(item.rows, id: \.uri) { DiaryFilmRow(row: $0, trackerURI: trackerURI) }
                    }
                }
                .accessibilityFocused($month, equals: item.month)
                .takesArrival(watchlist.isEmpty && item.month == months.first?.month ? isArriving : nil)
            }
            if left > 0 {
                Button(LibraryPartsWords.moreMonths(left: left), action: showMore)
                    .buttonStyle(.concept(.secondary, size: .sm))
                    .padding(.leading, 2)
            }
        }
    }

    private func showMore() {
        let from = shown
        shown += LibraryPartsWords.moreMonthsStep
        // While the button stays, so does VoiceOver.
        guard shown >= months.count, months.indices.contains(from) else { return }
        Task { month = months[from].month }
    }
}

private struct DiaryFilmRow: View {
    let row: FilmDiaryRow
    let trackerURI: String
    @Environment(AppRouter.self) private var router

    var body: some View {
        let when = LibraryPartsWords.filmRowLine(row), stars = row.stars.map { A11yText.starText($0) } ?? ""
        ListRow(
            title: row.title, a11yValue: [when, row.line, stars].filter { !$0.isEmpty }.joined(separator: ", "),
            target: .perform { router.overlays.openLibrarySheet(trackerURI, uri: row.uri) }, size: .lg
        ) {
            CoverView(record: row.uri, blob: row.poster, url: row.posterUrl, kind: .film)
        } subtitle: {
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: when)
                if !row.line.isEmpty { Text(verbatim: row.line) }
            }
        } value: {
            if let stars = row.stars { StarRating(value: stars, size: .sm, readOnly: true) }
        }
    }
}

private struct WatchlistFilmRow: View {
    let row: WatchlistRow
    let trackerURI: String
    @Environment(AppRouter.self) private var router

    var body: some View {
        ListRow(
            title: row.title, subtitle: row.line.isEmpty ? nil : row.line,
            target: .perform { router.overlays.openLibrarySheet(trackerURI, film: row.film) }, size: .lg
        ) {
            CoverView(record: row.uri, blob: row.poster, url: row.posterUrl, kind: .film)
        }
    }
}

// MARK: - What the parts share

/// The first few rows of a long part, and Show all.
private struct FirstRows<Row, Content: View>: View {
    let label: String
    let rows: [Row]
    let id: KeyPath<Row, String>
    @ViewBuilder let row: (Row) -> Content
    @State private var showsAll = false
    @AccessibilityFocusState private var isAtNext: Bool

    var body: some View {
        let first = LibraryPartsWords.firstRows, isCut = !showsAll && rows.count > first
        VStack(alignment: .leading, spacing: Space.s2) {
            ConceptList(label: label) {
                ForEach(isCut ? Array(rows.prefix(first)) : rows, id: id) { item in
                    if rows.count > first, item[keyPath: id] == rows[first][keyPath: id] {
                        row(item).accessibilityFocused($isAtNext)
                    } else {
                        row(item)
                    }
                }
            }
            if isCut {
                Button(LibraryPartsWords.showAll(rows.count)) {
                    showsAll = true
                    // The button goes: on to the first row it brought.
                    Task { isAtNext = true }
                }
                .buttonStyle(.concept(.text, size: .sm))
                .padding(.leading, 2)
            }
        }
    }
}

extension View {
    /// Takes VoiceOver once, as `isArriving` turns true: what Try again brought,
    /// in the place its button was. `nil` never does.
    fileprivate func takesArrival(_ isArriving: Binding<Bool>?) -> some View { modifier(TakesArrival(isArriving: isArriving)) }
}

private struct TakesArrival: ViewModifier {
    let isArriving: Binding<Bool>?
    @AccessibilityFocusState private var isFocused: Bool

    func body(content: Content) -> some View {
        let isDue = isArriving?.wrappedValue == true
        // A task, so it is in the page by then.
        content.accessibilityFocused($isFocused).task(id: isDue) {
            guard isDue else { return }
            isArriving?.wrappedValue = false
            isFocused = true
        }
    }
}

#if DEBUG
#Preview("Books") {
    @Previewable @State var container = AppContainer.preview("library", route: "detail:Books")
    AppRootView(container: container)
}

#Preview("Films") {
    @Previewable @State var container = AppContainer.preview("library", route: "detail:Films")
    AppRootView(container: container)
}
#endif
