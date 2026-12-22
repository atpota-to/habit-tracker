// Acknowledgements (docs/ios/port/00-conventions.md C-79): the licences of what
// the app ships that isn't its own, its two typefaces, as their authors ask.

import SwiftUI
import TrackerKit

struct AcknowledgementsView: View {
    var body: some View {
        ScreenScaffold("Acknowledgements", isRoot: false) {
            VStack(alignment: .leading, spacing: Space.s6) {
                ForEach(LicenceText.shipped, id: \.name) { licence in
                    SectionBlock(title: licence.name) {
                        VStack(alignment: .leading, spacing: Space.s3) {
                            ForEach(Array(licence.blocks.enumerated()), id: \.offset) { _, block in
                                switch block {
                                case .heading(let words): Text(verbatim: words).type(.caption, weight: .bold).heading(3)
                                case .words(let words): Text(verbatim: words).type(.caption)
                                }
                            }
                            .fixedSize(horizontal: false, vertical: true)
                        }
                        .foregroundStyle(Palette.dim)
                        .padding(.horizontal, 6)
                        .padding(.top, Space.s1)
                    }
                    .settingsPanel(foot: Space.s4)
                }
            }
        }
        .environment(\.pageColumn, SettingsMeasure.column)
    }
}

/// A licence file for a page: its paragraphs as wide as the page is, rather
/// than broken where the file breaks its lines.
nonisolated struct LicenceText: Sendable {
    enum Block: Hashable, Sendable {
        case heading(String), words(String)
    }

    let name: String
    let blocks: [Block]

    init(name: String, text: String) {
        self.name = name
        var blocks: [Block] = [], words: [String] = []
        func close() {
            if !words.isEmpty { blocks.append(.words(words.joined(separator: " "))) }
            words = []
        }
        for line in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline) {
            let line = line.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.allSatisfy({ $0 == "-" }) {
                close()
            } else if words.isEmpty, line.count < 40, !line.contains(where: \.isLowercase) {
                // "PREAMBLE", over the paragraph on the next line.
                blocks.append(.heading(line.capitalized))
            } else {
                words.append(line)
            }
        }
        close()
        self.blocks = blocks
    }

    /// The files in the app. One that is missing is left out, and
    /// `SettingsTests` says so.
    static let shipped = [("Gabarito", "OFL-Gabarito"), ("Rethink Sans", "OFL-RethinkSans")].compactMap { name, file in
        Bundle.main.url(forResource: file, withExtension: "txt")
            .flatMap { try? String(contentsOf: $0, encoding: .utf8) }
            .map { LicenceText(name: name, text: $0) }
    }
}
