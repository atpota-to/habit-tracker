// Draws the app-wide sheets (docs/ios/port/11-screens-home-checkin.md §2.8;
// `src/app/OverlayHost.jsx`): the newest one `OverlayCenter` holds open, one at
// a time. Each sheet is its own file, handed what it was opened with and the
// call that closes it.

import SwiftUI
import TrackerKit

extension View {
    /// Shows `OverlayCenter`'s newest over this view, a flow's or the page's,
    /// while it is the one in front.
    func overlayHost(inFlow: Bool) -> some View { modifier(OverlayHost(inFlow: inFlow)) }
}

struct OverlayHost: ViewModifier {
    let inFlow: Bool
    @Environment(AppRouter.self) private var router
    @Environment(\.isSignedOut) private var isSignedOut

    func body(content: Content) -> some View {
        let overlays = router.overlays
        // Every one of them acts as the account.
        let shown = router.holdsSheets(inFlow: inFlow) && !isSignedOut ? overlays.presented : nil
        content.sheet(item: Binding(get: { shown }, set: { next in
            // The one swiped away, not one that took its place or that stands
            // aside, nor one that goes on over the flow that came up, or over
            // the page it left.
            if next == nil, let shown, router.holdsSheets(inFlow: inFlow), overlays.presented?.id == shown.id { overlays.close(shown.id) }
        })) { overlay in
            OverlaySheet(overlay: overlay, overlays: overlays).environment(\.overlayHold, OverlayHold(id: overlay.id, center: overlays))
        }
    }
}

private struct OverlaySheet: View {
    let overlay: AppOverlay
    let overlays: OverlayCenter
    @Environment(\.layoutMode) private var layout

    var body: some View {
        sized.marksSheet()
            // The scaffold's own, held from the first frame. A sheet whose
            // contents come a pass later (a log, a post, an import) would be
            // given it on the way up, and the card would stand at its full
            // height at once with only its contents rising.
            .presentationBackground(Palette.surface)
    }

    @ViewBuilder private var sized: some View {
        switch overlay.payload {
        case .log, .add, .accounts, .who, .moderate:
            // The log sheet is as tall as what its tracker asks, its note and
            // all (D4b), and the plus's as its trackers; the accounts' height goes with its step, and a
            // question's with what it asks.
            sheet
        case .compose, .report, .importFile, .library:
            // Over the scaffold's own, which are as tall as what is in it: this
            // holds still while a list loads or the keyboard comes. The rest of
            // how a sheet sits is the scaffold's. An iPad's dialog keeps the
            // size it asked for, and would be the home indicator taller.
            if layout == .phone {
                sheet.environment(\.sheetFillsScreen, true).presentationDetents([.large])
            } else {
                sheet
            }
        }
    }

    private func close() { overlays.close(overlay.id) }

    @ViewBuilder private var sheet: some View {
        switch overlay.payload {
        case .log(let trackerUri, let date, let rkey, let edit):
            LogSheet(trackerUri: trackerUri, date: date, rkey: rkey, edit: edit, close: close)
        case .add:
            AddSheetView(close: close)
        case .compose(let payload):
            ComposerSheet(payload: payload, isOpen: { overlays.open.contains { $0.id == overlay.id } }, close: close)
        case .report(let target):
            ReportSheet(target: target, close: close)
        case .moderate(let target, let choice):
            ModerateSheet(target: target, choice: choice, close: close)
        case .importFile(let trackerUri):
            ImportSheet(trackerUri: trackerUri, close: close)
        case .accounts(let intent):
            AccountsSheet(intent: intent, id: overlay.id)
        case .library(let trackerUri, let uri, let film):
            LibrarySheet(trackerURI: trackerUri, uri: uri, film: film, close: close)
        case .who(let ask, let answer):
            WhoCanSeeSheet(ask: ask, answer: answer, close: close)
        }
    }
}
