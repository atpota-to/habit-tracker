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

nonisolated extension ExportFile {
    /// Where they wait to be fetched, by a share or by the picker a save asks
    /// with. They hold private columns in clear and the system clears its
    /// temporary folder only when it needs the room, so they go at the next
    /// launch and when the account changes (`clearSent`).
    private static var waiting: URL { .temporaryDirectory.appending(path: "exports", directoryHint: .isDirectory) }

    static func clearSent() { try? FileManager.default.removeItem(at: waiting) }

    /// Written for a share: whoever asked for it doesn't say when they are done.
    func sent() throws -> SentTransferredFile { SentTransferredFile(try written()) }

    /// Written under its own name, in a folder of its own so that two asked for
    /// at once don't meet.
    func written() throws -> URL {
        let folder = Self.waiting.appending(path: UUID().uuidString, directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let url = folder.appending(path: name, directoryHint: .notDirectory)
        try data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        return url
    }

    /// Takes away one that was `written`, and its folder.
    static func remove(_ url: URL) { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
}
