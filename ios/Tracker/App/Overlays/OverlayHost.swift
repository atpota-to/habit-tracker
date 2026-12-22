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
            OverlaySheet(overlay: overlay) { overlays.close(overlay.id) }
        }
    }
}

private struct OverlaySheet: View {
    let overlay: AppOverlay
    let close: () -> Void

    var body: some View {
        sheet
            .presentationDragIndicator(.visible)
            .presentationCornerRadius(Radius.sheet)
            .presentationSizing(.form)
            .marksSheet()
    }

    @ViewBuilder private var sheet: some View {
        switch overlay.payload {
        case .log(let trackerUri, let date, let rkey, let edit):
            LogSheet(trackerUri: trackerUri, date: date, rkey: rkey, edit: edit, close: close)
                .presentationDetents([.medium, .large])
        case .compose(let payload):
            ComposerSheet(payload: payload, close: close).presentationDetents([.large])
        case .report(let target):
            ReportSheet(target: target, close: close).presentationDetents([.large])
        case .importFile(let trackerUri):
            ImportSheet(trackerUri: trackerUri, close: close).presentationDetents([.large])
        case .accounts(let intent):
            AccountsSheet(intent: intent, close: close).presentationDetents([.medium, .large])
        case .library(let trackerUri, let uri, let film):
            LibrarySheet(trackerURI: trackerUri, uri: uri, film: film, close: close).presentationDetents([.large])
        }
    }
}
