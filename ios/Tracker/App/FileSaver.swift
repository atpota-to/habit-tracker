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

import os
enum SaveLog {
    static let log = Logger(subsystem: "savesheet", category: "app")
    nonisolated static func say(_ s: String) { Logger(subsystem: "savesheet", category: "app").notice("\(s, privacy: .public)") }
    static var after: Double? { UserDefaults.standard.string(forKey: "saveAfter").flatMap(Double.init) }
}

private struct SavedFile: Transferable {
    let file: ExportFile

    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .data) { SaveLog.say("item read"); return $0.file.data }
            .suggestedFileName { $0.file.name }
    }
}

private struct FileSaver: ViewModifier {
    @Binding var file: ExportFile?
    let onSaved: () -> Void
    let onFailure: () -> Void

    func body(content: Content) -> some View {
        let _ = SaveLog.say("body file=\(file?.name ?? "nil")")
        content.fileExporter(
            isPresented: Binding { file != nil } set: { SaveLog.say("isPresented set \($0)"); if !$0 { file = nil } }, item: file.map(SavedFile.init),
            defaultFilename: file?.name
        ) { result in
            SaveLog.say("result \(result)")
            switch result {
            case .success: onSaved()
            case .failure: onFailure()
            }
        }
        .onChange(of: file?.name) { SaveLog.say("file \($0 ?? "nil") -> \($1 ?? "nil")") }
        .onAppear {
            SaveLog.say("appeared")
            guard let after = SaveLog.after else { return }
            let made = ExportFile(name: "tracker-data.json", mime: "application/json", data: Data("{}".utf8))
            if after == 0 { SaveLog.say("made at once"); file = made; return }
            Task { try? await Task.sleep(for: .seconds(after)); SaveLog.say("made after \(after)"); file = made }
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
