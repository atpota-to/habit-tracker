// Keeping a file the app made (docs/ios/port/13-screens-social-you.md §12.9,
// §12.11; `src/utils/exportData.js#downloadFile`): the system asks where.
//
// Its picker takes a file, not bytes, so one is written for as long as the
// picker is up, where a share's wait (`ExportFile.written`). It goes however
// the picker ends; one left by a run cut short goes at the next launch, or when
// the account changes. SwiftUI's `fileExporter` is no way round that: it writes
// one of its own, the whole account in clear, and leaves it there after a
// Cancel. And if its picker ever goes without saying so, no press opens another;
// here every press asks.
//
//     .savesFile($file) { toasts.push("Saved \($0) to this device.") } onFailure: { … }

import SwiftUI
import TrackerKit
import UIKit

extension View {
    /// Asks where to keep `file` when there is one, and lets go of it at once.
    /// A cancelled save says nothing.
    /// - Parameter onSaved: Told the name it was kept under: the picker lets it
    ///   be changed, and Keep Both numbers it.
    func savesFile(_ file: Binding<ExportFile?>, onSaved: @escaping (_ name: String) -> Void, onFailure: @escaping () -> Void) -> some View {
        modifier(FileSaver(file: file, onSaved: onSaved, onFailure: onFailure))
    }
}

private struct FileSaver: ViewModifier {
    @Binding var file: ExportFile?
    let onSaved: (_ name: String) -> Void
    let onFailure: () -> Void
    @State private var picker = SavePicker()

    func body(content: Content) -> some View {
        content.onChange(of: file) {
            guard let file else { return }
            self.file = nil
            var padded = file; padded.data.append(Data(repeating: 32, count: UserDefaults.standard.integer(forKey: "padFile") * 1_000_000)) // TEMPORARY
            picker.ask(for: padded, onSaved: onSaved, onFailure: onFailure)
        }
    }
}

/// The system's picker, and the file it takes for as long as it is up.
@MainActor final class SavePicker: NSObject, UIDocumentPickerDelegate {
    private struct Asked {
        let picker: UIDocumentPickerViewController
        let copy: URL
        let onSaved: (_ name: String) -> Void
    }

    private let present: (UIViewController) -> Bool
    private var asked: Asked?

    /// - Parameter present: Puts it over everything, or answers `false` where
    ///   there is no window.
    init(present: ((UIViewController) -> Bool)? = nil) { self.present = present ?? Self.overEverything }

    /// What it was asked from has gone. The picker goes too, if it is up: it
    /// can come over a sheet on its way out, and with its file gone its Save
    /// would do nothing.
    isolated deinit {
        asked?.picker.presentingViewController?.dismiss(animated: true)
        letGo()
    }

    func ask(for file: ExportFile, onSaved: @escaping (_ name: String) -> Void, onFailure: () -> Void) {
        if let asked {
            guard asked.picker.presentingViewController == nil else { return }
            // It takes a second or three to come, and of two asked for only the
            // first does: so the same one is shown again, with what is so now.
            if (try? file.data.write(to: asked.copy)) != nil, present(asked.picker) { return }
            letGo()
        }
        guard let copy = try? file.written() else { return onFailure() }
        // To be moved, not copied: for a copy, its Keep Both writes over the
        // file that was there.
        let picker = UIDocumentPickerViewController(forExporting: [copy])
        picker.delegate = self
        asked = Asked(picker: picker, copy: copy, onSaved: onSaved)
        guard !present(picker) else { return }
        letGo()
        onFailure()
    }

    /// It has been moved to the place chosen.
    func documentPicker(_ picker: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        let asked = asked
        letGo()
        guard let asked else { return }
        asked.onSaved((urls.first ?? asked.copy).lastPathComponent)
    }

    func documentPickerWasCancelled(_ picker: UIDocumentPickerViewController) { letGo() }

    private func letGo() {
        if let copy = asked?.copy { ExportFile.remove(copy) }
        asked = nil
    }

    private static func overEverything(_ picker: UIViewController) -> Bool {
        guard let front = UIWindow.inFront?.frontmost else { return false }
        front.present(picker, animated: true)
        return true
    }
}
