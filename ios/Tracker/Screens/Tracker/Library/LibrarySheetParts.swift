// What the book and the film sheets draw alike (docs/ios/port/
// 14-books-and-films.md §9): a status line, the wait for a record not read yet,
// the stars, the line under the form, and the button that asks the account to
// let the app write.

import SwiftUI
import TrackerKit

/// A line that says where things are: "Loading your shelf…", "It’s on your
/// watchlist."
struct LibraryLine: View {
    private let words: String
    private let isSaid: Bool

    /// - Parameter isSaid: Whether VoiceOver says it as it comes, and again
    ///   when it changes.
    init(_ words: String, isSaid: Bool = true) {
        self.words = words
        self.isSaid = isSaid
    }

    var body: some View {
        Text(verbatim: words).type(.secondary, weight: .regular).foregroundStyle(Palette.dim)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.vertical, Space.s2)
            .padding(.horizontal, 6)
            .saysOnAppear(isSaid ? words : nil)
    }
}

/// An edit whose record isn't there: not read yet, or gone.
struct LibraryWait: View {
    let sheet: LibrarySheetViewModel
    let close: () -> Void
    @AccessibilityFocusState private var isAtLine: Bool

    var body: some View {
        let status = sheet.entry.status
        SheetScaffold(title: sheet.info.words.item, escapeCloses: false, onClose: close) {
            LibraryLine(LibrarySheetState.editWait(sheet.library, status: status)).accessibilityFocused($isAtLine)
        } footer: {
            if status == .error {
                Button(MissingRecord.tryAgain) {
                    // The button goes while it reads.
                    isAtLine = true
                    Task { await sheet.reload() }
                }
                .buttonStyle(.concept(.secondary))
            }
            Button("Close", action: close).buttonStyle(.concept(.secondary)).keyboardShortcut(.cancelAction)
        }
    }
}

/// "Your stars", and a way to take them away.
struct LibraryStars: View {
    @Binding var stars: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            FieldLabel("Your stars", note: "optional")
            FlowLayout(spacing: Space.s2, lineSpacing: Space.s2) {
                StarRating(value: stars, onChange: { stars = $0 }, label: "Your stars")
                if let given = stars, given != 0 {
                    Button("Clear") { stars = nil }
                        .buttonStyle(.concept(.text, size: .sm))
                        .accessibilityLabel(Text(verbatim: "Clear your stars, \(Library.starWords(given))"))
                }
            }
            // The first star stands under the label, not its target's edge.
            .padding(.leading, -6)
        }
    }
}

/// Why it can't be saved, or wasn't.
struct LibraryProblem: View {
    private static let id = "said"
    let words: String

    /// Brings it into view: it can come under the fold while the foot stays.
    static func show(in scroll: ScrollViewProxy, reduceMotion: Bool) {
        Task {
            // Once it is in the sheet.
            try? await Task.sleep(for: .milliseconds(50))
            withAnimation(Motion.step.unless(reduceMotion)) { scroll.scrollTo(id, anchor: .bottom) }
        }
    }

    var body: some View {
        Text(verbatim: words).type(.secondary, weight: .semibold).foregroundStyle(Palette.ink)
            .fixedSize(horizontal: false, vertical: true)
            .saysOnAppear(words)
            .id(Self.id)
    }
}

/// "Let [App name] save to Bookhive", where Save would be.
struct LibraryAccessButton: View {
    let sheet: LibrarySheetViewModel
    /// The account said yes, and Save is back.
    let granted: () -> Void

    var body: some View {
        Button(sheet.state.accessButton) {
            Task {
                await sheet.ask()
                if !sheet.needsAccess { granted() }
            }
        }
        .buttonStyle(.concept(.primary, full: true, busy: sheet.state.asking, busyLabel: LibrarySheetState.accessBusy))
        .disabled(!sheet.online)
    }
}

extension View {
    /// Keeps the sheet's search asking for `words`, blank while a form is up.
    func librarySearch(_ sheet: LibrarySheetViewModel, _ words: String) -> some View {
        modifier(LibrarySearch(sheet: sheet, asked: .init(words: words, online: sheet.online)))
    }
}

/// Hands the search what is in the field, and the connection, as they change.
private struct LibrarySearch: ViewModifier {
    struct Asked: Equatable {
        let words: String
        let online: Bool
    }

    let sheet: LibrarySheetViewModel
    let asked: Asked

    func body(content: Content) -> some View {
        content.onChange(of: asked, initial: true) { sheet.searchChanged(asked.words, online: asked.online) }
    }
}
