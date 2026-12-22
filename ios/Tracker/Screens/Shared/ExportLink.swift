// A file of what is kept here, handed to the system's share sheet: Save to
// Files, AirDrop, another app (docs/ios/port/12-screens-trackers.md §10.10,
// 13-screens-social-you.md's Your data). The web downloads it.

import CoreTransferable
import SwiftUI
import TrackerKit
import UniformTypeIdentifiers

/// The two kinds the app writes.
nonisolated enum ExportKind: Sendable { case csv, json }

/// A button that shares a file, made only when somewhere asks for it.
struct ExportLink: View {
    let title: String
    let kind: ExportKind
    /// What the share sheet calls it.
    let name: String
    let make: @Sendable () -> ExportFile

    var body: some View {
        let preview = SharePreview(name)
        switch kind {
        case .csv: ShareLink(title, item: ExportedCsv(make: make), preview: preview).labelStyle(.titleOnly)
        case .json: ShareLink(title, item: ExportedJson(make: make), preview: preview).labelStyle(.titleOnly)
        }
    }
}

nonisolated private struct ExportedCsv: Transferable {
    let make: @Sendable () -> ExportFile

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .commaSeparatedText) { try $0.make().sent() }
    }
}

nonisolated private struct ExportedJson: Transferable {
    let make: @Sendable () -> ExportFile

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(exportedContentType: .json) { try $0.make().sent() }
    }
}

nonisolated private extension ExportFile {
    /// Written under its own name, in a folder of its own so that two shared at
    /// once don't meet.
    func sent() throws -> SentTransferredFile {
        let folder = URL.temporaryDirectory.appending(path: "export-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: name, directoryHint: .notDirectory)
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        return SentTransferredFile(url)
    }
}
