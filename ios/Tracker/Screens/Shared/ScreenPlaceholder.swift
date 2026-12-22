// Where a screen that isn't built yet would be (docs/ios/README.md A4.3): its
// place in the frame, its title and its way out all work, and it says so. The
// screen's builder replaces the file that draws one of these; the last to go
// takes this file with it.

import SwiftUI
import TrackerKit

/// A page's.
struct ScreenPlaceholder: View {
    let title: String
    var isRoot = false
    /// What the page was opened with.
    var detail: String?

    var body: some View {
        ScreenScaffold(title, isRoot: isRoot) { PlaceholderWords(detail: detail) }
    }
}

/// A flow's: the bar and its way out.
struct FlowPlaceholder: View {
    let title: String
    var surface = FocusSurface.light
    var exit = "Cancel"
    var detail: String?
    @Environment(AppRouter.self) private var router

    var body: some View {
        FocusScreen(title, surface: surface, exit: FocusExit(exit) { router.goBack() }, title: title) {
            FocusColumn {
                Text(verbatim: title).type(.title).accessibilityAddTraits(.isHeader).accessibilityHeading(.h1)
                PlaceholderWords(detail: detail)
            }
        }
    }
}

/// An app-wide sheet's.
struct SheetPlaceholder: View {
    let title: String
    var detail: String?
    let close: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s4) {
            Text(verbatim: title).type(.subtitle).foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader).accessibilityHeading(.h1)
            PlaceholderWords(detail: detail)
            Spacer(minLength: 0)
            Button("Close", action: close).buttonStyle(.concept(.secondary, full: true))
        }
        .padding(Space.gutter)
        .padding(.top, Space.s6)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Palette.page)
    }
}

private struct PlaceholderWords: View {
    let detail: String?
    @Environment(\.surfaceTone) private var tone

    var body: some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            Text(verbatim: "Not built yet").type(.section)
            if let detail { Text(verbatim: detail).type(.caption).textSelection(.enabled) }
        }
        .foregroundStyle(tone == .checkin ? Palette.checkinDim : Palette.dim)
    }
}
