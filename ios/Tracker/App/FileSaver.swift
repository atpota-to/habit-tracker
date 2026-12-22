// Keeping a file the app made (docs/ios/port/13-screens-social-you.md §12.9,
// §12.11; `src/utils/exportData.js#downloadFile`): the system asks where, and
// the file is written there from memory, so nothing of the account's is left
// in a temporary folder.
//
//     .savesFile($file) { toasts.push("Saved \(file.name) to this device.") } onFailure: { … }

import CoreTransferable
import SwiftUI
import TrackerKit
import UniformTypeIdentifiers

private struct SavedFile: Transferable {
    let file: ExportFile

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .data) { $0.file.data }
            .suggestedFileName { $0.file.name }
    }
}

private struct FileSaver: ViewModifier {
    @Binding var file: ExportFile?
    let onSaved: () -> Void
    let onFailure: () -> Void

    func body(content: Content) -> some View {
        content.fileExporter(
            isPresented: Binding { file != nil } set: { if !$0 { file = nil } }, item: file.map(SavedFile.init),
            defaultFilename: file?.name
        ) { result in
            switch result {
            case .success: onSaved()
            case .failure: onFailure()
            }
        }
    }
}

extension View {
    /// Asks where to keep `file` while there is one, and lets go of it once
    /// that is answered. A cancelled save says nothing.
    func savesFile(_ file: Binding<ExportFile?>, onSaved: @escaping () -> Void, onFailure: @escaping () -> Void) -> some View {
        modifier(FileSaver(file: file, onSaved: onSaved, onFailure: onFailure))
    }
}
