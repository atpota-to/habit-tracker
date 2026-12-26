// Your data (docs/ios/port/13-screens-social-you.md §12.9;
// `SettingsRows.jsx`): the whole account as one file. It waits while a form's
// private values may still be read, and says which it leaves out where they
// can't be (D-26).

import SwiftUI
import TrackerKit

struct YourDataSheet: View {
    let again: LoadRetry
    @Environment(TrackerStore.self) private var store
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.storeClock) private var clock
    @Environment(\.dismiss) private var dismiss
    @State private var file: ExportFile?
    @AccessibilityFocusState private var isAtDownload: Bool

    var body: some View {
        let isReady = store.status == .ready
        let held = isReady ? ExportData.accountPartsHold(store.snapshot, partsState: store.partsState) : nil
        SheetScaffold(title: "Your data", description: YouSettings.yourDataWords) {
            VStack(alignment: .leading, spacing: Space.s2) {
                if !isReady { NotLoadedNote(what: "the file", again: again) }
                if let held { SheetNote(ExportData.accountExportNote(held)) }
                SheetNote("For one tracker as a spreadsheet, export it from that tracker’s settings.")
            }
        } footer: {
            Button("Cancel") { dismiss() }.buttonStyle(.concept(.secondary))
            Button("Download") { SaveLog.say("action data"); file = ExportData.exportAllFile(store.snapshot, now: clock.now()) }
                .buttonStyle(.concept(.primary, full: true))
                .disabled(!isReady || held?.hold == .loading)
                .accessibilityFocused($isAtDownload)
        }
        .saysNotLoaded(again) { isAtDownload = true }
        .savesFile($file) {
            toasts.push("Saved tracker-data.json to this device.")
            dismiss()
        } onFailure: {
            toasts.push("Couldn’t make the file. Try again.", .error)
        }
    }
}
