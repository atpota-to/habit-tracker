// Draws the app-wide sheets (docs/ios/port/11-screens-home-checkin.md §2.8;
// `src/app/OverlayHost.jsx`): the newest one `OverlayCenter` holds open, one at
// a time. Each sheet is its own file, handed what it was opened with and the
// call that closes it.

import SwiftUI
import TrackerKit

extension View {
    /// Shows `OverlayCenter`'s newest over this view while it is the one in front.
    func overlayHost(isInFront: Bool) -> some View { modifier(OverlayHost(isInFront: isInFront)) }
}

struct OverlayHost: ViewModifier {
    let isInFront: Bool
    @Environment(AppRouter.self) private var router
    @Environment(\.isSignedOut) private var isSignedOut

    func body(content: Content) -> some View {
        let overlays = router.overlays
        // Every one of them acts as the account.
        let shown = isInFront && !isSignedOut ? overlays.presented : nil
        content.sheet(item: Binding(get: { shown }, set: { next in
            // The one swiped away, not one that took its place.
            if next == nil, let shown { overlays.close(shown.id) }
        })) { overlay in
            OverlaySheet(overlay: overlay, overlays: overlays)
        }
    }
}

private struct OverlaySheet: View {
    let overlay: AppOverlay
    let overlays: OverlayCenter
    @State private var detent: PresentationDetent?

    var body: some View {
        sized.marksSheet()
            // The scaffold's own, held from the first frame. A sheet whose
            // contents come a pass later (a log, a post, an import) would be
            // given it on the way up, and the card would stand at its full
            // height at once with only its contents rising.
            .presentationBackground(Palette.surface)
    }

    @ViewBuilder private var sized: some View {
        if case .log = overlay.payload {
            // As tall as what its tracker asks, its note and all (D4b).
            sheet
        } else {
            // Over the scaffold's own, which are as tall as what is in it: these
            // hold still while a list loads or the keyboard comes. The rest of
            // how a sheet sits is the scaffold's.
            sheet.presentationDetents(detents, selection: Binding { detent ?? startsAt } set: { detent = $0 })
        }
    }

    private func close() { overlays.close(overlay.id) }

    @ViewBuilder private var sheet: some View {
        switch overlay.payload {
        case .log(let trackerUri, let date, let rkey, let edit):
            LogSheet(trackerUri: trackerUri, date: date, rkey: rkey, edit: edit, close: close)
        case .compose(let payload):
            ComposerSheet(payload: payload, isOpen: { overlays.open.contains { $0.id == overlay.id } }, close: close)
        case .report(let target):
            ReportSheet(target: target, close: close)
        case .importFile(let trackerUri):
            ImportSheet(trackerUri: trackerUri, close: close)
        case .accounts(let intent):
            AccountsSheet(intent: intent, close: close)
        case .library(let trackerUri, let uri, let film):
            LibrarySheet(trackerURI: trackerUri, uri: uri, film: film, close: close)
        }
    }

    // MARK: Heights

    private var detents: Set<PresentationDetent> {
        switch overlay.payload {
        case .accounts: [.medium, .large]
        case .log, .compose, .report, .importFile, .library: [.large]
        }
    }

    private var startsAt: PresentationDetent {
        switch overlay.payload {
        // Add an account has the keyboard up.
        case .accounts(let intent): intent == .add ? .large : .medium
        case .log, .compose, .report, .importFile, .library: .large
        }
    }
}
