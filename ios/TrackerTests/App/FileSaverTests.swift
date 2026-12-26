// Keeping a file the app made (docs/ios/port/13-screens-social-you.md §12.9,
// §12.11): the picker's file is there while the picker is, and nothing of it
// after; every press asks.

import Foundation
import Testing
import TrackerKit
import UIKit

@testable import Tracker

@MainActor @Suite(.serialized) final class FileSaverTests {
    private let file = ExportFile(name: "Heron-\(UUID().uuidString).json", mime: "application/json", data: Data("heart rate 61".utf8))
    private var shown: [UIDocumentPickerViewController] = []
    private var said: [String] = []

    private func picker(comes: Bool = true) -> SavePicker {
        SavePicker { [unowned self] in
            if let picker = $0 as? UIDocumentPickerViewController { shown.append(picker) }
            return comes
        }
    }

    private func ask(_ picker: SavePicker, for file: ExportFile? = nil) {
        picker.ask(for: file ?? self.file) { [unowned self] in said.append("saved") } onFailure: { said.append("failed") }
    }

    /// Every copy of it in the app's temporary folder.
    private func left() -> [URL] {
        let all = FileManager.default.enumerator(at: .temporaryDirectory, includingPropertiesForKeys: nil)?.allObjects as? [URL] ?? []
        return all.filter { $0.lastPathComponent == file.name }
    }

    @Test func aCancelledSaveLeavesNothingAndSaysNothing() throws {
        let picker = picker()
        ask(picker)
        #expect(try Data(contentsOf: #require(left().first)) == file.data)
        picker.documentPickerWasCancelled(try #require(shown.first))
        #expect(left().isEmpty)
        #expect(said.isEmpty)
    }

    @Test func aSaveLeavesNothingAndSaysSo() throws {
        let picker = picker()
        ask(picker)
        picker.documentPicker(try #require(shown.first), didPickDocumentsAt: [URL(filePath: "/elsewhere/\(file.name)")])
        #expect(left().isEmpty)
        #expect(said == ["saved"])
    }

    @Test func nothingToShowItOverSaysItFailed() {
        let picker = picker(comes: false)
        ask(picker)
        #expect(left().isEmpty)
        #expect(said == ["failed"])
    }

    /// One that never came, or went without a word, is shown again with what is
    /// so now; the next after an answer is a new one.
    @Test func everyPressAsks() throws {
        let picker = picker()
        ask(picker)
        ask(picker, for: ExportFile(name: file.name, mime: file.mime, data: Data("heart rate 58".utf8)))
        #expect(shown.count == 2 && shown[0] === shown[1])
        #expect(left().count == 1)
        #expect(try Data(contentsOf: #require(left().first)) == Data("heart rate 58".utf8))
        picker.documentPickerWasCancelled(shown[1])
        ask(picker)
        #expect(shown.count == 3 && shown[1] !== shown[2])
        // The account changed meanwhile and took the file: the next has its own.
        ExportFile.clearSent()
        ask(picker)
        #expect(shown.count == 4 && shown[2] !== shown[3])
        #expect(left().count == 1)
    }

    /// The sheet it was asked from is gone.
    @Test func itsFileGoesWithTheScreen() {
        var picker: SavePicker? = picker()
        if let picker { ask(picker) }
        #expect(left().count == 1)
        picker = nil
        #expect(left().isEmpty)
    }
}
